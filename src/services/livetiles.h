// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QDBusContext>
#include <QObject>
#include <QQmlEngine>
#include <QVariantMap>

class LiveTileStore;

// D-Bus: service io.github.kal_thor.Tessera, object /LiveTiles. Errors come back as D-Bus
// errors (org.freedesktop.DBus.Error.InvalidArgs) with the validator's reason.
class LiveTilesDBus : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.kal_thor.Tessera.LiveTiles")
public:
    explicit LiveTilesDBus(LiveTileStore *store, QObject *parent = nullptr);
public Q_SLOTS:
    Q_SCRIPTABLE void PushFeed(const QString &id, const QString &json);
    Q_SCRIPTABLE void ClearFeed(const QString &id);
    Q_SCRIPTABLE QStringList Feeds();
    Q_SCRIPTABLE int SchemaVersion() { return 1; }
    // for tessera-providers: what to produce, and where for the weather
    Q_SCRIPTABLE QStringList Subscriptions();
    Q_SCRIPTABLE QVariantMap WeatherPlace();
    Q_SCRIPTABLE QVariantMap CalendarSettings();   // {backend: ics|akonadi, sources: as}
Q_SIGNALS:
    Q_SCRIPTABLE void CalendarSettingsChanged();
    Q_SCRIPTABLE void SubscriptionsChanged(const QStringList &ids);
    Q_SCRIPTABLE void WeatherPlaceChanged();
private:
    LiveTileStore *m_store;
};

// Started once per plasmashell by the applet: watches the feeds folder, registers D-Bus.
class LiveTiles : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    // KDE calendars (Akonadi) need akonadi-calendar at build time
    Q_PROPERTY(bool akonadiAvailable READ akonadiAvailable CONSTANT)
public:
    explicit LiveTiles(QObject *parent = nullptr);
    Q_INVOKABLE void start();
    // In-process push (tests, debugging); returns the error, or "" when accepted.
    Q_INVOKABLE QString push(const QString &id, const QString &json);
    Q_INVOKABLE void clear(const QString &id);
    // from the applet's settings; units: auto | metric | imperial
    Q_INVOKABLE void setWeatherPlace(const QString &name, double latitude, double longitude, const QString &units);
    Q_INVOKABLE void setCalendarSettings(const QString &backend, const QStringList &sources);
    // for the settings list: "calendar.google.com" / "Work.ics"; empty = not a valid source
    Q_INVOKABLE QString calendarSourceName(const QString &source) const;
    bool running() const;
    bool akonadiAvailable() const;
Q_SIGNALS:
    void runningChanged();
};

// One tile's view of a feed. `data` is the validated snapshot (empty map = no feed).
class LiveFeed : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString feedId READ feedId WRITE setFeedId NOTIFY feedIdChanged)
    Q_PROPERTY(QVariantMap data READ data NOTIFY dataChanged)
    Q_PROPERTY(bool available READ available NOTIFY dataChanged)
public:
    explicit LiveFeed(QObject *parent = nullptr);
    ~LiveFeed() override;
    QString feedId() const { return m_id; }
    void setFeedId(const QString &id);
    QVariantMap data() const { return m_data; }
    bool available() const { return !m_data.isEmpty(); }
Q_SIGNALS:
    void feedIdChanged();
    void dataChanged();
private:
    void refresh();
    QString m_id;
    QVariantMap m_data;
};

// City search for the weather settings. The search runs in tessera-providers (network
// stays out of plasmashell); this only makes the D-Bus call.
class PlaceSearch : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    Q_PROPERTY(QString error READ error NOTIFY resultsChanged)
public:
    using QObject::QObject;
    Q_INVOKABLE void search(const QString &query);
    bool busy() const { return m_busy; }
    QVariantList results() const { return m_results; }
    QString error() const { return m_error; }
Q_SIGNALS:
    void busyChanged();
    void resultsChanged();
private:
    bool m_busy = false;
    int m_serial = 0;
    QVariantList m_results;
    QString m_error;
};
