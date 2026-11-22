// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "livetilestore.h"
#include "calendarsource.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QLoggingCategory>
#include <QRegularExpression>
#include <QStandardPaths>

using namespace Qt::StringLiterals;
using namespace Tessera;

Q_LOGGING_CATEGORY(lcLive, "tessera.live", QtInfoMsg)

static qint64 monotonicMs()
{
    static QElapsedTimer t = [] {
        QElapsedTimer e;
        e.start();
        return e;
    }();
    return t.elapsed();
}

LiveTileStore::LiveTileStore(QObject *parent)
    : QObject(parent)
{
    m_pendingTimer.setSingleShot(true);
    connect(&m_pendingTimer, &QTimer::timeout, this, &LiveTileStore::applyPending);
    m_expiryTimer.setInterval(30 * 1000);
    connect(&m_expiryTimer, &QTimer::timeout, this, &LiveTileStore::checkExpiry);
    m_expiryTimer.start();
    m_builtinTimer.setSingleShot(true);
    connect(&m_builtinTimer, &QTimer::timeout, this, [this] {
        tickBuiltins();
        scheduleBuiltins();
    });
    m_scanTimer.setSingleShot(true);
    m_scanTimer.setInterval(150);   // debounce bursts of file events
    connect(&m_scanTimer, &QTimer::timeout, this, &LiveTileStore::scanFolder);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_scanTimer, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_scanTimer, qOverload<>(&QTimer::start));
}

LiveTileStore *LiveTileStore::instance()
{
    static LiveTileStore *store = new LiveTileStore;   // lives as long as plasmashell
    return store;
}

QString LiveTileStore::defaultFolder()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/tessera/feeds"_s;
}

QString LiveTileStore::dateWithoutWeekday(const QLocale &l, const QDate &d)
{
    // drop the weekday field (dddd / ddd) and the punctuation that joined it to the rest
    QString fmt = l.dateFormat(QLocale::LongFormat);
    static const QRegularExpression weekday(u"\\s*[,，、]?\\s*d{3,4}[,，、.]?\\s*"_s);
    fmt.replace(weekday, u" "_s);
    fmt = fmt.trimmed();
    QString s = l.toString(d, fmt).trimmed();
    while (!s.isEmpty() && (s.front() == u',' || s.front() == u'،')) s = s.mid(1).trimmed();
    return s;
}

bool LiveTileStore::isBuiltin(const QString &id)
{
    return id == u"tessera.clock"_s;
}

bool LiveTileStore::push(const QString &id, const QByteArray &json, QString *error)
{
    if (isBuiltin(id)) {
        if (error) *error = u"\"%1\" is a built-in feed"_s.arg(id);
        return false;
    }
    return accept(id, json, Source::External, error);
}

bool LiveTileStore::accept(const QString &id, const QByteArray &json, Source source, QString *error)
{
    FeedSnapshot snap;
    QString err;
    if (!isValidFeedId(id)) {
        err = u"invalid id"_s;
    } else if (!m_feeds.contains(id) && !m_pending.contains(id) && m_feeds.size() >= MaxFeeds) {
        err = u"too many feeds (200)"_s;
    } else {
        validateFeed(json, id, &snap, &err);
    }
    if (!err.isEmpty()) {
        qCWarning(lcLive) << "feed" << id.left(128) << "rejected:" << err;
        if (error) *error = err;
        return false;
    }
    for (const QString &w : std::as_const(snap.warnings)) {
        if (!m_loggedWarnings.contains(id + w) && m_loggedWarnings.size() < 2000) {
            m_loggedWarnings.insert(id + w);
            qCInfo(lcLive) << "feed" << id << w;
        }
    }
    // one update per second per feed; later ones are coalesced (the newest wins)
    const auto it = m_feeds.constFind(id);
    const qint64 since = it == m_feeds.cend() ? std::numeric_limits<qint64>::max() : monotonicMs() - it->appliedMs;
    if (source != Source::Builtin && since < m_rateMs) {
        m_pending.insert(id, {json, source});
        if (!m_pendingTimer.isActive()) m_pendingTimer.start(int(m_rateMs - since));
        return true;
    }
    apply(id, snap, source);
    return true;
}

void LiveTileStore::apply(const QString &id, const FeedSnapshot &snap, Source source)
{
    Entry e;
    e.snapshot = snap;
    e.source = source;
    e.expires = now().addSecs(snap.ttl);
    e.appliedMs = monotonicMs();
    m_feeds.insert(id, e);
    Q_EMIT feedChanged(id);
}

void LiveTileStore::applyPending()
{
    const auto pending = std::exchange(m_pending, {});
    for (auto it = pending.cbegin(); it != pending.cend(); ++it) {
        FeedSnapshot snap;
        if (validateFeed(it->json, it.key(), &snap, nullptr)) apply(it.key(), snap, it->source);
    }
}

bool LiveTileStore::clear(const QString &id)
{
    m_pending.remove(id);
    if (!m_feeds.remove(id)) return false;
    Q_EMIT feedChanged(id);
    return true;
}

bool LiveTileStore::has(const QString &id) const
{
    return m_feeds.contains(id);
}

QVariantMap LiveTileStore::feed(const QString &id) const
{
    const auto it = m_feeds.constFind(id);
    if (it == m_feeds.cend() || it->expires < now()) return {};
    return it->snapshot.toVariant();
}

QStringList LiveTileStore::feedIds() const
{
    QStringList ids = m_feeds.keys();
    ids.sort();
    return ids;
}

void LiveTileStore::checkExpiry()
{
    const QDateTime t = now();
    QStringList gone;
    for (auto it = m_feeds.cbegin(); it != m_feeds.cend(); ++it) {
        if (it->expires < t) gone << it.key();
    }
    for (const QString &id : std::as_const(gone)) {
        m_feeds.remove(id);
        Q_EMIT feedChanged(id);
    }
}

// ---- folder ----

void LiveTileStore::watchFolder(const QString &path)
{
    if (!m_folder.isEmpty()) m_watcher.removePaths(m_watcher.files() + m_watcher.directories());
    m_folder = path;
    QDir().mkpath(path);
    m_watcher.addPath(path);
    scanFolder();
}

void LiveTileStore::scanFolder()
{
    QDir dir(m_folder);
    const QFileInfoList files = dir.entryInfoList({u"*.json"_s}, QDir::Files | QDir::NoDotAndDotDot, QDir::Name);
    QSet<QString> seen;
    int count = 0;
    for (const QFileInfo &fi : files) {
        if (++count > MaxFolderFiles) {
            qCWarning(lcLive) << "more than" << MaxFolderFiles << "files in" << m_folder << "- the rest are ignored";
            break;
        }
        const QString id = fi.completeBaseName();
        if (!isValidFeedId(id) || isBuiltin(id)) continue;
        seen.insert(id);
        const FileStamp stamp{fi.lastModified(), fi.size()};
        const auto old = m_files.constFind(id);
        if (old != m_files.cend() && old->modified == stamp.modified && old->size == stamp.size) continue;
        m_files.insert(id, stamp);
        if (!m_watcher.files().contains(fi.filePath())) m_watcher.addPath(fi.filePath());
        if (fi.size() > MaxFeedBytes) {
            qCWarning(lcLive) << "feed file" << fi.fileName() << "is larger than 64 KiB, ignored";
            continue;
        }
        QFile f(fi.filePath());
        if (!f.open(QIODevice::ReadOnly)) continue;
        accept(id, f.read(MaxFeedBytes + 1), Source::Folder, nullptr);
    }
    // files that went away: clear what came from the folder
    for (auto it = m_files.begin(); it != m_files.end();) {
        if (seen.contains(it.key())) {
            ++it;
            continue;
        }
        const QString id = it.key();
        it = m_files.erase(it);
        if (m_feeds.value(id).source == Source::Folder) clear(id);
        if (m_pending.value(id).source == Source::Folder) m_pending.remove(id);
    }
}

// ---- built-in feeds ----

bool LiveTileStore::isProviderFeed(const QString &id)
{
    return id == u"tessera.weather"_s || id == u"tessera.media"_s || id == u"tessera.calendar"_s;
}

void LiveTileStore::subscribe(const QString &id)
{
    const bool builtin = isBuiltin(id);
    if (!builtin && !isProviderFeed(id)) return;
    if (m_subscribers[id]++ > 0) return;
    if (builtin) {
        tickBuiltins();
        scheduleBuiltins();
    } else {
        Q_EMIT providerFeedWanted(id);
    }
    Q_EMIT subscriptionsChanged();
}

void LiveTileStore::unsubscribe(const QString &id)
{
    if (!m_subscribers.contains(id)) return;
    if (--m_subscribers[id] > 0) return;
    m_subscribers.remove(id);
    if (isBuiltin(id)) {
        clear(id);
        bool anyBuiltin = false;
        for (auto it = m_subscribers.cbegin(); it != m_subscribers.cend(); ++it) anyBuiltin |= isBuiltin(it.key());
        if (!anyBuiltin) m_builtinTimer.stop();
    }
    Q_EMIT subscriptionsChanged();
}

void LiveTileStore::setCalendarSettings(const QString &backend, const QStringList &sources)
{
    QStringList clean;   // valid, unique, at most 20
    for (const QString &s : sources) {
        const QString t = s.trimmed();
        if (Tessera::Calendar::sourceUrl(t).isValid() && !clean.contains(t) && clean.size() < 20) clean << t;
    }
    const QVariantMap c{{u"backend"_s, backend == u"akonadi"_s ? backend : u"ics"_s}, {u"sources"_s, clean}};
    if (c == m_calendar) return;
    m_calendar = c;
    Q_EMIT calendarSettingsChanged();
}

QStringList LiveTileStore::subscriptions() const
{
    QStringList ids = m_subscribers.keys();
    ids.sort();
    return ids;
}

void LiveTileStore::setWeatherPlace(const QString &name, double latitude, double longitude, const QString &units)
{
    QVariantMap p;
    if (!name.isEmpty() && latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180) {
        p = {{u"name"_s, name.left(100)}, {u"latitude"_s, latitude}, {u"longitude"_s, longitude},
             {u"units"_s, units == u"metric"_s || units == u"imperial"_s ? units : u"auto"_s}};
    }
    if (p == m_weatherPlace) return;
    m_weatherPlace = p;
    Q_EMIT weatherPlaceChanged();
}

QByteArray LiveTileStore::builtinJson(const QString &id) const
{
    if (id == u"tessera.clock"_s) {
        const QDateTime t = now().toLocalTime();
        const QLocale l;
        const QJsonObject frame{{u"title"_s, l.toString(t.time(), QLocale::ShortFormat)},
                                {u"text"_s, QJsonArray{l.dayName(t.date().dayOfWeek()), dateWithoutWeekday(l, t.date())}}};
        return QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, id}, {u"template"_s, u"glance"_s},
                                         {u"ttl"_s, 180}, {u"frames"_s, QJsonArray{frame}}})
            .toJson(QJsonDocument::Compact);
    }
    return {};
}

void LiveTileStore::tickBuiltins()
{
    for (auto it = m_subscribers.cbegin(); it != m_subscribers.cend(); ++it) {
        if (!isBuiltin(it.key())) continue;
        QString err;
        if (!accept(it.key(), builtinJson(it.key()), Source::Builtin, &err)) qCWarning(lcLive) << "built-in feed failed:" << err;
    }
}

void LiveTileStore::scheduleBuiltins()
{
    if (m_subscribers.isEmpty()) return;
    // the next whole minute (+50 ms so the minute has really turned)
    const QTime t = QTime::currentTime();
    m_builtinTimer.start((60 - t.second()) * 1000 - t.msec() + 50);
}
