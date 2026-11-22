// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "livetiles.h"
#include "tessera-config.h"
#include "livetilestore.h"
#include "calendarsource.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QTimer>
#include <QDBusMessage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>

using namespace Qt::StringLiterals;

Q_DECLARE_LOGGING_CATEGORY(lcLive)

static bool s_running = false;

LiveTilesDBus::LiveTilesDBus(LiveTileStore *store, QObject *parent)
    : QObject(parent)
    , m_store(store)
{
}

void LiveTilesDBus::PushFeed(const QString &id, const QString &json)
{
    QString err;
    const QByteArray bytes = json.toUtf8();
    if (bytes.size() > Tessera::MaxFeedBytes) {
        err = u"larger than 64 KiB"_s;
    } else {
        m_store->push(id, bytes, &err);
    }
    if (!err.isEmpty() && calledFromDBus()) sendErrorReply(QDBusError::InvalidArgs, err);
}

void LiveTilesDBus::ClearFeed(const QString &id)
{
    m_store->clear(id);
}

QStringList LiveTilesDBus::Feeds()
{
    return m_store->feedIds();
}

QStringList LiveTilesDBus::Subscriptions()
{
    return m_store->subscriptions();
}

QVariantMap LiveTilesDBus::WeatherPlace()
{
    return m_store->weatherPlace();
}

QVariantMap LiveTilesDBus::CalendarSettings()
{
    return m_store->calendarSettings();
}

static const QString kProviders = QStringLiteral("io.github.kal_thor.Tessera.Providers");

static void startProviders()
{
    // D-Bus activation: the bus starts tessera-providers if it isn't running
    QDBusConnection::sessionBus().interface()->asyncCall(QStringLiteral("StartServiceByName"), kProviders, 0u);
}

LiveTiles::LiveTiles(QObject *parent)
    : QObject(parent)
{
}

bool LiveTiles::running() const
{
    return s_running;
}

QString LiveTiles::push(const QString &id, const QString &json)
{
    QString err;
    LiveTileStore::instance()->push(id, json.toUtf8(), &err);
    return err;
}

void LiveTiles::clear(const QString &id)
{
    LiveTileStore::instance()->clear(id);
}

void LiveTiles::setWeatherPlace(const QString &name, double latitude, double longitude, const QString &units)
{
    LiveTileStore::instance()->setWeatherPlace(name, latitude, longitude, units);
}

void LiveTiles::setCalendarSettings(const QString &backend, const QStringList &sources)
{
    LiveTileStore::instance()->setCalendarSettings(backend, sources);
}

QString LiveTiles::calendarSourceName(const QString &source) const
{
    return Tessera::Calendar::displayName(source);
}

bool LiveTiles::akonadiAvailable() const
{
#ifdef TESSERA_HAVE_AKONADI
    return true;
#else
    return false;
#endif
}

void LiveTiles::start()
{
    if (s_running) return;   // once per process, however many applets
    s_running = true;
    LiveTileStore *store = LiveTileStore::instance();
    store->watchFolder(LiveTileStore::defaultFolder());
    auto *bus = new LiveTilesDBus(store, store);
    QDBusConnection conn = QDBusConnection::sessionBus();
    if (!conn.registerObject(u"/LiveTiles"_s, bus, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals)) {
        qCWarning(lcLive) << "couldn't register /LiveTiles on the session bus";
    }
    if (!conn.registerService(u"io.github.kal_thor.Tessera"_s)) {
        qCWarning(lcLive) << "couldn't own io.github.kal_thor.Tessera:" << conn.lastError().message();
    }
    QObject::connect(store, &LiveTileStore::subscriptionsChanged, bus, [bus, store] { Q_EMIT bus->SubscriptionsChanged(store->subscriptions()); });
    QObject::connect(store, &LiveTileStore::weatherPlaceChanged, bus, [bus] { Q_EMIT bus->WeatherPlaceChanged(); });
    QObject::connect(store, &LiveTileStore::calendarSettingsChanged, bus, [bus] { Q_EMIT bus->CalendarSettingsChanged(); });
    QObject::connect(store, &LiveTileStore::providerFeedWanted, bus, [] { startProviders(); });
    // tessera-providers went away (crash, quit) while a tile still needs it: start it again,
    // at most 5 times in 10 minutes so a crashing provider can't loop
    auto *watcher = new QDBusServiceWatcher(kProviders, conn, QDBusServiceWatcher::WatchForUnregistration, bus);
    QObject::connect(watcher, &QDBusServiceWatcher::serviceUnregistered, bus, [store] {
        static QList<qint64> restarts;
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        restarts.removeIf([now](qint64 t) { return now - t > 10 * 60 * 1000; });
        bool wanted = false;
        for (const QString &id : store->subscriptions()) wanted |= LiveTileStore::isProviderFeed(id);
        if (!wanted) return;
        if (restarts.size() >= 5) {
            qCWarning(lcLive) << "tessera-providers keeps stopping; not restarting it for now";
            return;
        }
        restarts << now;
        QTimer::singleShot(3000, [] { startProviders(); });
    });
    if (!store->subscriptions().isEmpty()) {
        for (const QString &id : store->subscriptions()) {
            if (LiveTileStore::isProviderFeed(id)) { startProviders(); break; }
        }
    }
    Q_EMIT runningChanged();
}

LiveFeed::LiveFeed(QObject *parent)
    : QObject(parent)
{
    connect(LiveTileStore::instance(), &LiveTileStore::feedChanged, this, [this](const QString &id) {
        if (id == m_id) refresh();
    });
}

LiveFeed::~LiveFeed()
{
    if (!m_id.isEmpty()) LiveTileStore::instance()->unsubscribe(m_id);
}

void LiveFeed::setFeedId(const QString &id)
{
    if (id == m_id) return;
    if (!m_id.isEmpty()) LiveTileStore::instance()->unsubscribe(m_id);
    m_id = id;
    if (!m_id.isEmpty()) LiveTileStore::instance()->subscribe(m_id);
    Q_EMIT feedIdChanged();
    refresh();
}

void LiveFeed::refresh()
{
    const QVariantMap d = m_id.isEmpty() ? QVariantMap() : LiveTileStore::instance()->feed(m_id);
    if (d == m_data) return;
    m_data = d;
    Q_EMIT dataChanged();
}

void PlaceSearch::search(const QString &query)
{
    const int serial = ++m_serial;   // only the latest search counts
    if (query.trimmed().size() < 2) {
        m_results.clear();
        m_error.clear();
        Q_EMIT resultsChanged();
        return;
    }
    m_busy = true;
    Q_EMIT busyChanged();
    QDBusMessage msg = QDBusMessage::createMethodCall(kProviders, u"/Providers"_s, u"io.github.kal_thor.Tessera.Providers"_s, u"SearchPlaces"_s);
    msg << query.left(100);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 20000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, serial] {
        w->deleteLater();
        if (serial != m_serial) return;
        QDBusPendingReply<QString> r = *w;
        m_results.clear();
        m_error.clear();
        if (r.isError()) {
            m_error = r.error().message();
        } else {
            const QJsonArray a = QJsonDocument::fromJson(r.value().toUtf8()).array();
            for (const QJsonValue &v : a) m_results << v.toObject().toVariantMap();
        }
        m_busy = false;
        Q_EMIT busyChanged();
        Q_EMIT resultsChanged();
    });
}
