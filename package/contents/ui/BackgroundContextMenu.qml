// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3

// Right-click on empty parts of the bgMenuRoot (tile area, rail background).
PC3.Menu {
    // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
    onVisibleChanged: Menus.track(this)
    id: bgMenuRoot
    property var tileModel: null
    property bool locked: false
    signal lockToggled(bool lock)
    // [{ id, name }] (SavedLayouts.list())
    property var savedLayouts: []
    signal loadLayout(string id)
    signal saveLayoutRequested()
    signal manageLayoutsRequested()
    signal importKickoffRequested()
    signal done()
    onClosed: if (parent) parent.forceActiveFocus()
    // Undo / Redo (also Ctrl+Z, Ctrl+Shift+Z) for layout changes
    PC3.MenuItem {
        objectName: "undoLayout"
        text: i18nc("@action:inmenu undo a change to the tiles", "Undo")
        icon.name: "edit-undo"
        enabled: bgMenuRoot.tileModel !== null && bgMenuRoot.tileModel.canUndo
        onTriggered: bgMenuRoot.tileModel.undo()
    }
    PC3.MenuItem {
        objectName: "redoLayout"
        text: i18nc("@action:inmenu redo a change to the tiles", "Redo")
        icon.name: "edit-redo"
        enabled: bgMenuRoot.tileModel !== null && bgMenuRoot.tileModel.canRedo
        onTriggered: bgMenuRoot.tileModel.redo()
    }
    PC3.Menu {
        id: layoutsSub
        objectName: "layoutsMenu"
        onVisibleChanged: Menus.track(this)
        title: i18nc("@title:menu saved tile layouts", "Layouts")
        icon.name: "view-list-icons"
        PC3.MenuItem {
            objectName: "noSavedLayouts"
            visible: bgMenuRoot.savedLayouts.length === 0
            height: visible ? implicitHeight : 0
            enabled: false
            text: i18nc("@item:inmenu", "No saved layouts yet")
        }
        Instantiator {
            model: bgMenuRoot.savedLayouts
            delegate: PC3.MenuItem {
                required property var modelData
                readonly property string layoutId: modelData.id
                text: modelData.name
                icon.name: "view-grid-symbolic"
                onTriggered: bgMenuRoot.loadLayout(layoutId)
            }
            onObjectAdded: (index, object) => layoutsSub.insertItem(index + 1, object)
            onObjectRemoved: (index, object) => layoutsSub.removeItem(object)
        }
        PC3.MenuSeparator {}
        PC3.MenuItem {
            objectName: "saveLayoutAs"
            text: i18nc("@action:inmenu", "Save Current Layout As…")
            icon.name: "document-save-as"
            onTriggered: bgMenuRoot.saveLayoutRequested()
        }
        PC3.MenuItem {
            objectName: "importKickoffFavorites"
            text: i18nc("@action:inmenu", "Import Kickoff Favourites")
            icon.name: "document-import"
            onTriggered: bgMenuRoot.importKickoffRequested()
        }
        PC3.MenuItem {
            objectName: "manageLayouts"
            text: i18nc("@action:inmenu", "Manage Layouts…")
            icon.name: "configure"
            onTriggered: bgMenuRoot.manageLayoutsRequested()
        }
    }
    PC3.MenuItem {
        objectName: "lockLayout"
        text: i18nc("@action:inmenu", "Lock layout")
        icon.name: "object-locked"
        checkable: true
        checked: bgMenuRoot.locked
        onTriggered: bgMenuRoot.lockToggled(!bgMenuRoot.locked)
    }
    PC3.MenuSeparator {}
    PC3.MenuItem {
        objectName: "addClockTile"
        text: i18nc("@action:inmenu", "Add a clock tile")
        icon.name: "clock"
        enabled: bgMenuRoot.tileModel !== null
        onTriggered: bgMenuRoot.tileModel.pinLive("tessera.clock", "wide")
    }
    PC3.MenuItem {
        objectName: "addWeatherTile"
        text: i18nc("@action:inmenu", "Add a weather tile")
        icon.name: "weather-few-clouds"
        enabled: bgMenuRoot.tileModel !== null
        onTriggered: bgMenuRoot.tileModel.pinLive("tessera.weather", "wide")
    }
    PC3.MenuItem {
        objectName: "addCalendarTile"
        text: i18nc("@action:inmenu", "Add a calendar tile")
        icon.name: "view-calendar"
        enabled: bgMenuRoot.tileModel !== null
        onTriggered: bgMenuRoot.tileModel.pinLive("tessera.calendar", "wide")
    }
    PC3.MenuItem {
        objectName: "addMediaTile"
        text: i18nc("@action:inmenu", "Add a media tile")
        icon.name: "media-playback-start"
        enabled: bgMenuRoot.tileModel !== null
        onTriggered: bgMenuRoot.tileModel.pinLive("tessera.media", "medium")
    }
    PC3.MenuSeparator {}
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Configure Tessera…")
        icon.name: "configure"
        onTriggered: { bgMenuRoot.done(); Plasmoid.internalAction("configure").trigger() }
    }
}
