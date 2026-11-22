// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import Tessera.Native

PC3.Menu {
    // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
    onVisibleChanged: Menus.track(this)
    id: tileMenuRoot
    property var tileModel
    property bool locked: false      // Lock layout: nothing that moves, resizes or unpins
    property var tileData: ({})
    property var actions: []
    property Item returnFocus: null
    signal done()
    readonly property string recentStorageId: tileData.type === "app" && tileData.installed ? (tileData.key || "") : ""
    // ---- the app's recent files (Settings → General; read only while the menu is open) ----
    property int recentLimit: 5
    readonly property int recentSourceLimit: Math.max(0, recentLimit)
    signal recentChosen(url url)
    AppRecentFiles {
        id: recentSource
        storageId: tileMenuRoot.visible && tileMenuRoot.recentSourceLimit > 0 ? tileMenuRoot.recentStorageId : ""
        limit: Math.max(1, tileMenuRoot.recentSourceLimit)
    }
    property var recentItems: recentSource.items
    onRecentChosen: (url) => { if (Launcher.openWithApp(tileMenuRoot.recentStorageId, url)) tileMenuRoot.done() }
    signal customColorRequested(var tileData)
    signal imageRequested(var tileData)
    signal renameRequested(var tileData)
    // A closed menu must hand keyboard focus back, or type-to-search stops working.
    // Rename starts only after the menu has fully closed and handed focus back,
    // otherwise the name field loses focus straight away.
    property var pendingRename: null
    onClosed: {
        if (returnFocus) returnFocus.forceActiveFocus()
        if (pendingRename) { const t = pendingRename; pendingRename = null; renameRequested(t) }
    }

    // folders this tile could go into (from the tile area); "Move to folder" lists them, so a
    // tile can be put in a folder from the keyboard (Menu key) too
    property var folderTargetsFor: null
    property var folderTargets: []
    function openFor(data, parentItem, x, y) {
        tileData = data
        folderTargets = folderTargetsFor && data.type !== "folder" ? folderTargetsFor(data) : []
        actions = data.type === "app" && data.installed ? Launcher.appActions(data.key) : []
        returnFocus = parentItem
        popup(parentItem, x, y)
    }

    Instantiator {
        model: tileMenuRoot.actions
        delegate: PC3.MenuItem {
            required property var modelData
            text: modelData.text
            icon.name: modelData.icon
            onTriggered: if (Launcher.runAppAction(tileMenuRoot.tileData.key, modelData.name)) tileMenuRoot.done()
        }
        onObjectAdded: (index, object) => tileMenuRoot.insertItem(index, object)
        onObjectRemoved: (index, object) => tileMenuRoot.removeItem(object)
    }
    PC3.MenuSeparator { visible: tileMenuRoot.actions.length > 0 }
    PC3.MenuItem {
        id: recentHeader
        objectName: "recentFilesHeader"
        visible: tileMenuRoot.recentItems.length > 0
        height: visible ? implicitHeight : 0
        enabled: false
        text: i18nc("@title:menu an app's recently opened files", "Recent files")
    }
    Instantiator {
        model: tileMenuRoot.recentItems
        delegate: PC3.MenuItem {
            required property var modelData
            readonly property string recentUrl: modelData.url
            text: modelData.name
            icon.name: modelData.iconName
            onTriggered: tileMenuRoot.recentChosen(recentUrl)
        }
        onObjectAdded: (index, object) => {
            let at = 0
            while (at < tileMenuRoot.count && tileMenuRoot.itemAt(at) !== recentHeader) ++at
            tileMenuRoot.insertItem(at + 1 + index, object)
        }
        onObjectRemoved: (index, object) => tileMenuRoot.removeItem(object)
    }
    PC3.MenuItem {
        objectName: "forgetRecentFiles"
        visible: tileMenuRoot.recentItems.length > 0
        height: visible ? implicitHeight : 0
        text: i18nc("@action:inmenu", "Forget Recent Files")
        icon.name: "edit-clear-history"
        onTriggered: recentSource.forget()
    }
    PC3.MenuSeparator { visible: tileMenuRoot.recentItems.length > 0; height: visible ? implicitHeight : 0 }
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Rename folder…")
        icon.name: "edit-rename"
        visible: tileMenuRoot.tileData.type === "folder"
        height: visible ? implicitHeight : 0
        onTriggered: tileMenuRoot.pendingRename = tileMenuRoot.tileData
    }
    // Folders: arrange their tiles automatically or by hand, independently of the menu.
    readonly property alias arrangeMenu: arrangeSub
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: arrangeSub
        objectName: "arrangeMenu"
        title: i18nc("@title:menu", "Arrange tiles")
        icon.name: "view-grid-symbolic"
        enabled: tileMenuRoot.tileData.type === "folder" && !tileMenuRoot.locked
        Repeater {
            model: [
                { value: "", text: i18nc("@action:inmenu folder arrangement", "Same as the rest of the menu") },
                { value: "auto", text: i18nc("@action:inmenu folder arrangement", "Automatic") },
                { value: "manual", text: i18nc("@action:inmenu folder arrangement", "Manual") }
            ]
            PC3.MenuItem {
                required property var modelData
                text: modelData.text
                checkable: true
                autoExclusive: true
                checked: (tileMenuRoot.tileData.arrange || "") === modelData.value
                onTriggered: tileMenuRoot.tileModel.setFolderArrangement(tileMenuRoot.tileData.id, modelData.value)
            }
        }
    }
    // Folders: their own width, like groups (or the group's width)
    readonly property alias folderWidthMenu: folderWidthSub
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: folderWidthSub
        objectName: "folderWidthMenu"
        title: i18nc("@title:menu", "Folder width")
        icon.name: "distribute-horizontal-x"
        enabled: tileMenuRoot.tileData.type === "folder" && !tileMenuRoot.locked
        readonly property int widest: {
            let w = 1
            for (const c of (tileMenuRoot.tileData.children || [])) w = Math.max(w, c.w || 1)
            return w
        }
        PC3.MenuItem {
            text: i18nc("@action:inmenu folder width", "Same as the group")
            checkable: true
            autoExclusive: true
            checked: !tileMenuRoot.tileData.ownWidth
            onTriggered: tileMenuRoot.tileModel.setFolderWidth(tileMenuRoot.tileData.id, 0)
        }
        PC3.MenuSeparator {}
        Repeater {
            model: Math.max(0, 12 - Math.min(12, folderWidthSub.widest) + 1)
            PC3.MenuItem {
                required property int index
                readonly property int cells: folderWidthSub.widest + index
                text: i18ncp("@action:inmenu folder width", "%1 tile", "%1 tiles", cells)
                checkable: true
                autoExclusive: true
                checked: !!tileMenuRoot.tileData.ownWidth && tileMenuRoot.tileData.folderWidth === cells
                onTriggered: tileMenuRoot.tileModel.setFolderWidth(tileMenuRoot.tileData.id, cells)
            }
        }
    }
    // Folders: keep empty rows to place tiles in (or fit the tiles)
    readonly property alias folderHeightMenu: folderHeightSub
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: folderHeightSub
        objectName: "folderHeightMenu"
        title: i18nc("@title:menu", "Folder height")
        icon.name: "distribute-vertical-y"
        enabled: tileMenuRoot.tileData.type === "folder" && !tileMenuRoot.locked
        readonly property int tallest: {
            let h = 1
            for (const c of (tileMenuRoot.tileData.children || [])) h = Math.max(h, c.h || 1)
            return h
        }
        PC3.MenuItem {
            text: i18nc("@action:inmenu folder height", "Fit the tiles")
            checkable: true
            autoExclusive: true
            checked: !tileMenuRoot.tileData.ownHeight
            onTriggered: tileMenuRoot.tileModel.setFolderHeight(tileMenuRoot.tileData.id, 0)
        }
        PC3.MenuSeparator {}
        Repeater {
            model: Math.max(0, 12 - Math.min(12, folderHeightSub.tallest) + 1)
            PC3.MenuItem {
                required property int index
                readonly property int rows: folderHeightSub.tallest + index
                text: i18ncp("@action:inmenu folder height", "%1 row", "%1 rows", rows)
                checkable: true
                autoExclusive: true
                checked: !!tileMenuRoot.tileData.ownHeight && tileMenuRoot.tileData.folderHeight === rows
                onTriggered: tileMenuRoot.tileModel.setFolderHeight(tileMenuRoot.tileData.id, rows)
            }
        }
    }
    // Live tiles: shown for tiles that have (or had) live content
    LiveFeed {
        id: menuFeed
        feedId: tileMenuRoot.tileData && tileMenuRoot.tileData.type !== "folder" ? (tileMenuRoot.tileData.feed || "") : ""
    }
    PC3.MenuItem {
        objectName: "liveToggle"
        readonly property bool on: tileMenuRoot.tileData.liveEnabled !== false
        visible: tileMenuRoot.tileData.type === "app" && (menuFeed.available || !on)
        height: visible ? implicitHeight : 0
        text: on ? i18nc("@action:inmenu", "Turn live tile off") : i18nc("@action:inmenu", "Turn live tile on")
        icon.name: on ? "media-playback-pause" : "media-playback-start"
        onTriggered: tileMenuRoot.tileModel.setLiveEnabled(tileMenuRoot.tileData.id, !on)
    }
    PC3.MenuItem {
        objectName: "nameToggle"
        // small tiles never show a name
        readonly property bool available: tileMenuRoot.tileData.size !== "small"
        visible: available
        height: visible ? implicitHeight : 0
        text: tileMenuRoot.tileData.hideName ? i18nc("@action:inmenu", "Show name") : i18nc("@action:inmenu", "Hide name")
        icon.name: tileMenuRoot.tileData.hideName ? "visibility" : "hint"
        onTriggered: tileMenuRoot.tileModel.setTileNameHidden(tileMenuRoot.tileData.id, !tileMenuRoot.tileData.hideName)
    }
    readonly property alias unpinItem: unpinEntry
    PC3.MenuItem {
        id: unpinEntry
        enabled: !tileMenuRoot.locked
        text: i18nc("@action:inmenu", "Unpin from Start")
        icon.name: "window-unpin"
        onTriggered: tileMenuRoot.tileModel.removeTile(tileMenuRoot.tileData.id)
    }
    readonly property alias folderTargetMenu: folderTargetSub
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: folderTargetSub
        objectName: "folderTargetMenu"
        title: i18nc("@title:menu", "Move to folder")
        icon.name: "folder-new"
        enabled: tileMenuRoot.folderTargets.length > 0 && !tileMenuRoot.locked
        Instantiator {
            model: tileMenuRoot.folderTargets
            delegate: PC3.MenuItem {
                required property var modelData
                required property int index
                readonly property string folderId: modelData.id
                text: modelData.name || i18nc("@action:inmenu folder without a name, %1 its number", "Folder %1", index + 1)
                icon.name: "folder"
                onTriggered: tileMenuRoot.tileModel.moveIntoFolder(tileMenuRoot.tileData.id, folderId)
            }
            onObjectAdded: (index, object) => folderTargetSub.insertItem(index, object)
            onObjectRemoved: (index, object) => folderTargetSub.removeItem(object)
        }
    }
    readonly property alias resizeMenu: resizeSub
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: resizeSub
        enabled: !tileMenuRoot.locked
        title: i18nc("@title:menu", "Resize")
        icon.name: "transform-scale"
        Repeater {
            model: [
                { value: "small", text: i18nc("@action:inmenu tile size", "Small") },
                { value: "medium", text: i18nc("@action:inmenu tile size", "Medium") },
                { value: "wide", text: i18nc("@action:inmenu tile size", "Wide") },
                { value: "large", text: i18nc("@action:inmenu tile size", "Large") }
            ]
            PC3.MenuItem {
                required property var modelData
                text: modelData.text
                checkable: true
                checked: tileMenuRoot.tileData.size === modelData.value
                onTriggered: tileMenuRoot.tileModel.resizeTile(tileMenuRoot.tileData.id, modelData.value)
            }
        }
    }
    readonly property alias colourMenu: colourSub
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: colourSub
        title: i18nc("@title:menu", "Colour")
        icon.name: "color-management"
        PC3.MenuItem {
            id: defaultItem
            text: i18nc("@action:inmenu tile colour, %1 = the default's name", "Default (%1)", tileMenuRoot.colourName(tileMenuRoot.defaultColour))
            checkable: true
            checked: !tileMenuRoot.tileData.color
            onTriggered: tileMenuRoot.tileModel.setTileColor(tileMenuRoot.tileData.id, "")
        }
        PC3.MenuSeparator {}
        PC3.MenuItem {
            id: accentItem
            text: i18nc("@action:inmenu tile colour", "Accent colour")
            checkable: true
            checked: tileMenuRoot.tileData.color === "accent"
            onTriggered: tileMenuRoot.tileModel.setTileColor(tileMenuRoot.tileData.id, "accent")
        }
        PC3.MenuItem {
            id: clearItem
            text: i18nc("@action:inmenu tile colour", "Clear")
            checkable: true
            checked: tileMenuRoot.tileData.color === "clear"
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Rectangle { // an empty swatch: just its outline
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    color: "transparent"
                    border.width: clearItem.checked ? 2 : 1
                    border.color: clearItem.checked ? Kirigami.Theme.textColor : Qt.alpha(Kirigami.Theme.textColor, 0.5)
                }
                PC3.Label { text: clearItem.text; font.bold: clearItem.checked; Layout.fillWidth: true }
            }
            onTriggered: tileMenuRoot.tileModel.setTileColor(tileMenuRoot.tileData.id, "clear")
        }
        PC3.MenuItem {
            id: clearMatteItem
            text: i18nc("@action:inmenu tile colour", "Clear matte")
            checkable: true
            checked: tileMenuRoot.tileData.color === "clearmatte"
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Rectangle { // an empty swatch: just its outline
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    color: "transparent"
                    border.width: clearMatteItem.checked ? 2 : 1
                    border.color: clearMatteItem.checked ? Kirigami.Theme.textColor : Qt.alpha(Kirigami.Theme.textColor, 0.5)
                }
                PC3.Label { text: clearMatteItem.text; font.bold: clearMatteItem.checked; Layout.fillWidth: true }
            }
            onTriggered: tileMenuRoot.tileModel.setTileColor(tileMenuRoot.tileData.id, "clearmatte")
        }
        PC3.MenuItem {
            id: noneItem
            text: i18nc("@action:inmenu tile colour", "None (no background)")
            checkable: true
            checked: tileMenuRoot.tileData.color === "none"
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Rectangle { // an empty swatch: just its outline
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    color: "transparent"
                    border.width: noneItem.checked ? 2 : 1
                    border.color: noneItem.checked ? Kirigami.Theme.textColor : Qt.alpha(Kirigami.Theme.textColor, 0.5)
                }
                PC3.Label { text: noneItem.text; font.bold: noneItem.checked; Layout.fillWidth: true }
            }
            onTriggered: tileMenuRoot.tileModel.setTileColor(tileMenuRoot.tileData.id, "none")
        }
        PC3.MenuSeparator {}
        Repeater {
            // Neutral, original palette.
            model: [
                { value: "#c0392b", text: i18nc("@action:inmenu tile colour", "Red") },
                { value: "#d35400", text: i18nc("@action:inmenu tile colour", "Orange") },
                { value: "#b7950b", text: i18nc("@action:inmenu tile colour", "Gold") },
                { value: "#27ae60", text: i18nc("@action:inmenu tile colour", "Green") },
                { value: "#16a085", text: i18nc("@action:inmenu tile colour", "Teal") },
                { value: "#2980b9", text: i18nc("@action:inmenu tile colour", "Blue") },
                { value: "#8e44ad", text: i18nc("@action:inmenu tile colour", "Purple") },
                { value: "#c2185b", text: i18nc("@action:inmenu tile colour", "Pink") },
                { value: "#5d6d7e", text: i18nc("@action:inmenu tile colour", "Slate") },
                { value: "#2c3e50", text: i18nc("@action:inmenu tile colour", "Midnight") }
            ]
            PC3.MenuItem {
                id: swatchItem
                required property var modelData
                text: modelData.text
                checkable: true
                // a real colour swatch (theme icons can't be tinted reliably)
                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Rectangle {
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        color: swatchItem.modelData.value
                        border.width: swatchItem.checked ? 2 : 1
                        border.color: swatchItem.checked ? Kirigami.Theme.textColor : Qt.alpha(Kirigami.Theme.textColor, 0.3)
                    }
                    PC3.Label { text: swatchItem.text; font.bold: swatchItem.checked; Layout.fillWidth: true }
                }
                checked: tileMenuRoot.tileData.color === modelData.value
                onTriggered: tileMenuRoot.tileModel.setTileColor(tileMenuRoot.tileData.id, modelData.value)
            }
        }
        PC3.MenuSeparator {}
        PC3.MenuItem {
            text: i18nc("@action:inmenu", "Custom colour…")
            icon.name: "color-picker"
            onTriggered: tileMenuRoot.customColorRequested(tileMenuRoot.tileData)
        }
    }
    readonly property alias styleMenu: styleSub
    readonly property alias clearColorItem: clearItem
    readonly property alias noneColorItem: noneItem
    readonly property alias clearMatteColorItem: clearMatteItem
    readonly property alias defaultColorItem: defaultItem
    readonly property alias accentColorItem: accentItem
    property var metrics: null
    readonly property string defaultColour: metrics && metrics.defaultTileColor ? metrics.defaultTileColor : "accent"
    function colourName(v) {
        return ({ accent: i18nc("@item tile colour", "Accent colour"), clear: i18nc("@item tile colour", "Clear"),
                  clearmatte: i18nc("@item tile colour", "Clear matte"), none: i18nc("@item tile colour", "None") })[v]
               || (/^#[0-9a-fA-F]{6}$/.test(v) ? v : i18nc("@item tile colour", "Accent colour"))
    }
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: styleSub
        title: i18nc("@title:menu tile look", "Style")
        icon.name: "games-config-theme"
        Repeater {
            model: [
                { value: "", text: i18nc("@action:inmenu tile style", "Same as the rest of the menu") },
                { value: "solid", text: i18nc("@action:inmenu tile style", "Solid") },
                { value: "glass", text: i18nc("@action:inmenu tile style", "Glass") },
                { value: "matte", text: i18nc("@action:inmenu tile style", "Matte") },
                { value: "satin", text: i18nc("@action:inmenu tile style", "Satin") }
            ]
            PC3.MenuItem {
                required property var modelData
                text: modelData.text
                checkable: true
                autoExclusive: true
                checked: (tileMenuRoot.tileData.style || "") === modelData.value
                onTriggered: tileMenuRoot.tileModel.setTileStyle(tileMenuRoot.tileData.id, modelData.value)
            }
        }
    }
    PC3.MenuItem {
        text: tileMenuRoot.tileData.image ? i18nc("@action:inmenu", "Change background image…")
                                          : i18nc("@action:inmenu", "Background image…")
        icon.name: "insert-image"
        onTriggered: tileMenuRoot.imageRequested(tileMenuRoot.tileData)
    }
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Remove background image")
        icon.name: "edit-clear"
        visible: !!tileMenuRoot.tileData.image
        height: visible ? implicitHeight : 0   // hidden menu items otherwise leave a gap
        onTriggered: tileMenuRoot.tileModel.setTileImage(tileMenuRoot.tileData.id, "")
    }
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Edit Application…")
        icon.name: "kmenuedit"
        visible: tileMenuRoot.tileData.type === "app" && tileMenuRoot.tileData.installed && Launcher.canEditApps()
        height: visible ? implicitHeight : 0
        onTriggered: if (Launcher.editApp(tileMenuRoot.tileData.key)) tileMenuRoot.done()
    }
    PC3.MenuSeparator {}
    PC3.MenuItem {
        text: i18nc("@action:inmenu", "Configure Tessera…")
        icon.name: "configure"
        onTriggered: { tileMenuRoot.done(); Plasmoid.internalAction("configure").trigger() }
    }
}
