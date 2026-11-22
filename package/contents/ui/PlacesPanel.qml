// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import Tessera.Native

// Side bar → Places, laid out like Kickoff's: categories on the left (Favorites while you have
// some, Computer = Dolphin's places, network locations and drives, History = recent files,
// Frequently used), the chosen category's entries on the right. Opening, pinning and ejecting are
// the launcher's job: the panel only asks (openRequested / pinRequested / ejectRequested).
FocusScope {
    id: panel
    property Metrics metrics: Metrics {}
    property var highlightOverride: null
    property bool flatControls: false      // Settings → Appearance → Buttons and rows: Tessera
    property var favorites: []                 // URL strings, in the user's order
    property var sections: ["favorites", "places", "network", "devices", "recent", "frequent"]
    signal openRequested(var entry)
    signal pinRequested(var entry)
    signal ejectRequested(var entry)
    signal favoritesEdited(var list)
    signal closeRequested()

    PlacesSource { id: source }
    FileUsageModel { id: recentModel; mode: "recent"; limit: panel.visible ? 8 : 0 }
    FileUsageModel { id: frequentModel; mode: "frequent"; limit: panel.visible ? 8 : 0 }
    property var placesData: source.places
    property var networkData: source.network
    property var devicesData: source.devices
    property var recentData: recentModel.items
    property var frequentData: frequentModel.items
    property var describe: (url) => source.describe(url)

    readonly property var titles: ({
        favorites: i18nc("@title places section", "Favorites"),
        places: i18nc("@title places section", "Places"),
        network: i18nc("@title places section", "Network"),
        devices: i18nc("@title places section", "Drives"),
        recent: i18nc("@title places section", "Recent files"),
        frequent: i18nc("@title places section", "Frequently used")
    })
    readonly property var safeFavorites: source.sanitizeFavorites(favorites || [])
    readonly property var favoriteEntries: safeFavorites.map(url => Object.assign({ url: url, group: "favorites" }, describe(url)))
    function entriesFor(section) {
        if (sections.indexOf(section) < 0) return []
        switch (section) {
        case "favorites": return favoriteEntries
        case "places": return placesData || []
        case "network": return networkData || []
        case "devices": return devicesData || []
        case "recent": return (recentData || []).map(e => Object.assign({ group: "recent" }, e))
        case "frequent": return (frequentData || []).map(e => Object.assign({ group: "frequent" }, e))
        }
        return []
    }
    readonly property var order: ["favorites", "places", "network", "devices", "recent", "frequent"]
    readonly property var allCategories: [
        { id: "favorites", name: i18nc("@title places category", "Favorites"), icon: "starred-symbolic", sections: ["favorites"] },
        { id: "computer", name: i18nc("@title places category", "Computer"), icon: "computer", sections: ["places", "network", "devices"] },
        { id: "history", name: i18nc("@title places category", "History"), icon: "view-history", sections: ["recent"] },
        { id: "frequent", name: i18nc("@title places category", "Frequently used"), icon: "view-statistics", sections: ["frequent"] }
    ]
    // categories with something turned on (Favorites also needs at least one favourite)
    readonly property var categories: allCategories.filter(c => c.id === "favorites"
        ? sections.indexOf("favorites") >= 0 && favoriteEntries.length > 0
        : c.sections.some(s => sections.indexOf(s) >= 0))
    property string chosen: ""
    readonly property string category: categories.some(c => c.id === chosen) ? chosen
        : categories.some(c => c.id === "computer") ? "computer" : (categories.length ? categories[0].id : "")
    readonly property var categorySections: (allCategories.find(c => c.id === category) || { sections: [] }).sections
    function choose(id) { if (categories.some(c => c.id === id)) chosen = id }
    // the chosen category's entries in display order (keyboard navigation and tests)
    readonly property var rows: {
        const out = []
        for (const s of order) if (categorySections.indexOf(s) >= 0) entriesFor(s).forEach((e, i) => out.push({ section: s, index: i, entry: e }))
        return out
    }

    // the real actions (FullRepresentation calls these for the signals above)
    function openEntry(e) {
        if (!e) return false
        if (e.id !== undefined && ["places", "network", "devices"].indexOf(e.group) >= 0) return source.open(e.id)
        if (e.url) { Launcher.openUrl(e.url); return true }
        return false
    }
    function ejectEntry(e) { return e && e.id !== undefined ? source.eject(e.id) : false }

    // ---- favourites ----
    function isFavorite(url) { return !!url && safeFavorites.indexOf(url) >= 0 }
    function toggleFavorite(url) {
        if (!url) return
        const next = safeFavorites.slice()
        const i = next.indexOf(url)
        if (i >= 0) next.splice(i, 1)
        else if (next.length < 50) next.push(url)
        favoritesEdited(next)
    }
    function moveFavorite(url, delta) {
        const next = safeFavorites.slice()
        const i = next.indexOf(url)
        const j = i + delta
        if (i < 0 || j < 0 || j >= next.length) return
        next.splice(j, 0, next.splice(i, 1)[0])
        favoritesEdited(next)
    }

    // ---- keyboard: Up/Down through every entry, across sections ----
    property var delegates: []
    function focusRow(i) {
        const items = delegates.filter(d => d && d.visible).sort((a, b) => a.order - b.order)
        if (!items.length) return
        items[Math.max(0, Math.min(items.length - 1, i))].forceActiveFocus(Qt.TabFocusReason)
    }
    function step(from, delta) {
        const items = delegates.filter(d => d && d.visible).sort((a, b) => a.order - b.order)
        const i = items.indexOf(from)
        if (i + delta >= 0 && i + delta < items.length) items[i + delta].forceActiveFocus(Qt.TabFocusReason)
    }
    function focusCategory() {
        const c = categoryDelegates.find(d => d && d.categoryId === category)
        if (c) c.forceActiveFocus(Qt.TabFocusReason)
    }
    function focusEntries() {
        if (rows.length) focusRow(0); else focusCategory()
    }
    property var categoryDelegates: []
    onActiveFocusChanged: if (activeFocus && !delegates.some(d => d && d.activeFocus) && !categoryDelegates.some(d => d && d.activeFocus))
                              Qt.callLater(focusEntries)
    Keys.onEscapePressed: closeRequested()
    Accessible.role: Accessible.List
    Accessible.name: i18nc("@label accessible", "Places")

    RowLayout {
        anchors.fill: parent
        spacing: 0
        ColumnLayout { // categories
            id: categoryColumn
            Layout.preferredWidth: Kirigami.Units.gridUnit * 9
            Layout.maximumWidth: Kirigami.Units.gridUnit * 9
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: 0
            Accessible.role: Accessible.PageTabList
            Repeater {
                model: panel.categories
                PC3.ItemDelegate {
                    id: cat
                    required property var modelData
                    required property int index
                    readonly property string categoryId: modelData.id
                    objectName: "category-" + modelData.id
                    Layout.fillWidth: true
                    text: modelData.name
                    icon.name: modelData.icon
                    font: panel.metrics.launcherFont
                    checkable: true
                    checked: panel.category === modelData.id
                    highlighted: activeFocus || checked
                    hoverEnabled: true
                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.name
                    Component.onCompleted: panel.categoryDelegates = panel.categoryDelegates.concat([cat])
                    Component.onDestruction: panel.categoryDelegates = panel.categoryDelegates.filter(d => d !== cat)
                    HighlightOverlay { control: cat; colour: panel.highlightOverride; flat: panel.flatControls; parent: cat }
                    onClicked: { panel.choose(categoryId); checked = Qt.binding(() => panel.category === cat.categoryId) }
                    function pick(delta) {
                        const next = panel.categories[index + delta]
                        if (!next) return
                        panel.choose(next.id)
                        Qt.callLater(panel.focusCategory)
                    }
                    Keys.onUpPressed: pick(-1)
                    Keys.onDownPressed: pick(1)
                    Keys.onRightPressed: Qt.callLater(panel.focusEntries)
                    Keys.onReturnPressed: Qt.callLater(panel.focusEntries)
                    Keys.onEnterPressed: Qt.callLater(panel.focusEntries)
                }
            }
            Item { Layout.fillHeight: true }
        }
        Kirigami.Separator { Layout.fillHeight: true }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            PC3.Label {
                objectName: "emptyNote"
                anchors.centerIn: parent
                width: parent.width - 2 * Kirigami.Units.largeSpacing
                visible: panel.rows.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                opacity: 0.7
                text: panel.category === "history" ? i18nc("@info", "No recent files yet")
                    : panel.category === "frequent" ? i18nc("@info", "Nothing used often yet")
                    : i18nc("@info", "Nothing here")
            }
    PC3.ScrollView {
        anchors.fill: parent
        PC3.ScrollBar.horizontal.policy: PC3.ScrollBar.AlwaysOff
        Flickable {
            id: flick
            contentHeight: column.implicitHeight
            clip: true
            ColumnLayout {
                id: column
                width: flick.width
                spacing: 0
                Repeater {
                    model: panel.order
                    ColumnLayout {
                        id: sectionBlock
                        required property string modelData
                        required property int index
                        readonly property var entries: panel.entriesFor(modelData)
                        objectName: "section-" + modelData
                        visible: entries.length > 0 && panel.categorySections.indexOf(modelData) >= 0
                        Layout.fillWidth: true
                        spacing: 0
                        Kirigami.Heading {
                            objectName: "heading-" + sectionBlock.modelData
                            // a heading only where a category shows several sections (Computer)
                            visible: panel.categorySections.filter(s => panel.entriesFor(s).length > 0).length > 1
                            level: 5
                            text: panel.titles[sectionBlock.modelData]
                            font.family: panel.metrics.launcherFont.family
                            opacity: 0.75
                            Layout.topMargin: sectionBlock.y > 0 ? Kirigami.Units.largeSpacing : Kirigami.Units.smallSpacing
                            Layout.leftMargin: Kirigami.Units.largeSpacing
                            Layout.bottomMargin: Kirigami.Units.smallSpacing
                            Accessible.role: Accessible.Heading
                        }
                        Repeater {
                            model: sectionBlock.entries
                            PC3.ItemDelegate {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property var entry: modelData
                                readonly property int order: sectionBlock.index * 1000 + index
                                objectName: "place-" + sectionBlock.modelData + "-" + index
                                Layout.fillWidth: true
                                text: entry.name
                                font: panel.metrics.launcherFont
                                hoverEnabled: true
                                highlighted: activeFocus
                                opacity: entry.exists === false ? 0.5 : 1
                                readonly property string subtitle: {
                                    if (entry.group !== "recent" && entry.group !== "frequent" && entry.group !== "favorites") return ""
                                    const u = String(entry.url || "")
                                    if (u.indexOf("file://") !== 0) return ""
                                    const path = decodeURIComponent(u.slice(7)).replace(/\/+$/, "")
                                    if (path === "") return ""        // the root itself
                                    return path.slice(0, Math.max(1, path.lastIndexOf("/")))
                                }
                                Accessible.name: entry.name
                                Accessible.description: subtitle
                                Component.onCompleted: panel.delegates = panel.delegates.concat([row])
                                Component.onDestruction: panel.delegates = panel.delegates.filter(d => d !== row)
                                HighlightOverlay { control: row; colour: panel.highlightOverride; flat: panel.flatControls; parent: row }
                                onClicked: panel.openRequested(entry)
                                Keys.onReturnPressed: panel.openRequested(entry)
                                Keys.onEnterPressed: panel.openRequested(entry)
                                Keys.onUpPressed: panel.step(row, -1)
                                Keys.onLeftPressed: panel.focusCategory()
                                Keys.onDownPressed: panel.step(row, 1)
                                Keys.onMenuPressed: menu.openFor(entry, row, 0, height)
                                TapHandler {
                                    acceptedButtons: Qt.RightButton
                                    onTapped: (point) => menu.openFor(row.entry, row, point.position.x, point.position.y)
                                }
                                contentItem: RowLayout {
                                    spacing: Kirigami.Units.largeSpacing
                                    Kirigami.Icon {
                                        Layout.preferredWidth: panel.metrics.appIconSize
                                        Layout.preferredHeight: panel.metrics.appIconSize
                                        source: row.entry.iconName || "folder"
                                        animated: false
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            text: row.entry.name
                                            font: panel.metrics.launcherFont
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            visible: text !== ""
                                            text: row.subtitle
                                            font: panel.metrics.smallFont
                                            opacity: 0.7
                                            elide: Text.ElideMiddle
                                            textFormat: Text.PlainText
                                        }
                                    }
                                    Kirigami.Icon { // drives: safely remove
                                        visible: row.entry.canEject === true
                                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                        source: "media-eject"
                                        TapHandler { onTapped: panel.ejectRequested(row.entry) }
                                        PC3.ToolTip.text: i18nc("@info:tooltip", "Safely remove")
                                        PC3.ToolTip.visible: ejectHover.hovered
                                        HoverHandler { id: ejectHover }
                                    }
                                }
                            }
                        }
                    }
                }
                Item { Layout.preferredHeight: Kirigami.Units.largeSpacing }
            }
        }
    }

        }
    }

    readonly property alias contextMenu: menu
    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: menu
        property var entry: ({})
        property Item returnFocus: null
        function openFor(e, item, x, y) { entry = e; returnFocus = item; popup(item, x, y) }
        onClosed: if (returnFocus) returnFocus.forceActiveFocus()
        readonly property bool hasUrl: !!(entry && entry.url)
        readonly property bool isFile: hasUrl && String(entry.url).indexOf("file://") === 0
        readonly property alias favoriteItem: favItem
        readonly property alias folderItem: folderMenuItem
        readonly property alias ejectItem: ejectMenuItem
        readonly property alias pinItem: pinMenuItem
        PC3.MenuItem {
            text: i18nc("@action:inmenu", "Open")
            icon.name: "document-open"
            onTriggered: panel.openRequested(menu.entry)
        }
        PC3.MenuItem {
            id: folderMenuItem
            readonly property bool available: menu.isFile && (menu.entry.group === "recent" || menu.entry.group === "frequent" || menu.entry.group === "favorites")
            visible: available
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Open containing folder")
            icon.name: "document-open-folder"
            onTriggered: {
                const u = String(menu.entry.url)
                panel.openRequested({ url: u.slice(0, u.lastIndexOf("/")) || "file:///", group: "folder", name: "" })
            }
        }
        PC3.MenuSeparator {}
        PC3.MenuItem {
            id: favItem
            readonly property bool available: menu.hasUrl
            visible: available
            height: visible ? implicitHeight : 0
            text: panel.isFavorite(menu.entry.url) ? i18nc("@action:inmenu", "Remove from favorites") : i18nc("@action:inmenu", "Add to favorites")
            icon.name: panel.isFavorite(menu.entry.url) ? "starred-symbolic" : "non-starred-symbolic"
            onTriggered: panel.toggleFavorite(menu.entry.url)
        }
        PC3.MenuItem {
            readonly property bool available: menu.entry.group === "favorites" && panel.favorites.indexOf(menu.entry.url) > 0
            visible: available
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Move up")
            icon.name: "go-up"
            onTriggered: panel.moveFavorite(menu.entry.url, -1)
        }
        PC3.MenuItem {
            readonly property bool available: menu.entry.group === "favorites" && panel.favorites.indexOf(menu.entry.url) >= 0
                                              && panel.favorites.indexOf(menu.entry.url) < panel.favorites.length - 1
            visible: available
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Move down")
            icon.name: "go-down"
            onTriggered: panel.moveFavorite(menu.entry.url, 1)
        }
        PC3.MenuItem {
            id: pinMenuItem
            readonly property bool available: menu.hasUrl
            visible: available
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Pin to Start")
            icon.name: "pin"
            onTriggered: panel.pinRequested(menu.entry)
        }
        PC3.MenuItem {
            id: ejectMenuItem
            readonly property bool available: menu.entry.canEject === true
            visible: available
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Safely remove")
            icon.name: "media-eject"
            onTriggered: panel.ejectRequested(menu.entry)
        }
    }
}
