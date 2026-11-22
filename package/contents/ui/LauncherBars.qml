// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// Two views of one configuration. A bar never writes configuration on construction.
FocusScope {
    id: bars
    property Metrics metrics: Metrics {}
    property string barMode: "expanding"
    property string placement: "left"
    property string layoutJson: ""
    property bool editMode: false
    property bool menuTogglesAppList: false
    property bool appListShown: false
    property bool placesOpen: false
    signal placesRequested()
    property bool fullScreen: false
    signal fullScreenToggleRequested()
    property var ownColor: null
    property real ownOpacity: 0.6
    property int outerRadius: 0
    property var highlightOverride: null
    property bool flatControls: false
    property alias expanded: side.expanded
    readonly property string effectivePlacement: side.effectivePlacement
    readonly property int detachedMargin: barMode === "pill" ? 8 : 0
    readonly property int sideInset: side.visible ? (barMode === "names" ? metrics.railExpandedWidth : metrics.railWidth) + 2 * detachedMargin : 0
    readonly property int bottomInset: bottom.visible ? bottom.buttonExtent + 2 * detachedMargin : 0
    readonly property bool cornerHasItem: corner.buttons.length > 0
    readonly property Rail primaryRail: effectivePlacement === "bottom" ? bottom : side
    signal requestClose()
    signal toggleAppList()
    signal layoutEdited(string json)
    signal backgroundContextMenu(Item item, real x, real y)
    activeFocusOnTab: true
    onVisibleChanged: if (!visible) { editMode = false; side.expanded = false; bottom.expanded = false }
    component Bar: Rail {
        barMode: bars.barMode
        placement: bars.placement
        layoutJson: bars.layoutJson
        editMode: bars.editMode
        collapsedWidth: bars.metrics.railWidth
        expandedWidth: bars.metrics.railExpandedWidth
        iconSize: bars.metrics.railIconSize
        gap: bars.metrics.railGap
        launcherFont: bars.metrics.launcherFont
        outerRadius: bars.outerRadius
        ownColor: bars.ownColor
        ownOpacity: bars.ownOpacity
        highlightOverride: bars.highlightOverride
        flatControls: bars.flatControls
        menuTogglesAppList: bars.menuTogglesAppList || effectiveMode === "icons" || effectiveMode === "names" || effectiveMode === "compact"
        appListShown: bars.appListShown
        placesOpen: bars.placesOpen
        onPlacesRequested: bars.placesRequested()
        fullScreen: bars.fullScreen
        onFullScreenToggleRequested: bars.fullScreenToggleRequested()
        activeFocusOnTab: false
        onRequestClose: bars.requestClose()
        onToggleAppList: bars.toggleAppList()
        onLayoutEdited: json => bars.layoutEdited(json)
        onEditModeRequested: editing => bars.editMode = editing
        onBackgroundContextMenu: (item, x, y) => bars.backgroundContextMenu(item, x, y)
    }
    Bar {
        id: side
        objectName: "sideBar"
        section: "side"
        visible: effectivePlacement !== "bottom"
        focus: visible
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: bars.detachedMargin; bottomMargin: bars.bottomInset + bars.detachedMargin }
        KeyNavigation.tab: corner.visible && bars.cornerHasItem ? corner : bottom.visible ? bottom : bars.KeyNavigation.tab
        KeyNavigation.backtab: bars.KeyNavigation.backtab
        KeyNavigation.right: bars.KeyNavigation.right
    }
    Bar {
        id: bottom
        objectName: "bottomBar"
        section: "bottom"
        visible: effectivePlacement === "bottom" || (effectivePlacement === "split" && (buttons.length > 0 || bars.cornerHasItem || bars.editMode))
        focus: effectivePlacement === "bottom"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: bars.detachedMargin; leftMargin: bars.sideInset + bars.detachedMargin }
        height: buttonExtent
        KeyNavigation.tab: bars.KeyNavigation.tab
        KeyNavigation.backtab: corner.visible && bars.cornerHasItem ? corner : side.visible ? side : bars.KeyNavigation.backtab
    }
    // Where the side and bottom bars meet: its own square, holding one item (or none).
    Bar {
        id: corner
        objectName: "cornerBar"
        section: "corner"
        // a single square: it never widens on hover (it would cover the bottom bar)
        barMode: bars.barMode === "names" ? "names" : "icons"
        menuTogglesAppList: true
        visible: side.visible && bottom.visible && effectivePlacement === "split"
        anchors { left: parent.left; bottom: parent.bottom; margins: bars.detachedMargin }
        width: bars.sideInset - 2 * bars.detachedMargin
        height: bars.bottomInset - 2 * bars.detachedMargin
        KeyNavigation.tab: bottom.visible ? bottom : bars.KeyNavigation.tab
        KeyNavigation.backtab: side
    }
}
