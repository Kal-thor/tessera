// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "providers.h"

#include <KLocalizedString>

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QTimeZone>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QNetworkReply>
#include <QSaveFile>
#include <QStandardPaths>

using namespace Qt::StringLiterals;
using namespace Tessera;

Q_LOGGING_CATEGORY(lcProv, "tessera.providers", QtInfoMsg)

static const QString kTessera = u"io.github.kal_thor.Tessera"_s;
static const QString kLivePath = u"/LiveTiles"_s;
static const QString kLiveIface = u"io.github.kal_thor.Tessera.LiveTiles"_s;
static constexpr qint64 MaxForecastBytes = 256 * 1024;
static constexpr qint64 MaxArtBytes = 2 * 1024 * 1024;

static QNetworkRequest request(const QUrl &url)
{
    QNetworkRequest r(url);
    r.setHeader(QNetworkRequest::UserAgentHeader, u"Tessera (KDE Plasma launcher)"_s);
    r.setTransferTimeout(20000);
    r.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    return r;
}

// Reads a reply with a hard size cap; aborts oversized downloads early.
static void capSize(QNetworkReply *reply, qint64 max)
{
    QObject::connect(reply, &QNetworkReply::downloadProgress, reply, [reply, max](qint64 received, qint64 total) {
        if (received > max || total > max) reply->abort();
    });
}

// ---- TesseraLink ----

TesseraLink::TesseraLink(QObject *parent)
    : QObject(parent)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(kTessera, kLivePath, kLiveIface, u"SubscriptionsChanged"_s, this, SLOT(onSubscriptionsChanged(QStringList)));
    bus.connect(kTessera, kLivePath, kLiveIface, u"WeatherPlaceChanged"_s, this, SLOT(onWeatherPlaceChanged()));
    bus.connect(kTessera, kLivePath, kLiveIface, u"CalendarSettingsChanged"_s, this, SLOT(onCalendarSettingsChanged()));
    refresh();
}

void TesseraLink::refresh()
{
    QDBusInterface live(kTessera, kLivePath, kLiveIface);
    const QDBusReply<QStringList> subs = live.call(u"Subscriptions"_s);
    onSubscriptionsChanged(subs.isValid() ? subs.value() : QStringList());
    onWeatherPlaceChanged();
    onCalendarSettingsChanged();
}

void TesseraLink::onCalendarSettingsChanged()
{
    QDBusInterface live(kTessera, kLivePath, kLiveIface);
    const QDBusReply<QVariantMap> r = live.call(u"CalendarSettings"_s);
    QVariantMap c = r.isValid() ? r.value() : QVariantMap();
    // sources arrive as a D-Bus string array
    c.insert(u"sources"_s, qdbus_cast<QStringList>(c.value(u"sources"_s)));
    if (c == m_calendar) return;
    m_calendar = c;
    Q_EMIT calendarSettingsChanged();
}

void TesseraLink::onSubscriptionsChanged(const QStringList &ids)
{
    if (ids == m_subs) return;
    m_subs = ids;
    Q_EMIT subscriptionsChanged();
}

void TesseraLink::onWeatherPlaceChanged()
{
    QDBusInterface live(kTessera, kLivePath, kLiveIface);
    const QDBusReply<QVariantMap> place = live.call(u"WeatherPlace"_s);
    const QVariantMap p = place.isValid() ? place.value() : QVariantMap();
    if (p == m_place) return;
    m_place = p;
    Q_EMIT weatherPlaceChanged();
}

void TesseraLink::push(const QString &id, const QByteArray &json)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(kTessera, kLivePath, kLiveIface, u"PushFeed"_s);
    msg << id << QString::fromUtf8(json);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [w, id] {
        w->deleteLater();
        if (w->isError()) qCWarning(lcProv) << "Tessera rejected" << id << ":" << w->error().message();
    });
}

void TesseraLink::clear(const QString &id)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(kTessera, kLivePath, kLiveIface, u"ClearFeed"_s);
    msg << id;
    QDBusConnection::sessionBus().asyncCall(msg);
}

// ---- Weather ----

WeatherService::WeatherService(TesseraLink *link, QNetworkAccessManager *net, QObject *parent)
    : QObject(parent)
    , m_link(link)
    , m_net(net)
{
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &WeatherService::fetch);
    connect(link, &TesseraLink::weatherPlaceChanged, this, [this] {
        if (m_active) fetch();
    });
}

void WeatherService::setActive(bool active)
{
    if (active == m_active) return;
    m_active = active;
    if (active) {
        fetch();
    } else {
        m_timer.stop();
    }
}

static Place placeFrom(const QVariantMap &m)
{
    Place p;
    p.name = m.value(u"name"_s).toString();
    p.label = p.name;
    p.latitude = m.value(u"latitude"_s, 999).toDouble();
    p.longitude = m.value(u"longitude"_s, 999).toDouble();
    return p;
}

void WeatherService::fetch()
{
    const QVariantMap pm = m_link->weatherPlace();
    const Place place = placeFrom(pm);
    if (!place.isValid()) {
        // no place yet: say so on the tile
        const QJsonObject frame{{u"title"_s, i18n("Weather")},
                                {u"icon"_s, u"weather-none-available"_s},
                                {u"text"_s, QJsonArray{i18n("Choose a place in Tessera's settings")}}};
        m_link->push(u"tessera.weather"_s,
                     QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, u"tessera.weather"_s},
                                               {u"template"_s, u"text"_s}, {u"ttl"_s, 3600}, {u"frames"_s, QJsonArray{frame}}})
                         .toJson(QJsonDocument::Compact));
        schedule(30 * 60 * 1000);
        return;
    }
    const QString unitSetting = pm.value(u"units"_s).toString();
    const Weather::Units units = unitSetting == u"imperial"_s ? Weather::Units::Imperial
                               : unitSetting == u"metric"_s   ? Weather::Units::Metric
                                                               : Weather::defaultUnits(QLocale::system());
    QNetworkReply *reply = m_net->get(request(Weather::forecastUrl(place, units)));
    capSize(reply, MaxForecastBytes);
    connect(reply, &QNetworkReply::finished, this, [this, reply, place] {
        reply->deleteLater();
        const QByteArray body = reply->error() == QNetworkReply::NoError ? reply->read(MaxForecastBytes) : QByteArray();
        const QByteArray json = Weather::feed(QJsonDocument::fromJson(body).object(), place, QLocale::system());
        if (json.isEmpty()) {
            // offline or a bad answer: keep the last feed (it lives for 4 hours); retry sooner
            ++m_failures;
            qCInfo(lcProv) << "weather fetch failed:" << (reply->error() ? reply->errorString() : u"unexpected answer"_s);
            schedule(std::min(30, 2 << std::min(m_failures, 4)) * 60 * 1000);
            return;
        }
        m_failures = 0;
        m_last = json;
        m_link->push(u"tessera.weather"_s, json);
        schedule(30 * 60 * 1000);
    });
}

void WeatherService::republish()
{
    if (!m_active) return;
    if (m_last.isEmpty()) {
        fetch();
    } else {
        m_link->push(u"tessera.weather"_s, m_last);   // no new request: the data is at most 30 min old
    }
}

void WeatherService::schedule(int ms)
{
    if (m_active) m_timer.start(ms);
}

void WeatherService::searchPlaces(const QString &query, std::function<void(const QByteArray &, const QString &)> done)
{
    QNetworkReply *reply = m_net->get(request(Weather::geocodingUrl(query, QLocale::system())));
    capSize(reply, MaxForecastBytes);
    connect(reply, &QNetworkReply::finished, this, [reply, done] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            done({}, reply->errorString());
            return;
        }
        QJsonArray out;
        for (const Place &p : Weather::parsePlaces(reply->read(MaxForecastBytes))) {
            out << QJsonObject{{u"name"_s, p.name}, {u"label"_s, p.label}, {u"latitude"_s, p.latitude}, {u"longitude"_s, p.longitude}};
        }
        done(QJsonDocument(out).toJson(QJsonDocument::Compact), {});
    });
}

// ---- Media (MPRIS) ----

static const QString kMprisPrefix = u"org.mpris.MediaPlayer2."_s;
static const QString kMprisPath = u"/org/mpris/MediaPlayer2"_s;

MediaService::MediaService(TesseraLink *link, QNetworkAccessManager *net, QObject *parent)
    : QObject(parent)
    , m_link(link)
    , m_net(net)
{
    m_clock.start();
    m_publish.setSingleShot(true);
    m_publish.setInterval(250);   // players send bursts of property changes
    connect(&m_publish, &QTimer::timeout, this, &MediaService::publish);
    m_cacheDir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/tessera/art"_s;
}

void MediaService::setActive(bool active)
{
    if (active == m_active) return;
    m_active = active;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!active) {
        bus.disconnect(QString(), kMprisPath, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this,
                       SLOT(onPropertiesChanged(QString, QVariantMap, QStringList)));
        bus.disconnect(u"org.freedesktop.DBus"_s, u"/org/freedesktop/DBus"_s, u"org.freedesktop.DBus"_s, u"NameOwnerChanged"_s, this,
                       SLOT(onOwnerChanged(QString, QString, QString)));
        m_players.clear();
        m_ownerToService.clear();
        return;
    }
    // any player's property changes, and players coming and going
    bus.connect(QString(), kMprisPath, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s, this,
                SLOT(onPropertiesChanged(QString, QVariantMap, QStringList)));
    bus.connect(u"org.freedesktop.DBus"_s, u"/org/freedesktop/DBus"_s, u"org.freedesktop.DBus"_s, u"NameOwnerChanged"_s, this,
                SLOT(onOwnerChanged(QString, QString, QString)));
    const QStringList names = bus.interface()->registeredServiceNames().value();
    for (const QString &n : names) {
        if (n.startsWith(kMprisPrefix)) addPlayer(n);
    }
    publishSoon();
}

void MediaService::addPlayer(const QString &service)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    Player p;
    QDBusInterface root(service, kMprisPath, u"org.mpris.MediaPlayer2"_s, bus);
    p.identity = root.property("Identity").toString().left(60);
    QDBusInterface props(service, kMprisPath, u"org.freedesktop.DBus.Properties"_s, bus);
    const QDBusReply<QVariantMap> all = props.call(u"GetAll"_s, u"org.mpris.MediaPlayer2.Player"_s);
    if (all.isValid()) {
        p.status = all.value().value(u"PlaybackStatus"_s).toString();
        p.metadata = qdbus_cast<QVariantMap>(all.value().value(u"Metadata"_s));
    }
    p.changed = m_clock.elapsed();
    m_players.insert(service, p);
    const QString owner = bus.interface()->serviceOwner(service).value();
    if (!owner.isEmpty()) m_ownerToService.insert(owner, service);
}

void MediaService::onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &)
{
    if (interface != u"org.mpris.MediaPlayer2.Player"_s) return;
    const QString sender = message().service();   // the unique name
    const QString service = m_ownerToService.value(sender);
    if (service.isEmpty() || !m_players.contains(service)) return;
    Player &p = m_players[service];
    if (changed.contains(u"PlaybackStatus"_s)) {
        const QString s = changed.value(u"PlaybackStatus"_s).toString();
        if (s != p.status) p.changed = m_clock.elapsed();
        p.status = s;
    }
    if (changed.contains(u"Metadata"_s)) p.metadata = qdbus_cast<QVariantMap>(changed.value(u"Metadata"_s));
    publishSoon();
}

void MediaService::onOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner)
{
    if (!name.startsWith(kMprisPrefix)) return;
    if (!oldOwner.isEmpty()) {
        m_ownerToService.remove(oldOwner);
        m_players.remove(name);
    }
    if (!newOwner.isEmpty()) addPlayer(name);
    publishSoon();
}

void MediaService::republish()
{
    m_lastJson = u"(resend)"_s;   // differs from anything: publish() sends again
    publishSoon();
}

void MediaService::publishSoon()
{
    if (m_active) m_publish.start();
}

QString MediaService::artFor(const QVariantMap &metadata)
{
    const QUrl url(metadata.value(u"mpris:artUrl"_s).toString());
    if (const QString local = Media::localArt(url); !local.isEmpty()) return local;
    if (!Media::needsDownload(url)) return {};
    const QString path = Media::cachePath(m_cacheDir, url);
    if (QFile::exists(path)) return path;
    if (!m_downloading.contains(path) && m_downloading.size() < 4) {
        // download once (≤ 2 MiB), then publish again with the cover
        m_downloading.insert(path);
        QNetworkReply *reply = m_net->get(request(url));
        capSize(reply, MaxArtBytes);
        connect(reply, &QNetworkReply::finished, this, [this, reply, path] {
            reply->deleteLater();
            m_downloading.remove(path);
            const QByteArray data = reply->error() == QNetworkReply::NoError ? reply->read(MaxArtBytes + 1) : QByteArray();
            if (data.isEmpty() || data.size() > MaxArtBytes) return;
            QDir().mkpath(m_cacheDir);
            QSaveFile f(path);
            if (f.open(QIODevice::WriteOnly) && f.write(data) == data.size() && f.commit()) publishSoon();
            // keep the cache small: the newest 30 covers
            QDir dir(m_cacheDir);
            const QFileInfoList files = dir.entryInfoList(QDir::Files, QDir::Time);
            for (int i = 30; i < files.size(); ++i) QFile::remove(files[i].filePath());
        });
    }
    return {};
}

QString MediaService::raiseCurrent()
{
    QList<Media::PlayerState> states;
    for (auto it = m_players.cbegin(); it != m_players.cend(); ++it) states << Media::PlayerState{it.key(), it->status, it->changed};
    const QString chosen = Media::pickPlayer(states);
    if (chosen.isEmpty()) return u"none"_s;
    QDBusInterface root(chosen, kMprisPath, u"org.mpris.MediaPlayer2"_s, QDBusConnection::sessionBus());
    root.setTimeout(2000);
    // Tessera brings the player's window forward itself (an MPRIS Raise can't take focus on
    // Wayland); only a player without a desktop entry is asked to raise itself.
    const QString entry = root.property("DesktopEntry").toString();
    if (!entry.isEmpty()) return u"launch:"_s + entry.left(200);
    if (root.property("CanRaise").toBool()) {
        root.asyncCall(u"Raise"_s);
        return u"raised"_s;
    }
    return u"none"_s;
}

void MediaService::publish()
{
    QList<Media::PlayerState> states;
    for (auto it = m_players.cbegin(); it != m_players.cend(); ++it) states << Media::PlayerState{it.key(), it->status, it->changed};
    const QString chosen = Media::pickPlayer(states);
    QByteArray json;
    if (!chosen.isEmpty()) {
        const Player &p = m_players[chosen];
        json = Media::feed({p.metadata, p.status, p.identity, artFor(p.metadata)});
    }
    if (QString::fromUtf8(json) == m_lastJson) return;
    m_lastJson = QString::fromUtf8(json);
    if (json.isEmpty()) {
        m_link->clear(u"tessera.media"_s);
    } else {
        m_link->push(u"tessera.media"_s, json);
    }
}

// ---- D-Bus API ----

ProvidersDBus::ProvidersDBus(WeatherService *weather, MediaService *media, QObject *parent)
    : QObject(parent)
    , m_weather(weather)
    , m_media(media)
{
}

QString ProvidersDBus::RaisePlayer()
{
    return m_media ? m_media->raiseCurrent() : u"none"_s;
}

QString ProvidersDBus::SearchPlaces(const QString &query)
{
    if (!calledFromDBus()) return {};
    setDelayedReply(true);
    const QDBusMessage msg = message();
    m_weather->searchPlaces(query.left(100), [msg](const QByteArray &json, const QString &error) {
        if (!error.isEmpty()) {
            QDBusConnection::sessionBus().send(msg.createErrorReply(QDBusError::Failed, error));
        } else {
            QDBusConnection::sessionBus().send(msg.createReply(QString::fromUtf8(json)));
        }
    });
    return {};
}

void ProvidersDBus::Refresh()
{
    m_weather->fetch();
}

void ProvidersDBus::Quit()
{
    QCoreApplication::quit();
}

// ---- Calendar ----

static constexpr qint64 MaxCalendarBytes = 10 * 1024 * 1024;

CalendarService::CalendarService(TesseraLink *link, QNetworkAccessManager *net, QObject *parent)
    : QObject(parent)
    , m_link(link)
    , m_net(net)
{
    m_refresh.setInterval(15 * 60 * 1000);
    connect(&m_refresh, &QTimer::timeout, this, &CalendarService::reload);
    m_minute.setInterval(60 * 1000);
    connect(&m_minute, &QTimer::timeout, this, &CalendarService::publish);
    connect(&m_files, &QFileSystemWatcher::fileChanged, this, [this](const QString &path) {
        // editors replace files: watch the path again, then re-read
        QTimer::singleShot(300, this, [this, path] {
            if (!m_files.files().contains(path) && QFile::exists(path)) m_files.addPath(path);
            for (const QString &s : std::as_const(m_sources)) {
                if (Calendar::sourceUrl(s).toLocalFile() == path) load(s);
            }
        });
    });
    connect(link, &TesseraLink::calendarSettingsChanged, this, [this] {
        if (m_active) reload();
    });
#ifdef TESSERA_HAVE_AKONADI
    connect(&m_akonadi, &AkonadiCalendars::changed, this, &CalendarService::publish);
#endif
}

void CalendarService::setActive(bool active)
{
    if (active == m_active) return;
    m_active = active;
    if (active) {
        reload();
        m_refresh.start();
        m_minute.start();
    } else {
        m_refresh.stop();
        m_minute.stop();
#ifdef TESSERA_HAVE_AKONADI
        m_akonadi.stop();
#endif
    }
}

void CalendarService::republish()
{
    m_last.clear();
    if (m_active) publish();
}

void CalendarService::reload()
{
    const QVariantMap c = m_link->calendarSettings();
    m_backend = c.value(u"backend"_s).toString();
    m_sources = c.value(u"sources"_s).toStringList();
#ifdef TESSERA_HAVE_AKONADI
    if (m_backend == u"akonadi"_s) {
        m_akonadi.start();
        m_sources.clear();   // links and files aren't read meanwhile
    } else {
        m_akonadi.stop();
    }
#endif
    // forget sources that were removed
    for (auto it = m_calendars.begin(); it != m_calendars.end();) {
        it = m_sources.contains(it.key()) ? std::next(it) : m_calendars.erase(it);
    }
    if (!m_files.files().isEmpty()) m_files.removePaths(m_files.files());
    for (const QString &s : std::as_const(m_sources)) {
        const QUrl u = Calendar::sourceUrl(s);
        if (u.isLocalFile() && QFile::exists(u.toLocalFile())) m_files.addPath(u.toLocalFile());
        load(s);
    }
    publish();
}

void CalendarService::load(const QString &source)
{
    const QUrl url = Calendar::sourceUrl(source);
    auto take = [this, source](const QByteArray &data, const QString &error) {
        QString err = error;
        if (err.isEmpty()) {
            if (auto cal = Calendar::parse(data, &err)) {
                m_calendars.insert(source, cal);
                publish();
                return;
            }
        }
        // keep the last good copy of this calendar
        qCInfo(lcProv) << "calendar" << Calendar::displayName(source) << "not updated:" << err;
    };
    if (url.isLocalFile()) {
        QFile f(url.toLocalFile());
        if (f.size() > MaxCalendarBytes) return take({}, u"larger than 10 MiB"_s);
        if (!f.open(QIODevice::ReadOnly)) return take({}, f.errorString());
        return take(f.read(MaxCalendarBytes), {});
    }
    if (!url.isValid()) return;
    QNetworkReply *reply = m_net->get(request(url));
    capSize(reply, MaxCalendarBytes);
    connect(reply, &QNetworkReply::finished, this, [reply, take] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) return take({}, reply->errorString());
        take(reply->read(MaxCalendarBytes), {});
    });
}

void CalendarService::publish()
{
    if (!m_active) return;
    QByteArray json;
    if (m_backend == u"akonadi"_s) {
#ifdef TESSERA_HAVE_AKONADI
        switch (m_akonadi.state()) {
        case AkonadiCalendars::State::Off:
        case AkonadiCalendars::State::Starting:
            if (!m_last.isEmpty()) return;   // keep what's shown while it (re)loads
            json = Calendar::messageFeed(i18n("Loading KDE calendars…"));
            break;
        case AkonadiCalendars::State::NoCalendars:
            json = Calendar::messageFeed(i18n("No calendars set up in KDE. Add one in Merkuro or KOrganizer"));
            break;
        case AkonadiCalendars::State::Failed:
            json = Calendar::messageFeed(i18n("KDE calendars aren't available (Akonadi didn't start)"));
            break;
        case AkonadiCalendars::State::Ready: {
            const QDateTime now = QDateTime::currentDateTime();
            json = Calendar::feed(Calendar::upcoming(QList<KCalendarCore::Calendar::Ptr>{m_akonadi.calendar()}, now, 7, 20), now, QLocale::system(), QTimeZone::systemTimeZone());
            break;
        }
        }
#else
        // not built in: say so on the tile instead of showing nothing
        json = Calendar::messageFeed(i18n("KDE calendars need akonadi-calendar"));
#endif
    } else if (m_sources.isEmpty()) {
        json = Calendar::messageFeed(i18n("Add a calendar link or file in Tessera's settings"));
    } else {
        if (m_calendars.isEmpty()) return;   // still loading (or all failing): keep what's shown
        const QDateTime now = QDateTime::currentDateTime();
        json = Calendar::feed(Calendar::upcoming(m_calendars.values(), now, 7, 20), now, QLocale::system(), QTimeZone::systemTimeZone());
    }
    if (json == m_last) return;
    m_last = json;
    m_link->push(u"tessera.calendar"_s, json);
}
