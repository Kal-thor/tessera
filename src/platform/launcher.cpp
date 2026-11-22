// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "launcher.h"

#include <KWindowEffects>
#include <QWindow>
#include "livetileaction.h"
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include "ctlargs.h"

#include <QStandardPaths>
#include "tessera-config.h"

#include <KIO/ApplicationLauncherJob>
#include <KIO/CommandLauncherJob>
#include <KIO/OpenUrlJob>
#include <KTerminalLauncherJob>
#include <KApplicationTrader>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QStandardPaths>
#include <KNotificationJobUiDelegate>
#include <KService>
#include <PlasmaActivities/ResourceInstance>

namespace
{
// Power-user menu tools: a fixed id -> candidate apps. Never runs arbitrary commands.
QStringList toolCandidates(const QString &tool)
{
    if (tool == u"apps") return {QStringLiteral("org.kde.discover.desktop"), QStringLiteral("kcm_applications.desktop")};
    if (tool == u"power") return {QStringLiteral("kcm_powerdevilprofilesconfig.desktop")};
    if (tool == u"sysinfo") return {QStringLiteral("org.kde.kinfocenter.desktop")};
    if (tool == u"disks") return {QStringLiteral("org.kde.partitionmanager.desktop"), QStringLiteral("org.gnome.DiskUtility.desktop"), QStringLiteral("org.kde.filelight.desktop")};
    if (tool == u"monitor") return {QStringLiteral("org.kde.plasma-systemmonitor.desktop"), QStringLiteral("org.kde.ksysguard.desktop")};
    if (tool == u"settings") return {QStringLiteral("systemsettings.desktop")};
    return {};
}

KService::Ptr toolService(const QString &tool)
{
    if (tool == u"files") {
        return KApplicationTrader::preferredService(QStringLiteral("inode/directory"));
    }
    for (const QString &id : toolCandidates(tool)) {
        const KService::Ptr s = KService::serviceByStorageId(id);
        if (s && s->isValid()) return s;
    }
    return {};
}
}

bool Launcher::canLaunchTool(const QString &tool) const
{
    if (tool == u"terminal" || tool == u"run") return true;
    return toolService(tool) != nullptr;
}

bool Launcher::launchTool(const QString &tool)
{
    if (tool == u"terminal") {
        auto *job = new KTerminalLauncherJob(QString()); // the user's default terminal
        job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
        job->start();
        return true;
    }
    if (tool == u"run") {
        auto msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.krunner"), QStringLiteral("/App"),
                                                  QStringLiteral("org.kde.krunner.App"), QStringLiteral("display"));
        QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
        return true;
    }
    const KService::Ptr s = toolService(tool);
    if (!s) return false;
    auto *job = new KIO::ApplicationLauncherJob(s);
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
    job->start();
    return true;
}

QString Launcher::toolName(const QString &tool) const
{
    const KService::Ptr s = toolService(tool);
    return s ? s->name() : QString();
}

bool Launcher::launchApp(const QString &storageId)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service || !service->isValid()) {
        return false;
    }
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
    job->start();
    KActivities::ResourceInstance::notifyAccessed(QUrl(QStringLiteral("applications:") + service->storageId()), QStringLiteral(TESSERA_PLUGIN_ID));
    return true;
}

void Launcher::setWindowBlur(QWindow *window, bool enable)
{
    if (window) KWindowEffects::enableBlurBehind(window, enable);
}

bool Launcher::blurAvailable() const
{
    return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
}

bool Launcher::openWithApp(const QString &storageId, const QUrl &url)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service || !service->isValid() || !url.isValid() || !url.isLocalFile()) {
        return false;
    }
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->setUrls({url});
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
    job->start();
    KActivities::ResourceInstance::notifyAccessed(url, service->storageId().chopped(service->storageId().endsWith(QStringLiteral(".desktop")) ? 8 : 0));
    return true;
}

bool Launcher::setPinMenuLabel(const QString &label)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/kio/servicemenus");
    return Tessera::Ctl::writePinServiceMenu(dir, label);
}

bool Launcher::openLiveTile(const QString &feed, const QJSValue &showPlayer)
{
    const Tessera::LiveTileTarget t = Tessera::liveTileTarget(feed, [](const QString &id) {
        const KService::Ptr s = KService::serviceByStorageId(id);
        return s && s->isValid();
    });
    switch (t.kind) {
    case Tessera::LiveTileTarget::App:
        return launchApp(t.id);
    case Tessera::LiveTileTarget::Install:
        openUrl(QUrl(t.id));
        return true;
    case Tessera::LiveTileTarget::Player: {
        // the providers know which player the tile shows; asked asynchronously
        QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("io.github.kal_thor.Tessera.Providers"), QStringLiteral("/Providers"),
                                                          QStringLiteral("io.github.kal_thor.Tessera.Providers"), QStringLiteral("RaisePlayer"));
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 3000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, showPlayer] {
            watcher->deleteLater();
            const QDBusPendingReply<QString> reply = *watcher;
            if (reply.isError()) return;
            const QString id = Tessera::playerLaunchId(reply.value());
            if (id.isEmpty()) return;
            if (showPlayer.isCallable()) {
                QJSValue(showPlayer).call({QJSValue(id.chopped(8)), QJSValue(id)});
            } else {
                launchApp(id);
            }
        });
        return true;
    }
    case Tessera::LiveTileTarget::None:
        break;
    }
    return false;
}

void Launcher::openUrl(const QUrl &url)
{
    if (!url.isValid()) {
        return;
    }
    auto *job = new KIO::OpenUrlJob(url);
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
    job->start();
}

QUrl Launcher::placeUrl(const QString &kind) const
{
    if (kind == u"network") {
        return QUrl(QStringLiteral("remote:/"));
    }
    QStandardPaths::StandardLocation loc = QStandardPaths::HomeLocation;
    if (kind == u"documents") {
        loc = QStandardPaths::DocumentsLocation;
    } else if (kind == u"pictures") {
        loc = QStandardPaths::PicturesLocation;
    } else if (kind == u"downloads") {
        loc = QStandardPaths::DownloadLocation;
    } else if (kind == u"music") {
        loc = QStandardPaths::MusicLocation;
    } else if (kind == u"videos") {
        loc = QStandardPaths::MoviesLocation;
    }
    return QUrl::fromLocalFile(QStandardPaths::writableLocation(loc));
}

void Launcher::openPlace(const QString &kind)
{
    openUrl(placeUrl(kind));
}

void Launcher::openSystemSettings(const QString &module)
{
    auto *job = new KIO::CommandLauncherJob(QStringLiteral("systemsettings"), module.isEmpty() ? QStringList() : QStringList{module});
    job->setDesktopName(QStringLiteral("systemsettings"));
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
    job->start();
}

QVariantList Launcher::appActions(const QString &storageId) const
{
    QVariantList out;
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service) {
        return out;
    }
    const auto actions = service->actions();
    for (const KServiceAction &a : actions) {
        if (a.noDisplay() || a.isSeparator() || a.text().isEmpty()) {
            continue;
        }
        out << QVariantMap{
            {QStringLiteral("name"), a.name()},
            {QStringLiteral("text"), a.text()},
            {QStringLiteral("icon"), a.icon()},
        };
    }
    return out;
}

bool Launcher::runAppAction(const QString &storageId, const QString &actionName)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service) {
        return false;
    }
    const auto actions = service->actions();
    for (const KServiceAction &a : actions) {
        if (a.name() == actionName) {
            auto *job = new KIO::ApplicationLauncherJob(a);
            job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
            job->start();
            KActivities::ResourceInstance::notifyAccessed(QUrl(QStringLiteral("applications:") + service->storageId()), QStringLiteral(TESSERA_PLUGIN_ID));
            return true;
        }
    }
    return false;
}

bool Launcher::canEditApps() const
{
    return KService::serviceByDesktopName(QStringLiteral("org.kde.kmenuedit")) != nullptr;
}

bool Launcher::editApp(const QString &storageId)
{
    const KService::Ptr editor = KService::serviceByDesktopName(QStringLiteral("org.kde.kmenuedit"));
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!editor || !service) {
        return false;
    }
    auto *job = new KIO::CommandLauncherJob(QStringLiteral("kmenuedit"), {service->menuId()});
    job->setDesktopName(editor->desktopEntryName());
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoErrorHandlingEnabled));
    job->start();
    return true;
}

QUrl Launcher::desktopFileUrl(const QString &storageId) const
{
    const KService::Ptr s = KService::serviceByStorageId(storageId);
    return s ? QUrl::fromLocalFile(s->entryPath()) : QUrl();
}

