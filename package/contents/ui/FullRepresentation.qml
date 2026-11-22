// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras
import Tessera.Native

FocusScope {
    id: full

    required property var plasmoidItem
    // shown in the full-screen window (FullScreenWindow) instead of Plasma's popup
    property bool fullScreen: false
    readonly property bool cellSnap: Plasmoid.configuration.snapUnit === "cell"
    // "Theme highlight" button style: the shared theme frames controls report to (HighlightOverlay)
    readonly property var sharedHighlights: look.sharedHighlight ? sharedFrames : null
    SharedHighlights { id: sharedFrames }
    readonly property alias searching: search.active
    // "App list starts hidden" mode: tiles only until the menu button is used.
    readonly property bool listHiddenMode: Plasmoid.configuration.appListHidden
    ViewState {
        id: view
        listHiddenMode: full.listHiddenMode
        listShares: Plasmoid.configuration.appListShare
        placesShares: Plasmoid.configuration.placesShare
        searching: search.active
    }
    // With Tessera's own background and a column that opens beside the tiles, the window keeps
    // its full width and the column slides open inside it (Plasma can't animate a popup's size).
    property bool slideReady: false
    SlideState {
        id: slide
        active: look.active && ((full.listHiddenMode && Plasmoid.configuration.appListShare) || Plasmoid.configuration.placesShare)
        animate: full.slideReady && full.plasmoidItem.expanded
        wanted: view.columnTakesRoom ? (view.column || "list") : ""
    }
    readonly property int columnRoom: launcherMetrics.listWidth + launcherMetrics.splitterWidth
    // how far the content is moved left while the column is (partly) shut
    readonly property real slideShift: slide.contentShift(columnRoom, view.tilesHidden)
    readonly property real slideUndrawn: slide.undrawn(columnRoom)
    // the sizer's inputs (also used below without reading the sizer back, which would loop)
    readonly property real sizerChrome: launcherMetrics.chrome - launcherMetrics.railWidth + rail.sideInset + 2 * look.inset
    readonly property real sizerUnit: full.cellSnap ? launcherMetrics.cell : launcherMetrics.groupWidth
    readonly property real sizerGap: full.cellSnap ? launcherMetrics.cellGap : launcherMetrics.groupGap
    // the most tile units that fit within popupWidthLimit (at most `most`, at least `least`)
    function unitsFitting(most, least) {
        const limit = popupWidthLimit
        if (!(limit > 0) || !(sizerUnit > 0)) return most
        const n = Math.floor((limit - sizerChrome + sizerGap) / (sizerUnit + sizerGap))
        return Math.max(least, Math.min(most, n))
    }
    // the widest the content may be: Plasma caps a popup at 95% of the screen
    // (the window's padding around this item: measured, not bound, since the width here
    // depends on the limit)
    property real popupPadding: 8
    function measurePadding() {
        const win = full.Window.window
        if (win && full.width > 0 && win.width > full.width) popupPadding = win.width - full.width
    }
    readonly property real popupWidthLimit: full.Screen.width > 0 ? Math.floor(full.Screen.width * 0.95) - popupPadding : 0
    // Very wide menus: Plasma caps a popup at 95% of the screen, so there is no room left to keep
    // for the column. It then opens over the tiles' right-hand side instead of widening the menu.
    // (saved: the popup width Plasma saves is the window's, which only means the same tiles
    // again with the same choice)
    property bool slideOverlay: Plasmoid.configuration.wideMenu
    onSlideOverlayChanged: if (Plasmoid.configuration.wideMenu !== slideOverlay) Plasmoid.configuration.wideMenu = slideOverlay
    function updateSlideOverlay() {
        const win = full.Window.window
        // only judged while shown (before that the frame and sizes aren't known yet)
        if (!win || !win.visible || !full.plasmoidItem.expanded || !(full.popupWidthLimit > 0)) return
        if (!slide.active || !full.listHiddenMode) { slideOverlay = false; return }
        const maxWidth = full.popupWidthLimit
        const overlay = slide.overlayAfter(slideOverlay, (n) => sizer.widthFor(n), sizer.units, columnRoom, maxWidth)
        // not out of it in the middle of a drag: the menu would have to grow under the pointer,
        // which the compositor (resizing it) undoes. Judged again when the drag ends.
        if (!overlay && slideOverlay && userResizing) return
        // into overlay: the room becomes the tiles' (the menu doesn't shrink); out of it the
        // menu widens by the room and keeps its tile columns as usual
        if (overlay && !slideOverlay) sizer.keepWidthOnNextChrome()
        slideOverlay = overlay
    }
    Connections {
        target: sizer
        function onUnitsChanged() { full.updateSlideOverlay() }
    }
    onWidthChanged: {
        if (userResizing) resizeEnd.restart()
        Qt.callLater(updateSlideOverlay)
    }
    // dragging an edge (ResizeEdges): until the width has been still for a while (the
    // compositor does the drag, so the release itself isn't seen here)
    property bool userResizing: false
    Timer {
        id: resizeEnd
        interval: 1200
        onTriggered: { full.userResizing = false; full.updateSlideOverlay() }
    }
    Connections {
        target: full.plasmoidItem
        function onExpandedChanged() { full.measurePadding(); Qt.callLater(full.updateSlideOverlay) }
    }
    // the part of the window on the right that isn't drawn yet (0 when open or not sliding)
    readonly property real hiddenExtra: slideOverlay ? 0 : slideUndrawn
    property alias allAppsShown: view.allAppsShown
    property alias appListCollapsed: view.appListCollapsed
    property alias placesShown: view.placesShown      // side bar → Places
    readonly property bool listColumnVisible: view.listVisible
    // While an app is dragged out of the list or search, show the tiles next to it.
    readonly property bool menuDrag: full.plasmoidItem.menuDragActive

    // ---- launcher look (Settings → Appearance) ----
    QtObject {
        id: look
        readonly property var cfg: Plasmoid.configuration
        readonly property bool custom: cfg.launcherBackground === "custom"
        readonly property string style: ["solid", "glass", "matte", "satin", "clear"].indexOf(cfg.launcherStyle) >= 0 ? cfg.launcherStyle : "solid"
        readonly property color color: /^#[0-9a-fA-F]{6}$/.test(cfg.launcherColor) ? cfg.launcherColor : full.Kirigami.Theme.backgroundColor
        readonly property real level: Math.max(20, Math.min(100, cfg.launcherOpacity)) / 100
        readonly property int radius: Math.max(0, Math.min(40, cfg.launcherRadius))
        readonly property bool shadow: cfg.launcherShadow
        readonly property int shadowSize: Kirigami.Units.gridUnit
        function colourOrNull(v) { return /^#[0-9a-fA-F]{6}$/.test(v) ? v : null }
        readonly property color highlight: /^#[0-9a-fA-F]{6}$/.test(cfg.highlightColor) ? cfg.highlightColor : full.Kirigami.Theme.highlightColor
        // the override itself (null = theme): Plasma's own controls can't be recoloured, so
        // Tessera's rows, buttons and tiles draw it themselves
        readonly property var highlightOverride: colourOrNull(cfg.highlightColor)
        // Settings → Appearance → Buttons and rows: Tessera draws hover/selection (no theme frames);
        // Theme highlight: no frame per control either, a few shared theme frames move instead
        readonly property bool flatControls: cfg.controlStyle === "tessera" || cfg.controlStyle === "shared"
        readonly property bool sharedHighlight: cfg.controlStyle === "shared"
        // drawn by Tessera (custom and the popup allows it): inset by the shadow margin
        readonly property bool active: frame.active
        readonly property int inset: active && shadow ? shadowSize : 0
        readonly property int corner: active ? radius : 0
    }
    // Tessera's own background: resize from the visible edges (Plasma's handles are on the
    // window border, outside what is drawn)
    ResizeEdges {
        visible: look.active && full.plasmoidItem.expanded && !full.fullScreen
        onResizeStarted: { full.userResizing = true; resizeEnd.restart() }
        z: 1000
        x: look.inset
        y: look.inset
        width: full.width - 2 * look.inset - full.hiddenExtra
        height: full.height - 2 * look.inset
        active: {
            const w = full.Window.window
            const s = full.Screen
            const startSide = !w || !s ? true
                : (Plasmoid.location === PlasmaCore.Types.LeftEdge || Plasmoid.location === PlasmaCore.Types.RightEdge)
                    ? w.y + w.height / 2 < s.virtualY + s.height / 2
                    : w.x + w.width / 2 < s.virtualX + s.width / 2
            return edgesFor(Plasmoid.location, startSide)
        }
    }
    PopupFrame {
        id: frame
        item: full.fullScreen ? null : full
        custom: look.custom
        blur: Plasmoid.configuration.launcherBlur
        radius: look.radius
        floating: Plasmoid.configuration.launcherFloat
        // the custom background's shadow margin already looks like a gap
        gap: Math.max(0, Plasmoid.configuration.launcherFloatGap - look.inset)
        shape: Qt.rect(look.inset, look.inset, full.width - 2 * look.inset - full.hiddenExtra, full.height - 2 * look.inset)
    }
    LauncherBackground {
        id: launcherBg
        visible: look.active
        anchors.fill: parent
        anchors.rightMargin: full.hiddenExtra
        z: -1
        style: look.style
        color: look.color
        opacityLevel: look.level
        radius: look.radius
        image: Plasmoid.configuration.launcherImage
        shadow: look.shadow
        shadowSize: look.shadowSize
    }

    Metrics {
        id: launcherMetrics
        railIconSetting: Plasmoid.configuration.railIconSize
        appIconSetting: Plasmoid.configuration.appIconSize
        searchIconSetting: Plasmoid.configuration.searchIconSize
        railWidthSetting: Plasmoid.configuration.railWidth
        railGapSetting: Plasmoid.configuration.railGap
        fontSizeSetting: Plasmoid.configuration.launcherFontSize
        fontFamilySetting: Plasmoid.configuration.launcherFontFamily
        accentColor: full.Kirigami.Theme.highlightColor     // tiles' default colour, not the highlight override
        outerRadius: look.corner
        highlightOverride: look.highlightOverride
        themeFocus: Plasmoid.configuration.tileFocusStyle === "theme"
        // the menu widens while a column sits beside the tiles (sliding: always as wide)
        listHidden: slide.active ? full.slideOverlay : !view.columnTakesRoom
        appDescriptions: Plasmoid.configuration.appDescriptions
        appSections: Plasmoid.configuration.appSections
        appCategories: Plasmoid.configuration.appListView === "categories"
        listWidthSetting: Plasmoid.configuration.appListWidth
        tileScale: Plasmoid.configuration.tileScale / 100
        liveFlip: Plasmoid.configuration.liveFlip
        dragGhost: Plasmoid.configuration.dragGhost
        liveRunning: full.plasmoidItem.expanded     // live tiles change only while the menu is open
        dpr: full.Window.window ? full.Window.window.devicePixelRatio : Screen.devicePixelRatio
        tileOpacity: Math.max(20, Math.min(100, Plasmoid.configuration.tileOpacity)) / 100
        tileStyle: Plasmoid.configuration.tileStyle
        defaultTileColor: Plasmoid.configuration.tileColor
        glassClarity: Math.max(0, Math.min(100, Plasmoid.configuration.glassClarity)) / 100
        tileRadius: ({ small: Kirigami.Units.smallSpacing, medium: Kirigami.Units.largeSpacing * 1.5,
                       large: Kirigami.Units.gridUnit }[Plasmoid.configuration.tileCorners]) || 0
        labelOverlay: Plasmoid.configuration.tileLabelOverlay
        labelBand: Plasmoid.configuration.tileLabelBand
        showFolderCount: Plasmoid.configuration.folderShowCount
        showBadges: Plasmoid.configuration.showBadges
        recentFilesCount: Plasmoid.configuration.showRecentFiles ? Plasmoid.configuration.recentFilesCount : 0
    }

    TileModel {
        id: layoutModel
        layoutId: Plasmoid.configuration.layoutId
        manualPlacement: Plasmoid.configuration.tilePlacement === "manual"
        // single-cell mode: tiles pack to single cells (no 2x2 blocks, no gaps)
        cellAligned: full.cellSnap
    }

    PopupSizer {
        id: sizer
        item: full
        enabled: !full.fullScreen
        chrome: full.sizerChrome
        unit: full.sizerUnit
        gap: full.sizerGap
        scale: launcherMetrics.effectiveScale
        minUnits: full.cellSnap ? launcherMetrics.groupCells : 1
        // As many as fit in 95% of the screen (Plasma's cap for a popup: a popup sized past it
        // by snapping up wasn't shown at all the next time it opened)
        // (not reading minUnits back: every sizer property shares one change signal, a loop)
        maxUnits: full.unitsFitting(full.cellSnap ? launcherMetrics.groupCells * 12 : 12, full.cellSnap ? launcherMetrics.groupCells : 1)
        // (groups fit their tiles, so a resize no longer stretches the right-most groups)
        property int lastUnits: -1
        property real lastScale: -1          // recorded, not bound (a binding would always equal scale)
        Component.onCompleted: lastScale = scale
        onSnapped: (from, to) => {
            lastUnits = units
            lastScale = scale
        }
        onRescaled: { lastUnits = units; lastScale = scale; tileFreeze.resizeRequested() }
    }

    Layout.minimumWidth: sizer.minimumWidth
    Layout.maximumWidth: sizer.maximumWidth
    Layout.preferredWidth: sizer.widthFor(full.cellSnap ? launcherMetrics.groupCells * 2 : 2)
    Layout.minimumHeight: Kirigami.Units.gridUnit * 20 + 2 * look.inset
    Layout.preferredHeight: Kirigami.Units.gridUnit * 32 + 2 * look.inset

    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    function close() { full.plasmoidItem.expanded = false }
    function launchApp(storageId) {
        if (Launcher.launchApp(storageId)) {
            close()
        }
    }
    function reset() {
        full.slideReady = false
        view.reset()
        slide.snap()
        Qt.callLater(() => full.slideReady = true)
        rail.editMode = false
        search.clear()
        appList.reset()
        ;(full.listHiddenMode ? tiles : appList).forceActiveFocus()
    }

    Connections {
        target: full.plasmoidItem
        function onExpandedChanged() {
            if (full.plasmoidItem.expanded) {
                full.reset()
                layoutModel.markActive()   // pins from Dolphin/desktop/tessera-ctl come here
                sizer.lastUnits = sizer.units
            } else {
                rail.expanded = false
                tiles.closeAllFolders()
            }
        }
    }

    // Type-to-search: printable keys that nobody else consumed go to search.
    Keys.priority: Keys.AfterItem
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Escape) {
            if (search.active) { search.clear(); (full.listColumnVisible ? appList : tiles).forceActiveFocus() }
            else if (appList.alphabetShown) { appList.alphabetShown = false; appList.forceActiveFocus() }
            else if (tiles.anyFolderOpen) { tiles.closeFolder() }
            else if (full.listHiddenMode && full.allAppsShown) { full.allAppsShown = false; tiles.forceActiveFocus() }
            else { full.close() }
            event.accepted = true
            return
        }
        // Ctrl+Z / redo from anywhere else in the menu (the bar, the list): the layout's
        if (tiles.handleUndoKey(event)) return
        const mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)
        if (!mods && event.text.length > 0 && event.text.charCodeAt(0) >= 0x20 && event.text !== "\u007f") {
            full.placesShown = false
            search.begin(event.text)
            event.accepted = true
        }
    }

    BackgroundContextMenu {
        id: bgMenu
        tileModel: layoutModel
        locked: Plasmoid.configuration.layoutLocked
        onLockToggled: (lock) => { Plasmoid.configuration.layoutLocked = lock }
        onDone: full.close()
        // read when the menu opens (the list lives in files)
        savedLayouts: { SavedLayouts.revision; return visible ? SavedLayouts.list() : [] }
        onLoadLayout: (id) => {
            const name = (SavedLayouts.read(id).name || "")
            if (layoutActions.loadSaved(id))
                tiles.showNotice(i18nc("@info %1 a saved layout's name", "Loaded “%1”. Ctrl+Z undoes it.", name), "view-grid-symbolic")
            else
                tiles.showNotice(layoutActions.lastError, "dialog-error")
        }
        onSaveLayoutRequested: saveLayoutPrompt.openPrompt()
        onManageLayoutsRequested: { full.close(); Plasmoid.internalAction("configure").trigger() }
        onImportKickoffRequested: {
            const r = kickoffImport.run()
            tiles.showNotice(r.text, r.ok ? "document-import" : "dialog-information")
        }
    }
    // Saved layouts: save / load (Settings → Layouts manages them)
    BackupActions {
        id: layoutActions
        config: Plasmoid.configuration
        tileModel: layoutModel
        file: BackupFile
        saved: SavedLayouts
    }
    KickoffImport {
        id: kickoffImport
        reader: KickoffFavoritesReader
        tileModel: layoutModel
    }
    SaveLayoutPrompt {
        id: saveLayoutPrompt
        parent: full
        existsCheck: (n) => SavedLayouts.exists(n)
        onSaveRequested: (name, withSettings) => {
            if (layoutActions.saveNamed(name, withSettings))
                tiles.showNotice(i18nc("@info %1 a layout name", "Saved as “%1”.", name), "document-save")
            else
                tiles.showNotice(layoutActions.lastError, "dialog-error")
        }
    }

    // Everything inside the popup. With Tessera's own background it sits inside the shadow
    // margin, and text/highlight colours follow the chosen background.
    QQC2.Control {
        id: body
        padding: 0
        background: null
        font: launcherMetrics.launcherFont
        anchors.fill: parent
        anchors.margins: look.inset
        anchors.rightMargin: look.inset + full.hiddenExtra
        clip: slide.active && full.hiddenExtra > 0
        readonly property color themeText: full.Kirigami.Theme.textColor
        function lum(c) {
            const f = (v) => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
        }
        function contrast(a, b) { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }
        // keep the theme's text colour unless it would be hard to read on the chosen background
        readonly property bool recolourText: look.active && contrast(themeText, launcherBg.surfaceColor) < 4.5
        // custom colours only take effect on a scope that stops inheriting the theme
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: full.Kirigami.Theme.colorSet
        Kirigami.Theme.textColor: recolourText ? (lum(launcherBg.surfaceColor) > 0.4 ? "#1b1e20" : "#fcfcfc") : themeText
        Kirigami.Theme.highlightColor: look.highlight
        // a light custom background on a dark theme: let icons and controls follow
        Kirigami.Theme.backgroundColor: look.active ? launcherBg.surfaceColor : full.Kirigami.Theme.backgroundColor

        LauncherBars {
            id: rail
            metrics: launcherMetrics
            barMode: Plasmoid.configuration.barMode
            placement: Plasmoid.configuration.barPlacement
            layoutJson: Plasmoid.configuration.barLayout
            onLayoutEdited: json => Plasmoid.configuration.barLayout = json
            onBackgroundContextMenu: (item, x, y) => bgMenu.popup(item, x, y)
            z: 10
            anchors.fill: parent
            outerRadius: look.corner
            ownColor: look.colourOrNull(Plasmoid.configuration.railColor)
            ownOpacity: Plasmoid.configuration.railOpacity / 100
            highlightOverride: look.highlightOverride
            flatControls: look.flatControls
            menuTogglesAppList: full.listHiddenMode
            appListShown: view.appListShown
            placesOpen: full.placesShown
            onPlacesRequested: {
                view.togglePlaces()
                if (full.placesShown) { search.clear(); placesPanel.forceActiveFocus() }
                else (full.listColumnVisible ? appList : tiles).forceActiveFocus()
            }
            fullScreen: full.fullScreen
            onFullScreenToggleRequested: full.plasmoidItem.switchMode()
            onRequestClose: full.close()
            onToggleAppList: {
                view.toggleAppList()
                if (full.listColumnVisible) { appList.reset(); appList.forceActiveFocus() } else { tiles.forceActiveFocus() }
            }
            KeyNavigation.right: full.listColumnVisible ? appList : tiles
            KeyNavigation.tab: full.listColumnVisible ? appList : tiles
            // Tab order wraps: rail → list → tiles → rail (skipping whatever is hidden)
            KeyNavigation.backtab: tiles.visible ? tiles : appList
        }

        Rectangle { // the app list column's own background (Settings → Appearance)
            objectName: "listBackground"
            readonly property var own: look.colourOrNull(Plasmoid.configuration.listColor)
            visible: own !== null && (listColumn.shown || placesSlot.visible)
            readonly property Item column: placesSlot.visible ? placesSlot : listColumn
            x: rail.sideInset + column.x
            y: column.y
            width: column.width
            height: column.height
            color: own || "transparent"
            opacity: Plasmoid.configuration.listOpacity / 100
        }
        // the menu widens/narrows for a column beside the tiles: the tiles keep their width
        // until the window has followed (no squeeze or stretch in between)
        TileFreeze {
            id: tileFreeze
            enabled: full.plasmoidItem.expanded && tiles.visible && !slide.active
            wantedColumn: view.columnTakesRoom ? "room" : ""
            currentWidth: tiles.width
        }
        Connections {
            target: full
            function onWidthChanged() { tileFreeze.windowResized() }
        }
        component ColumnFade: Behavior {
            enabled: tileFreeze.frozen       // only while it opens beside the tiles
            NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
        }
        // Sliding: everything is laid out at the full width and moved left by the part not drawn
        // yet, so the column comes out from under the side bar and nothing changes size.
        Item {
            id: contentClip
            anchors.fill: parent
            anchors.leftMargin: rail.sideInset
            anchors.bottomMargin: rail.bottomInset
            clip: slide.active
        }
        RowLayout {
            id: contentRow
            parent: contentClip
            x: -full.slideShift
            // (very wide menu: the column's room is past the right edge while it's open)
            // The width comes from hiddenExtra, the same value contentClip's width follows, so the
            // two change together and the tiles never see another width mid-slide (using slideShift
            // here relaid out the tile area on every frame: ~450 ms frames). While the list or
            // Places covers the tiles nothing is moved (slideShift 0), so the row is just the clip.
            width: contentClip.width + (full.slideOverlay ? full.columnRoom : view.tilesHidden ? 0 : full.hiddenExtra)
            height: contentClip.height
            spacing: 0
            visible: !view.placesCovers || full.menuDrag

            ColumnLayout {
                id: listColumn
                // Beside the tiles (always shown, or "share the tile space"), or over the
                // whole tile area (starts hidden; also search results while it's closed).
                readonly property bool takesWholeArea: view.listCovers && !full.menuDrag
                // (sliding shut: still drawn until it has gone)
                readonly property bool shown: (full.listColumnVisible && !placesSlot.visible)
                                              || (slide.closing && slide.shownColumn === "list")
                // sharing the tile space: kept laid out (zero width) while closed, so opening it
                // doesn't build the list first (that took about half a second). Also while the
                // menu is closed: switching it with the menu redid that work on every open.
                readonly property bool warm: view.listShares && full.listHiddenMode
                visible: shown || warm
                enabled: shown && !slide.closing
                opacity: shown ? 1 : 0
                // while the window grows it may get less than its width for a moment: clipped
                clip: tileFreeze.frozen
                Layout.minimumWidth: 0
                ColumnFade on opacity {}
                Layout.preferredWidth: !shown ? 0 : takesWholeArea ? -1 : launcherMetrics.listWidth
                Layout.maximumWidth: !shown ? 0 : takesWholeArea ? Number.POSITIVE_INFINITY : launcherMetrics.listWidth
                Layout.fillWidth: takesWholeArea
                Layout.fillHeight: true
                spacing: 0

                SearchField {
                    id: search
                    cornerRadius: Plasmoid.configuration.searchRadius
                    fillColor: look.colourOrNull(Plasmoid.configuration.searchColor)
                    highlightOverride: look.highlightOverride
                    // In hidden mode the field only appears once typing starts.
                    visible: !full.listHiddenMode || active || activeFocus
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    onAccepted: searchView.runCurrent()
                    onUndoOutside: layoutModel.undo()
                    onRedoOutside: layoutModel.redo()
                    topResult: searchView.topResult
                    onMoveDown: searchView.focusResults()
                    KeyNavigation.backtab: rail
                }

                AppList {
                    id: appList
                    metrics: launcherMetrics
                    visible: !search.active
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    showRecentlyAdded: Plasmoid.configuration.showRecentlyAdded
                    showMostUsed: Plasmoid.configuration.showMostUsed
                    mostUsedCount: Plasmoid.configuration.mostUsedCount
                    onLaunch: (storageId) => full.launchApp(storageId)
                    onRequestClose: full.close()
                    tileModel: layoutModel
                    highlightOverride: look.highlightOverride
                    flatControls: look.flatControls
                    KeyNavigation.left: rail
                    KeyNavigation.backtab: rail
                    KeyNavigation.tab: tiles.visible ? tiles : rail
                    KeyNavigation.right: tiles.visible ? tiles : null
                }
                Item { // keeps the search field at the top while results are shown
                    visible: search.active
                    Layout.fillHeight: true
                }
            }

            // Places beside the tiles (Settings: share the tile space): the panel sits over this
            Item {
                id: placesSlot
                visible: (view.column === "places" || (slide.closing && slide.shownColumn === "places")) && !full.menuDrag
                Layout.minimumWidth: 0
                Layout.preferredWidth: launcherMetrics.listWidth
                Layout.maximumWidth: launcherMetrics.listWidth
                Layout.fillHeight: true
            }

            // sliding with nothing open: the column's room stays (hidden to the left), so the tiles
            // keep their place and width
            Item {
                visible: slide.active && !listColumn.shown && !placesSlot.visible && !view.tilesHidden
                Layout.preferredWidth: full.columnRoom
                Layout.fillHeight: true
            }

            // the bar between the list (or Places) column and the tiles: drag to resize it
            ListSplitter {
                id: listSplitter
                objectName: "listSplitter"
                metrics: launcherMetrics
                visible: ((listColumn.shown && !listColumn.takesWholeArea) || placesSlot.visible) && tiles.visible
                Layout.fillHeight: true
                Layout.preferredWidth: width
                onCommitted: (w) => Plasmoid.configuration.appListWidth = w
            }

            // the column has gone but the window hasn't narrowed yet: the tiles stay where they are
            Item {
                visible: tileFreeze.frozen && !listColumn.shown && !placesSlot.visible
                Layout.fillWidth: true
            }

            TileArea {
                id: tiles
                visible: full.menuDrag || (!search.active && !view.tilesHidden)
                readonly property real fixedWidth: tileFreeze.frozen ? tileFreeze.frozenWidth : -1
                Layout.fillWidth: fixedWidth < 0
                Layout.preferredWidth: fixedWidth
                Layout.minimumWidth: Math.max(0, fixedWidth)
                Layout.maximumWidth: fixedWidth < 0 ? Number.POSITIVE_INFINITY : fixedWidth
                Layout.fillHeight: true
                metrics: launcherMetrics
                tileModel: layoutModel
                locked: Plasmoid.configuration.layoutLocked
                folderPopup: Plasmoid.configuration.folderOpenMode === "popup"
                nestedFolders: Plasmoid.configuration.nestedFolders
                onRequestClose: full.close()
                onBackgroundContextMenu: (item, x, y) => bgMenu.popup(item, x, y)
                KeyNavigation.left: full.listColumnVisible ? appList : rail
                KeyNavigation.backtab: full.listColumnVisible ? appList : rail
                KeyNavigation.tab: rail
            }
        }

        SearchView {
            id: searchView
            metrics: launcherMetrics
            visible: search.active
            // Results take the list column (below the field) and the tile area.
            anchors { top: parent.top; bottom: parent.bottom; right: parent.right; left: parent.left }
            anchors.leftMargin: rail.sideInset
            anchors.bottomMargin: rail.bottomInset
            // during a drag, shrink to the list column so the tiles are reachable
            anchors.rightMargin: full.menuDrag ? body.width - rail.sideInset - launcherMetrics.listWidth : 0
            anchors.topMargin: search.y + search.height + Kirigami.Units.smallSpacing
            queryString: search.text
            highlightOverride: look.highlightOverride
            flatControls: look.flatControls
            tileModel: layoutModel
            onRequestClose: full.close()
            onEscapeToField: search.forceActiveFocus()
        }

        PlacesPanel {
            id: placesPanel
            readonly property bool shown: (full.placesShown || (slide.closing && slide.shownColumn === "places")) && !full.menuDrag
            // beside the tiles: kept ready (hidden, zero width) so opening it is quick
            // (also while the menu is closed: switching with it re-read the recent files each open)
            visible: shown || (view.placesShares && !full.menuDrag)
            enabled: shown && !slide.closing
            opacity: shown ? 1 : 0
            ColumnFade on opacity {}
            clip: tileFreeze.frozen || !shown
            // over the tile area, or in its column beside the tiles (sliding with the rest)
            parent: contentClip
            z: 1
            x: placesSlot.visible ? placesSlot.x + contentRow.x : 0
            y: 0
            width: !shown ? 0 : placesSlot.visible ? placesSlot.width : contentClip.width
            height: contentClip.height
            metrics: launcherMetrics
            highlightOverride: look.highlightOverride
            flatControls: look.flatControls
            favorites: Plasmoid.configuration.placesFavorites
            sections: Plasmoid.configuration.placesSections.split(",")
            onFavoritesEdited: (list) => Plasmoid.configuration.placesFavorites = list
            onOpenRequested: (entry) => { if (placesPanel.openEntry(entry)) full.close() }
            onEjectRequested: (entry) => placesPanel.ejectEntry(entry)
            onPinRequested: (entry) => layoutModel.pinUrl(entry.url, entry.name || "", entry.iconName || "")
            onCloseRequested: { full.placesShown = false; (full.listColumnVisible ? appList : tiles).forceActiveFocus() }
            KeyNavigation.left: rail
            KeyNavigation.backtab: rail
            KeyNavigation.tab: rail
        }
    }

    // the weather tile's place, for tessera-providers
    readonly property var weatherPlace: [Plasmoid.configuration.weatherName, Plasmoid.configuration.weatherLatitude,
                                         Plasmoid.configuration.weatherLongitude, Plasmoid.configuration.weatherUnits]
    onWeatherPlaceChanged: LiveTiles.setWeatherPlace(weatherPlace[0], weatherPlace[1], weatherPlace[2], weatherPlace[3])

    // the calendar tile's sources, for tessera-providers
    readonly property var calendarSettings: [Plasmoid.configuration.calendarBackend, Plasmoid.configuration.calendarSources]
    onCalendarSettingsChanged: LiveTiles.setCalendarSettings(calendarSettings[0], calendarSettings[1])

    Component.onCompleted: {
        LiveTiles.start()       // once per plasmashell: feeds folder + D-Bus
        layoutModel.markActive()
        LiveTiles.setCalendarSettings(calendarSettings[0], calendarSettings[1])
        LiveTiles.setWeatherPlace(weatherPlace[0], weatherPlace[1], weatherPlace[2], weatherPlace[3])
        AppsModel.newDays = Qt.binding(() => Plasmoid.configuration.newAppDays)
        if (!Plasmoid.configuration.layoutId) {
            Plasmoid.configuration.layoutId = layoutModel.newLayoutId()
        }
    }
}
