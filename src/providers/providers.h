// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QDBusContext>
#include <QDBusMessage>
#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QHash>
#include <QSet>
#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVariantMap>

#include "calendar.h"
#include "tessera-config.h"
#ifdef TESSERA_HAVE_AKONADI
#include "akonadicalendars.h"
#endif
#include "media.h"
#include "weather.h"

// tessera-providers: produces the tessera.weather and tessera.media feeds and pushes them
// to Tessera over D-Bus, like any third-party app would. Started by D-Bus activation when
// a tile shows one of them; quits when none has for a while.

// Talks to Tessera (io.github.kal_thor.Tessera /LiveTiles).
class TesseraLink : public QObject
{
    Q_OBJECT
public:
    explicit TesseraLink(QObject *parent = nullptr);
    void push(const QString &id, const QByteArray &json);
    void clear(const QString &id);
    QStringList subscriptions() const { return m_subs; }
    QVariantMap weatherPlace() const { return m_place; }
    QVariantMap calendarSettings() const { return m_calendar; }
    void refresh();   // re-read subscriptions and place
Q_SIGNALS:
    void subscriptionsChanged();
    void weatherPlaceChanged();
    void calendarSettingsChanged();
private Q_SLOTS:
    void onCalendarSettingsChanged();
    void onSubscriptionsChanged(const QStringList &ids);
    void onWeatherPlaceChanged();
private:
    QStringList m_subs;
    QVariantMap m_place;
    QVariantMap m_calendar;
};

class CalendarService : public QObject
{
    Q_OBJECT
public:
    CalendarService(TesseraLink *link, QNetworkAccessManager *net, QObject *parent = nullptr);
    void setActive(bool active);
    void republish();
private:
    void reload();                 // (re)read every source
    void load(const QString &source);
    void publish();
    TesseraLink *m_link;
    QNetworkAccessManager *m_net;
    bool m_active = false;
    QHash<QString, KCalendarCore::Calendar::Ptr> m_calendars;   // source → last good parse
    QStringList m_sources;
    QString m_backend;
    QTimer m_refresh;              // links: every 15 min
    QTimer m_minute;               // the wording ("Now", "Today") changes with time
    QFileSystemWatcher m_files;
    QByteArray m_last;
#ifdef TESSERA_HAVE_AKONADI
    Tessera::AkonadiCalendars m_akonadi;    // KDE calendars: started only while that backend is chosen
#endif
};

class WeatherService : public QObject
{
    Q_OBJECT
public:
    WeatherService(TesseraLink *link, QNetworkAccessManager *net, QObject *parent = nullptr);
    void setActive(bool active);
    void fetch();
    void republish();   // Tessera restarted: it has lost everything
    // City search for the settings page; calls back with a JSON array of places.
    void searchPlaces(const QString &query, std::function<void(const QByteArray &json, const QString &error)> done);
private:
    void schedule(int ms);
    TesseraLink *m_link;
    QNetworkAccessManager *m_net;
    QTimer m_timer;
    bool m_active = false;
    int m_failures = 0;
    QByteArray m_last;   // the last feed sent
};

class MediaService : public QObject, protected QDBusContext   // message(): which player sent a signal
{
    Q_OBJECT
public:
    MediaService(TesseraLink *link, QNetworkAccessManager *net, QObject *parent = nullptr);
    void setActive(bool active);
    void republish();
    // Bring the player the tile shows to the front: "raised", "none", or "launch:<desktop entry>"
    // when the player can't raise itself (Tessera then starts it, which shows its window).
    QString raiseCurrent();
private Q_SLOTS:
    void onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated);
    void onOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner);
private:
    struct Player {
        QString identity;
        QString status;
        QVariantMap metadata;
        qint64 changed = 0;
    };
    void addPlayer(const QString &service);
    void publish();
    void publishSoon();
    QString artFor(const QVariantMap &metadata);
    TesseraLink *m_link;
    QNetworkAccessManager *m_net;
    QHash<QString, Player> m_players;          // service → state
    QHash<QString, QString> m_ownerToService;  // unique name → service (signals come from unique names)
    QElapsedTimer m_clock;
    QTimer m_publish;
    bool m_active = false;
    QString m_lastJson;
    QString m_cacheDir;
    QSet<QString> m_downloading;
};

class ProvidersDBus : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.kal_thor.Tessera.Providers")
public:
    ProvidersDBus(WeatherService *weather, MediaService *media, QObject *parent);
public Q_SLOTS:
    Q_SCRIPTABLE QString RaisePlayer();
    Q_SCRIPTABLE QString SearchPlaces(const QString &query);   // JSON array of {name,label,latitude,longitude}
    Q_SCRIPTABLE void Refresh();
    Q_SCRIPTABLE void Quit();
private:
    WeatherService *m_weather;
    MediaService *m_media;
};
