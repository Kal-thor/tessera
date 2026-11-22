// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QJSValue>
#include <QObject>
#include <QWindow>
#include <QUrl>
#include <QtQml/qqmlregistration.h>



class Launcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE bool launchApp(const QString &storageId);
    // opens a file with that app (an app's recent files)
    Q_INVOKABLE bool openWithApp(const QString &storageId, const QUrl &url);
    // Power-user menu: fixed tool ids ("apps", "power", "sysinfo", "disks", "monitor",
    // "terminal", "files", "settings", "run"). Never accepts arbitrary commands.
    Q_INVOKABLE bool canLaunchTool(const QString &tool) const;
    Q_INVOKABLE bool launchTool(const QString &tool);
    Q_INVOKABLE QString toolName(const QString &tool) const; // resolved app name, "" if none
    Q_INVOKABLE void openUrl(const QUrl &url);
    // blur behind a whole window (the full-screen mode's)
    Q_INVOKABLE void setWindowBlur(QWindow *window, bool enable);
    // is KWin's blur effect on (Desktop Effects → Blur)?
    Q_INVOKABLE bool blurAvailable() const;
    // Click on a built-in live tile: its app (clock, weather, calendar), the app's page in the
    // software centre when none is installed, or the player that's playing. False = nothing to open.
    // For the media tile, `showPlayer(appId, storageId)` is called once the player is known:
    // the caller brings its window forward (or starts it).
    Q_INVOKABLE bool openLiveTile(const QString &feed, const QJSValue &showPlayer = QJSValue());
    // the Dolphin/desktop right-click entry: "start" (Pin to Start) or "tessera"
    Q_INVOKABLE bool setPinMenuLabel(const QString &label);
    // "home", "documents", "pictures", "downloads", "music", "videos"
    Q_INVOKABLE void openPlace(const QString &kind);
    Q_INVOKABLE void openSystemSettings(const QString &module = {});
    Q_INVOKABLE QUrl placeUrl(const QString &kind) const;

    // Desktop-file actions ("New Window", "New Private Window", …) for the context menu.
    // Each entry: { name, text, icon }.
    Q_INVOKABLE QVariantList appActions(const QString &storageId) const;
    Q_INVOKABLE bool runAppAction(const QString &storageId, const QString &actionName);
    // Opens the KDE menu editor on this app (if kmenuedit is installed).
    Q_INVOKABLE bool editApp(const QString &storageId);
    Q_INVOKABLE bool canEditApps() const;
    Q_INVOKABLE QUrl desktopFileUrl(const QString &storageId) const;
};
