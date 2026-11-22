// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

// Shared sizes. One "cell" is a small (1x1) tile; groups are 6 cells wide.
QtObject {
    // Settings → Tiles → Tile size (0.7–1.5); every tile, folder and group scales with the cell
    property real tileScale: 1
    readonly property real effectiveScale: Math.max(0.7, Math.min(1.5, tileScale || 0.7))
    // Screen scale. Cell and gap sizes are whole *physical* pixels so every tile edge lands
    // on the same pixel phase at fractional scales (125%, 150%...): even gaps, square tiles.
    property real dpr: 1
    function px(v) { return Math.round(v * dpr) / dpr }
    readonly property real cell: px(Math.round(Kirigami.Units.gridUnit * 2.75) * effectiveScale)
    readonly property real cellGap: Math.max(px(2), px(Kirigami.Units.smallSpacing))
    readonly property int groupCells: 6
    readonly property int groupWidth: groupCells * cell + (groupCells - 1) * cellGap
    readonly property real groupGap: px(Kirigami.Units.gridUnit * 2)
    // Zero keeps the theme's original size. Settings are independent of tileScale.
    function bounded(value, minimum, maximum, fallback) {
        const n = Number(value)
        return Number.isFinite(n) ? Math.round(Math.max(minimum, Math.min(maximum, n))) : fallback
    }
    property int railIconSetting: 0
    property int appIconSetting: 0
    property int searchIconSetting: 0
    readonly property int railIconSize: railIconSetting === 0 ? Kirigami.Units.iconSizes.smallMedium : bounded(railIconSetting, 16, 64, 22)
    readonly property int appIconSize: appIconSetting === 0 ? Kirigami.Units.iconSizes.medium : bounded(appIconSetting, 16, 64, 32)
    readonly property int searchIconSize: searchIconSetting === 0 ? Kirigami.Units.iconSizes.medium : bounded(searchIconSetting, 16, 64, 32)
    property int railWidthSetting: 0
    property int railGapSetting: 0
    readonly property int railGap: bounded(railGapSetting, 0, 24, 0)
    property int fontSizeSetting: 0
    property string fontFamilySetting: ""
    // unset (0 / "") = exactly the theme's fonts, so the default look can't drift
    readonly property bool customFont: fontSizeSetting !== 0 || fontFamilySetting.trim() !== ""
    readonly property font launcherFont: !customFont ? Kirigami.Theme.defaultFont : Qt.font({
        family: fontFamilySetting.trim().slice(0, 128) || Kirigami.Theme.defaultFont.family,
        pointSize: fontSizeSetting === 0 ? Kirigami.Theme.defaultFont.pointSize : bounded(fontSizeSetting, 8, 32, Kirigami.Theme.defaultFont.pointSize)
    })
    readonly property font smallFont: !customFont ? Kirigami.Theme.smallFont : Qt.font({
        family: launcherFont.family,
        pointSize: fontSizeSetting === 0 ? Kirigami.Theme.smallFont.pointSize : Math.max(6, launcherFont.pointSize * 0.85)
    })
    readonly property int railWidth: Math.max(railWidthSetting === 0 ? Kirigami.Units.gridUnit * 2 + Kirigami.Units.largeSpacing : bounded(railWidthSetting, 32, 120, 44), railIconSize + 12)
    readonly property int railExpandedWidth: Kirigami.Units.gridUnit * 13
    // All apps: descriptions under the names, letter headings (start | kickoff | none), and
    // Kickoff-style categories in a column beside the list
    property bool appDescriptions: false
    property string appSections: "start"
    property bool appCategories: false
    readonly property int categoryWidth: Kirigami.Units.gridUnit * 9
    // the list's own width (Settings: dragged with the bar beside it); 0 = the standard width
    property int listWidthSetting: 0
    readonly property int minListWidth: Kirigami.Units.gridUnit * 10
    readonly property int maxListWidth: Kirigami.Units.gridUnit * 40
    readonly property int listWidth: (listWidthSetting === 0 ? Kirigami.Units.gridUnit * 15
                                      : bounded(listWidthSetting, minListWidth, maxListWidth, Kirigami.Units.gridUnit * 15))
                                     + (appCategories ? categoryWidth : 0)
    readonly property int tilePadding: Kirigami.Units.gridUnit
    property bool listHidden: false
    // Launcher look
    property var accentColor: null      // tiles' default colour (the theme's accent); null = theme
    property int outerRadius: 0         // the popup's own corner radius (custom background)
    property var highlightOverride: null // Settings → Appearance → Highlight colour (null = theme)
    property bool themeFocus: false      // Settings → Appearance → Tile keyboard focus: Theme
    // Tile appearance (Settings → Tiles)
    // tiles without a colour of their own: accent | clear | clearmatte | none | #rrggbb ("" = accent)
    property string defaultTileColor: ""
    property string tileStyle: "solid"  // solid | glass | matte | satin (tiles can override)
    property real glassClarity: 0.3     // glass: 0 = clear … 1 = frosted
    property real tileOpacity: 1        // background colour/picture only; icons and labels stay solid
    property int tileRadius: 0          // corner rounding in px
    property bool labelOverlay: false   // larger icon, name drawn over its lower part
    property bool labelBand: true       // with labelOverlay: soft band behind the name
    property bool showFolderCount: true // unnamed folders show "3 apps"
    property bool showBadges: true      // counts / progress apps publish for their launchers
    property int recentFilesCount: 5    // an app's recent files in its right-click menu (0 = off)
    // Live tiles
    property bool dragGhost: true       // a faded copy stays in a dragged tile's original spot
    property bool liveFlip: true        // flip between frames (off = cross-fade)
    property bool liveRunning: true     // the menu is open: frames change only then
    readonly property int splitterWidth: Kirigami.Units.smallSpacing * 2   // the bar beside an always-shown list
    readonly property int chrome: railWidth + (listHidden ? 0 : listWidth + splitterWidth) + 2 * tilePadding
}
