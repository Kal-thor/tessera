// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import Tessera.Native

// Right-click / Menu-key resultMenuRoot for a KRunner search result.
PC3.Menu {
    // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
    onVisibleChanged: Menus.track(this)
    id: resultMenuRoot
    property var results       // SearchModel
    property var tileModel: null
    property int row: -1
    property var actions: []
    property var target: ({})
    property bool pinned: false
    property var appActions: []   // desktop-file actions when the result is an app
    property Item returnFocus: null
    signal done()
    onClosed: if (returnFocus) returnFocus.forceActiveFocus()

    function openFor(r, parentItem, x, y) {
        row = r
        actions = results.actionsAt(r)
        target = results.pinTargetAt(r)
        appActions = target.kind === "app" ? Launcher.appActions(target.storageId) : []
        returnFocus = parentItem.ListView.view || parentItem
        pinned = !!tileModel && target.kind !== "" &&
            tileModel.isPinned(target.kind === "app" ? target.storageId : target.url.toString())
        popup(parentItem, x, y)
    }

    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Open")
        icon.name: "media-playback-start"
        onTriggered: if (resultMenuRoot.results.runRow(resultMenuRoot.row)) resultMenuRoot.done()
    }
    Instantiator {
        model: resultMenuRoot.actions
        delegate: PC3.MenuItem {
            required property var modelData
            required property int index
            text: modelData.text
            icon.name: modelData.icon
            onTriggered: if (resultMenuRoot.results.runActionAt(resultMenuRoot.row, index)) resultMenuRoot.done()
        }
        onObjectAdded: (index, object) => resultMenuRoot.insertItem(index + 1, object)
        onObjectRemoved: (index, object) => resultMenuRoot.removeItem(object)
    }
    Instantiator {
        model: resultMenuRoot.appActions
        delegate: PC3.MenuItem {
            required property var modelData
            text: modelData.text
            icon.name: modelData.icon
            onTriggered: if (Launcher.runAppAction(resultMenuRoot.target.storageId, modelData.name)) resultMenuRoot.done()
        }
        onObjectAdded: (index, object) => resultMenuRoot.insertItem(1 + resultMenuRoot.actions.length + index, object)
        onObjectRemoved: (index, object) => resultMenuRoot.removeItem(object)
    }
    PC3.MenuSeparator { visible: pinItem.visible }
    PC3.MenuItem {
        id: pinItem
        visible: resultMenuRoot.tileModel !== null && resultMenuRoot.target.kind !== "" && resultMenuRoot.target.kind !== undefined && !resultMenuRoot.tileModel.readOnly
        text: resultMenuRoot.pinned ? i18nc("@action:inmenu", "Unpin from Start") : i18nc("@action:inmenu", "Pin to Start")
        icon.name: resultMenuRoot.pinned ? "window-unpin" : "window-pin"
        onTriggered: {
            const t = resultMenuRoot.target
            const key = t.kind === "app" ? t.storageId : t.url.toString()
            if (resultMenuRoot.pinned) resultMenuRoot.tileModel.unpin(key)
            else if (t.kind === "app") resultMenuRoot.tileModel.pinApp(t.storageId)
            else resultMenuRoot.tileModel.pinUrl(t.url, t.title, t.iconName)
        }
    }
}
