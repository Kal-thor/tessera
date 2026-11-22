// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QDateTime>
#include <QFileSystemWatcher>
#include <QHash>
#include <QLocale>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantMap>

#include <functional>

#include "feedvalidator.h"

// Live tile data for the whole plasmashell process: feed id → validated snapshot.
// Inputs: the feeds folder, D-Bus (LiveTilesDBus) and the built-in providers (clock).
// Everything goes through Tessera::validateFeed; on failure the previous snapshot stays.
class LiveTileStore : public QObject
{
    Q_OBJECT
public:
    static constexpr int MaxFeeds = 200;
    static constexpr int MaxFolderFiles = 400;

    explicit LiveTileStore(QObject *parent = nullptr);
    static LiveTileStore *instance();   // the process-wide store
    static QString defaultFolder();     // ~/.local/share/tessera/feeds
    // the locale's long date without the weekday ("November 2, 2026", "2. November 2026")
    static QString dateWithoutWeekday(const QLocale &l, const QDate &d);

    bool push(const QString &id, const QByteArray &json, QString *error = nullptr);
    bool clear(const QString &id);
    bool has(const QString &id) const;
    QVariantMap feed(const QString &id) const; // empty = none
    QStringList feedIds() const;

    void watchFolder(const QString &path);
    // Built-in feeds (tessera.clock) only run while a tile shows them.
    void subscribe(const QString &id);
    void unsubscribe(const QString &id);
    // Built-in and provider feeds that a tile shows right now (tessera-providers asks).
    QStringList subscriptions() const;
    static bool isProviderFeed(const QString &id);   // tessera.weather, tessera.media
    // The weather place from the applet's settings (empty map = none set).
    void setWeatherPlace(const QString &name, double latitude, double longitude, const QString &units);
    QVariantMap weatherPlace() const { return m_weatherPlace; }
    // Calendar tile: backend "ics" (links and files) or "akonadi", and the ics sources.
    void setCalendarSettings(const QString &backend, const QStringList &sources);
    QVariantMap calendarSettings() const { return m_calendar; }

    // tests
    void setRateLimitMs(int ms) { m_rateMs = ms; }
    void setClock(std::function<QDateTime()> clock) { m_clock = std::move(clock); }
    void checkExpiry();
    void tickBuiltins();

Q_SIGNALS:
    void feedChanged(const QString &id);
    void subscriptionsChanged();
    void providerFeedWanted(const QString &id);   // first tile for a provider feed: start it
    void weatherPlaceChanged();
    void calendarSettingsChanged();

private:
    enum class Source { External, Folder, Builtin };
    struct Entry {
        Tessera::FeedSnapshot snapshot;
        QDateTime expires;
        Source source = Source::External;
        qint64 appliedMs = 0;
    };
    bool accept(const QString &id, const QByteArray &json, Source source, QString *error);
    void apply(const QString &id, const Tessera::FeedSnapshot &snap, Source source);
    void applyPending();
    void scanFolder();
    QDateTime now() const { return m_clock ? m_clock() : QDateTime::currentDateTimeUtc(); }
    static bool isBuiltin(const QString &id);
    QByteArray builtinJson(const QString &id) const;
    void scheduleBuiltins();

    QHash<QString, Entry> m_feeds;
    struct Pending { QByteArray json; Source source; };
    QHash<QString, Pending> m_pending;
    QTimer m_pendingTimer;
    QTimer m_expiryTimer;
    QTimer m_builtinTimer;
    int m_rateMs = 1000;
    std::function<QDateTime()> m_clock;
    QHash<QString, int> m_subscribers;
    QSet<QString> m_loggedWarnings;
    QVariantMap m_weatherPlace;
    QVariantMap m_calendar{{QStringLiteral("backend"), QStringLiteral("ics")}, {QStringLiteral("sources"), QStringList()}};

    QString m_folder;
    QFileSystemWatcher m_watcher;
    QTimer m_scanTimer;
    struct FileStamp { QDateTime modified; qint64 size = -1; };
    QHash<QString, FileStamp> m_files;   // feed id → last read stamp
};
