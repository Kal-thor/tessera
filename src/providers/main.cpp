// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "providers.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusServiceWatcher>
#include <QLoggingCategory>

using namespace Qt::StringLiterals;

Q_DECLARE_LOGGING_CATEGORY(lcProv)

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    app.setApplicationName(u"tessera-providers"_s);
    // A background service: it quits on its own idle timer, never because the last job (Akonadi,
    // KIO) released its QEventLoopLocker, which by default quits the application.
    app.setQuitLockEnabled(false);
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return 1;

    QNetworkAccessManager net;
    TesseraLink link;
    WeatherService weather(&link, &net);
    MediaService media(&link, &net);
    CalendarService calendar(&link, &net);
    ProvidersDBus api(&weather, &media, &app);
    if (!bus.registerObject(u"/Providers"_s, &api, QDBusConnection::ExportScriptableSlots)
        || !bus.registerService(u"io.github.kal_thor.Tessera.Providers"_s)) {
        qCWarning(lcProv) << "already running, or the bus refused the name:" << bus.lastError().message();
        return 0;
    }

    // run what tiles show; quit 5 minutes after nothing needs us (search keeps us up briefly)
    QTimer idle;
    idle.setSingleShot(true);
    idle.setInterval(5 * 60 * 1000);
    QObject::connect(&idle, &QTimer::timeout, &app, &QCoreApplication::quit);
    auto update = [&] {
        const QStringList subs = link.subscriptions();
        weather.setActive(subs.contains(u"tessera.weather"_s));
        media.setActive(subs.contains(u"tessera.media"_s));
        calendar.setActive(subs.contains(u"tessera.calendar"_s));
        if (subs.contains(u"tessera.weather"_s) || subs.contains(u"tessera.media"_s) || subs.contains(u"tessera.calendar"_s)) {
            idle.stop();
        } else if (!idle.isActive()) {
            idle.start();
        }
    };
    QObject::connect(&link, &TesseraLink::subscriptionsChanged, &app, update);
    update();

    // Tessera restarted (plasmashell restart): ask again what's wanted
    QDBusServiceWatcher watcher(u"io.github.kal_thor.Tessera"_s, bus, QDBusServiceWatcher::WatchForOwnerChange);
    QObject::connect(&watcher, &QDBusServiceWatcher::serviceOwnerChanged, &app, [&](const QString &, const QString &, const QString &owner) {
        if (owner.isEmpty()) return;
        // a new plasmashell: ask what's wanted, and send what we have again
        QTimer::singleShot(2000, &link, [&] {
            link.refresh();
            update();
            weather.republish();
            media.republish();
            calendar.republish();
        });
    });
    // a safety net in case a signal was missed
    QTimer poll;
    QObject::connect(&poll, &QTimer::timeout, &link, &TesseraLink::refresh);
    poll.start(60 * 1000);

    return app.exec();
}
