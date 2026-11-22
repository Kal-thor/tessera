// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import Tessera.Native

// Right-click / Menu-key appMenuRoot for an app (list rows, Recently added, Most used).
PC3.Menu {
    // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
    onVisibleChanged: Menus.track(this)
    id: appMenuRoot
    property string storageId
    property var actions: []
    property var tileModel: null
    property bool pinned: false
    property Item returnFocus: null
    signal done()
    readonly property string recentStorageId: storageId
    // ---- the app's recent files (Settings → General; read only while the menu is open) ----
    property int recentLimit: 5
    readonly property int recentSourceLimit: Math.max(0, recentLimit)
    signal recentChosen(url url)
    AppRecentFiles {
        id: recentSource
        storageId: appMenuRoot.visible && appMenuRoot.recentSourceLimit > 0 ? appMenuRoot.recentStorageId : ""
        limit: Math.max(1, appMenuRoot.recentSourceLimit)
    }
    property var recentItems: recentSource.items
    onRecentChosen: (url) => { if (Launcher.openWithApp(appMenuRoot.recentStorageId, url)) appMenuRoot.done() }
    // A closed menu must hand keyboard focus back, or type-to-search stops working.
    onClosed: if (returnFocus) returnFocus.forceActiveFocus()   // an action ran: the start appMenuRoot should close

    function openFor(id, parentItem, x, y) {
        storageId = id
        actions = Launcher.appActions(id)
        pinned = tileModel ? tileModel.isPinned(id) : false
        returnFocus = parentItem
        popup(parentItem, x, y)
    }

    Instantiator {
        model: appMenuRoot.actions
        delegate: PC3.MenuItem {
            required property var modelData
            text: modelData.text
            icon.name: modelData.icon
            onTriggered: if (Launcher.runAppAction(appMenuRoot.storageId, modelData.name)) appMenuRoot.done()
        }
        onObjectAdded: (index, object) => appMenuRoot.insertItem(index, object)
        onObjectRemoved: (index, object) => appMenuRoot.removeItem(object)
    }
    PC3.MenuSeparator { visible: appMenuRoot.actions.length > 0 }
    PC3.MenuItem {
        id: recentHeader
        objectName: "recentFilesHeader"
        visible: appMenuRoot.recentItems.length > 0
        height: visible ? implicitHeight : 0
        enabled: false
        text: i18nc("@title:menu an app's recently opened files", "Recent files")
    }
    Instantiator {
        model: appMenuRoot.recentItems
        delegate: PC3.MenuItem {
            required property var modelData
            readonly property string recentUrl: modelData.url
            text: modelData.name
            icon.name: modelData.iconName
            onTriggered: appMenuRoot.recentChosen(recentUrl)
        }
        onObjectAdded: (index, object) => {
            let at = 0
            while (at < appMenuRoot.count && appMenuRoot.itemAt(at) !== recentHeader) ++at
            appMenuRoot.insertItem(at + 1 + index, object)
        }
        onObjectRemoved: (index, object) => appMenuRoot.removeItem(object)
    }
    PC3.MenuItem {
        objectName: "forgetRecentFiles"
        visible: appMenuRoot.recentItems.length > 0
        height: visible ? implicitHeight : 0
        text: i18nc("@action:inmenu", "Forget Recent Files")
        icon.name: "edit-clear-history"
        onTriggered: recentSource.forget()
    }
    PC3.MenuSeparator { visible: appMenuRoot.recentItems.length > 0; height: visible ? implicitHeight : 0 }
    PC3.MenuItem {
        text: appMenuRoot.pinned ? i18nc("@action:inmenu", "Unpin from Start") : i18nc("@action:inmenu", "Pin to Start")
        icon.name: appMenuRoot.pinned ? "window-unpin" : "window-pin"
        visible: appMenuRoot.tileModel !== null && !appMenuRoot.tileModel.readOnly
        onTriggered: appMenuRoot.pinned ? appMenuRoot.tileModel.unpin(appMenuRoot.storageId) : appMenuRoot.tileModel.pinApp(appMenuRoot.storageId)
    }
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Open")
        icon.name: "media-playback-start"
        onTriggered: if (Launcher.launchApp(appMenuRoot.storageId)) appMenuRoot.done()
    }
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Edit Application…")
        icon.name: "kmenuedit"
        visible: Launcher.canEditApps()
        onTriggered: if (Launcher.editApp(appMenuRoot.storageId)) appMenuRoot.done()
    }
    PC3.MenuSeparator {}
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Configure Tessera…")
        icon.name: "configure"
        onTriggered: { appMenuRoot.done(); Plasmoid.internalAction("configure").trigger() }
    }
}
