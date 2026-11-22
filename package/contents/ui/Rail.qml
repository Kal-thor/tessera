// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import Tessera.Native

// The bar: menu button, then the user's arranged actions and spacers (BarSettings).
// Expands over the app list on hover (no layout jump) or via the menu button.
FocusScope {
    id: rail
    property int collapsedWidth: Kirigami.Units.gridUnit * 2
    property int expandedWidth: Kirigami.Units.gridUnit * 12
    property bool expanded: false
    property string barMode: "expanding"
    property string placement: "left"
    property string section: "side"
    property string layoutJson: ""
    property bool editMode: false
    property int iconSize: Kirigami.Units.iconSizes.smallMedium
    property int gap: 0
    property font launcherFont: Kirigami.Theme.defaultFont
    readonly property string effectiveMode: ["expanding", "icons", "names", "pill", "compact"].indexOf(barMode) >= 0 ? barMode : "expanding"
    readonly property string effectivePlacement: effectiveMode === "compact" ? "bottom" : (["left", "bottom", "split"].indexOf(placement) >= 0 ? placement : "left")
    readonly property bool horizontal: section === "bottom"
    // the bar that shows everything when there's only one ("corner" is never one)
    readonly property bool primary: section === "bottom" ? effectivePlacement === "bottom" : section === "side" && effectivePlacement !== "bottom"
    readonly property bool labelsShown: effectiveMode === "names" || ((effectiveMode === "expanding" || effectiveMode === "pill") && expanded)
    readonly property bool floating: effectiveMode === "pill"
    readonly property int buttonExtent: Math.max(collapsedWidth, iconSize + 12, launcherFont.pixelSize + 16)
    readonly property int buttonWidth: horizontal && labelsShown ? expandedWidth : buttonExtent
    readonly property int safeGap: Math.max(0, Math.min(24, gap))
    signal layoutEdited(string json)
    signal editModeRequested(bool editing)
    BarSettings { id: settings; layoutJson: rail.layoutJson }
    function expandFromHover() {
        if (effectiveMode === "expanding" || effectiveMode === "pill") expanded = true
    }
    onEffectiveModeChanged: { expanded = false; pinnedOpen = false }
    function includesAction(id) {
        const row = settings.rows.find(r => r.id === id)
        return row && row.visible && (effectivePlacement === "split" ? row.placement === section : primary)
    }
    // ---- layout: fixed items, gaps and stretches along the bar ----
    function spacerExtent(kind) {
        if (kind === "gap") return Math.round(buttonExtent / 2)
        return editMode ? Math.round(buttonExtent / 2) : 0   // a stretch is grabbable while editing
    }
    function itemExtent(kind) { return kind === "action" ? (horizontal ? buttonWidth : buttonExtent) : spacerExtent(kind) }
    function inSection(row) {
        return row.visible && (effectivePlacement === "split" ? row.placement === section : primary)
    }
    // The sequence this bar shows (spacers included) while a drag is going on: the dragged
    // item leaves its place, and a placeholder of its size marks where it will land.
    readonly property var sequence: {
        let seq = settings.rows.filter(r => inSection(r) && r.id !== draggingId).map(r => ({id: r.id, kind: r.kind}))
        if (incomingId !== "") {
            const ph = {id: "__placeholder", kind: incomingKind}
            const at = seq.findIndex(r => r.id === incomingBefore)
            seq.splice(at < 0 ? seq.length : at, 0, ph)
        }
        return seq
    }
    readonly property real length: horizontal ? width : height
    // the room everything needs without stretching (doesn't depend on the bar's own size)
    readonly property real fixedLength: {
        let fixed = 0
        for (const r of sequence) fixed += itemExtent(r.kind) + safeGap
        return Math.max(0, fixed - safeGap)
    }
    // id → { pos, size }; the free space goes to the stretches (none: the vertical bar keeps
    // its actions at the far end, the horizontal one packs them at the start)
    readonly property var slots: {
        const seq = sequence.slice()
        // no stretch: the side bar keeps a leading menu button at the top and the rest at the far
        // end (the original look); the bottom bar packs everything at the start
        if (!seq.some(r => r.kind === "stretch"))
            seq.splice(horizontal ? seq.length : (seq.length && seq[0].id === "menu" ? 1 : 0), 0, {id: "__implicit", kind: "stretch"})
        let fixed = 0, stretches = 0
        for (const r of seq) {
            fixed += itemExtent(r.kind) + safeGap
            if (r.kind === "stretch") ++stretches
        }
        fixed -= safeGap
        const share = Math.max(0, length - fixed) / Math.max(1, stretches)
        const out = {}
        let pos = 0
        for (const r of seq) {
            const size = itemExtent(r.kind) + (r.kind === "stretch" ? share : 0)
            out[r.id] = {pos: Math.round(pos), size: Math.round(size)}
            pos += size + safeGap
        }
        return out
    }
    function slotPos(id) { return slots[id] ? slots[id].pos : (frozen[id] !== undefined ? frozen[id] : 0) }
    property var frozen: ({})      // where a dragged item was, while it's away
    function moveAction(id, before) {
        const json = settings.moved(id, before, section)
        Qt.callLater(() => rail.layoutEdited(json))
    }
    function addSpacer(kind) {
        const json = settings.withSpacer(kind, section, "")
        Qt.callLater(() => rail.layoutEdited(json))
    }
    function removeSpacer(id) {
        const json = settings.removed(id)
        Qt.callLater(() => rail.layoutEdited(json))
    }

    // ---- drag in edit mode: the item's icon follows the pointer, the others make room ----
    property string draggingId: ""          // dragged from this bar
    property string incomingId: ""          // being dragged over this bar
    property string incomingKind: "action"
    property string incomingBefore: ""
    function kindOf(id) { return settings.kindOf(id) }
    function startDrag(id) {
        const f = {}
        f[id] = slotPos(id)
        frozen = f
        // the placeholder starts where the item was, so nothing moves until the pointer does
        const seq = sequence
        const i = seq.findIndex(r => r.id === id)
        incomingBefore = i >= 0 && i + 1 < seq.length ? seq[i + 1].id : ""
        incomingKind = kindOf(id)
        incomingId = id
        draggingId = id
    }
    function endDrag() { draggingId = ""; incomingId = "" }
    // pointer at p along the bar: before which item does the dragged one go?
    function updateTarget(id, p) {
        if (incomingId !== id) { incomingId = id; incomingKind = kindOf(id) }
        const ph = slots.__placeholder
        if (ph && p >= ph.pos && p < ph.pos + ph.size) return   // still over its own gap
        let before = ""
        for (const r of sequence) {
            if (r.id === "__placeholder" || !slots[r.id]) continue
            const s = slots[r.id]
            if (p < s.pos + s.size / 2) { before = r.id; break }
        }
        incomingBefore = before
    }
    signal placesRequested()
    property bool placesOpen: false
    // Full screen ↔ popup (Settings → General → Full screen)
    property bool fullScreen: false
    signal fullScreenToggleRequested()
    // When true the top button toggles the app list instead of expanding the rail.
    property bool menuTogglesAppList: false
    property bool appListShown: false
    // look: the popup's corner radius (custom background) and an optional own background
    property int outerRadius: 0
    property var ownColor: null          // null = none
    property real ownOpacity: 0.6
    property var highlightOverride: null
    property bool flatControls: false      // Settings → Appearance → Buttons and rows: Tessera
    signal requestClose()
    signal toggleAppList()
    signal backgroundContextMenu(Item item, real x, real y)
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (eventPoint) => editMenu.popup(rail, eventPoint.position.x, eventPoint.position.y)
    }

    PC3.Menu {
        // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
        onVisibleChanged: Menus.track(this)
        id: editMenu
        onClosed: rail.forceActiveFocus()
        PC3.MenuItem {
            objectName: "editBarAction"
            text: rail.editMode ? i18nc("@action:inmenu", "Finish editing bar") : i18nc("@action:inmenu", "Edit bar")
            icon.name: "document-edit"
            onTriggered: rail.editModeRequested(!rail.editMode)
        }
        PC3.MenuItem {
            objectName: "addGapAction"
            visible: rail.editMode && rail.section !== "corner"
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Add gap")
            icon.name: "distribute-vertical-equal"
            onTriggered: rail.addSpacer("gap")
        }
        PC3.MenuItem {
            visible: rail.editMode && rail.section !== "corner"
            height: visible ? implicitHeight : 0
            text: i18nc("@action:inmenu", "Add stretchy spacer")
            icon.name: "distribute-vertical-page"
            onTriggered: rail.addSpacer("stretch")
        }
        PC3.MenuItem {
            text: i18nc("@action:inmenu", "Configure Tessera…")
            icon.name: "configure"
            onTriggered: rail.backgroundContextMenu(rail, 0, 0)
        }
    }
    width: horizontal ? Math.max(buttonExtent, fixedLength) : (labelsShown ? expandedWidth : collapsedWidth)
    Behavior on width {
        enabled: Kirigami.Units.longDuration > 0
        NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
    }
    // One Tab stop; Up/Down move between the buttons (wrapping). The scope remembers
    // the last focused button, and starts on the top one.
    activeFocusOnTab: true
    readonly property var buttons: {
        const byId = {user: userButton, places: placesButton, documents: documentsButton, pictures: picturesButton, settings: settingsButton, power: powerButton,
                      downloads: downloadsButton, music: musicButton, videos: videosButton, home: homeButton, network: networkButton, filemanager: fileManagerButton,
                      fullscreen: fullScreenButton}
        byId.menu = menuButton
        for (let i = 0; i < folderButtons.count; ++i) {
            const b = folderButtons.itemAt(i)
            if (b) byId[b.actionId] = b
        }
        return settings.rows.filter(r => r.kind === "action" && includesAction(r.id)).map(r => byId[r.id]).filter(b => !!b)
    }
    onButtonsChanged: {
        if (activeFocus && buttons.length && !buttons.some(b => b.activeFocus)) Qt.callLater(() => buttons[0].forceActiveFocus())
    }
    function step(from, delta) {
        const visible = buttons.filter(b => b.visible && b.enabled)
        if (!visible.length) return
        const i = visible.indexOf(from)
        visible[(i + delta + visible.length) % visible.length].forceActiveFocus(Qt.TabFocusReason)
    }
    Accessible.name: i18nc("@label accessible", "Places and power")
    Accessible.role: Accessible.ToolBar

    Rectangle { // own background colour (Settings → Appearance)
        objectName: "railBackground"
        anchors.fill: parent
        visible: rail.ownColor !== null || rail.floating || rail.editMode
        // a floating pill with no own colour gets a light tint and outline so it reads as detached
        color: rail.ownColor ? Qt.alpha(rail.ownColor, rail.ownOpacity)
             : rail.floating ? Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.textColor, 0.10))
             : Qt.alpha(Kirigami.Theme.backgroundColor, rail.ownOpacity)
        border.width: rail.floating ? 1 : 0
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
        radius: rail.floating ? rail.buttonExtent / 2 : rail.outerRadius
    }
    Rectangle {
        anchors.fill: parent
        color: Kirigami.Theme.backgroundColor
        radius: rail.floating ? rail.buttonExtent / 2 : rail.outerRadius
        opacity: rail.labelsShown ? 0.98 : 0
        Behavior on opacity { enabled: Kirigami.Units.longDuration > 0; NumberAnimation { duration: Kirigami.Units.shortDuration } }
    }
    Rectangle { // separator / edge shadow when expanded
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        width: 1
        color: Kirigami.Theme.textColor
        opacity: rail.labelsShown ? 0.15 : 0
    }

    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (hovered && (rail.effectiveMode === "expanding" || rail.effectiveMode === "pill")) {
                hoverTimer.restart()
            } else {
                hoverTimer.stop()
                if (!rail.pinnedOpen) rail.expanded = false
            }
        }
    }
    property bool pinnedOpen: false   // opened with the menu button
    Timer { id: hoverTimer; interval: 400; onTriggered: rail.expandFromHover() }
    onExpandedChanged: if (!expanded) pinnedOpen = false

    component RailButton: PC3.ToolButton {
        id: btn
        property string actionId: ""
        objectName: "bar-" + actionId
        visible: rail.includesAction(actionId)
        x: rail.horizontal ? rail.slotPos(actionId) : 0
        y: rail.horizontal ? 0 : rail.slotPos(actionId)
        opacity: rail.draggingId === actionId ? 0 : 1
        Behavior on x { enabled: rail.animateSlots; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: rail.animateSlots; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
        width: rail.horizontal ? rail.buttonWidth : rail.width
        height: rail.buttonExtent
        font: rail.launcherFont
        BarDrag { item: btn; itemId: btn.actionId; enabled: rail.editMode }
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: rail.editMode ? 1 : 0; border.color: Kirigami.Theme.highlightColor }
        display: PC3.AbstractButton.TextBesideIcon
        icon.width: Math.max(16, Math.min(64, rail.iconSize))
        icon.height: Math.max(16, Math.min(64, rail.iconSize))
        Accessible.name: text
        activeFocusOnTab: false
        PC3.ToolTip.text: text
        PC3.ToolTip.visible: hovered && !rail.labelsShown
        PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
        HighlightOverlay { control: btn; colour: rail.highlightOverride; flat: rail.flatControls; parent: btn }
        Keys.onUpPressed: rail.step(btn, -1)
        Keys.onDownPressed: rail.step(btn, 1)
        Keys.onLeftPressed: (event) => { if (rail.horizontal) rail.step(btn, rail.LayoutMirroring.enabled ? 1 : -1); else event.accepted = false }
        Keys.onRightPressed: (event) => { if (rail.horizontal) rail.step(btn, rail.LayoutMirroring.enabled ? -1 : 1); else event.accepted = false }
        Keys.onMenuPressed: editMenu.popup(btn, 0, height)
        Keys.onEscapePressed: if (rail.editMode) rail.editModeRequested(false)
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Item {
                Layout.preferredWidth: rail.buttonExtent - btn.leftPadding - btn.rightPadding
                Layout.fillHeight: true
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: btn.icon.width; height: btn.icon.height
                    source: btn.icon.name || btn.icon.source
                }
            }
            PC3.Label {
                Layout.fillWidth: true
                text: btn.text
                elide: Text.ElideRight
                opacity: rail.labelsShown ? 1 : 0
                visible: opacity > 0
            }
        }
    }

    readonly property bool animateSlots: Kirigami.Units.longDuration > 0 && (incomingId !== "" || draggingId !== "")
    // A drag source: a pointer-following proxy carries the id to whichever bar is under it.
    component BarDrag: Item {
        id: bd
        required property Item item
        required property string itemId
        anchors.fill: parent
        DragHandler {
            id: handler
            enabled: bd.enabled
            target: null
            onActiveChanged: {
                if (active) {
                    rail.startDrag(bd.itemId)
                } else {
                    proxy.Drag.drop()
                    rail.endDrag()
                }
            }
        }
        Item {
            id: proxy
            parent: rail
            readonly property point at: rail.mapFromItem(null, handler.centroid.scenePosition.x, handler.centroid.scenePosition.y)
            x: at.x; y: at.y
            width: 1; height: 1
            property string actionId: bd.itemId   // what the drop areas read
            Drag.active: handler.active
            Drag.source: proxy
            Drag.keys: ["tessera-bar-action"]
            Drag.supportedActions: Qt.MoveAction
        }
        Binding { target: ghost; property: "source"; value: proxy; when: handler.active }
    }
    // the dragged item under the pointer: just its icon (a short bar for spacers)
    Item {
        id: ghost
        objectName: "dragGhost"
        property Item source: null
        readonly property string itemId: source ? source.actionId : ""
        readonly property var button: rail.buttons.find(b => b.actionId === itemId) || null
        readonly property string iconSource: button ? (button.icon.name || String(button.icon.source)) : ""
        visible: rail.draggingId !== "" && source !== null
        onVisibleChanged: if (!visible) source = null
        z: 100
        width: rail.iconSize + 8; height: width
        x: source ? source.x - width / 2 : 0
        y: source ? source.y - height / 2 : 0
        Rectangle {
            anchors.fill: parent
            radius: Kirigami.Units.cornerRadius
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.85)
            border.color: Kirigami.Theme.highlightColor
            border.width: 1
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            visible: ghost.button !== null
            width: rail.iconSize; height: width
            source: ghost.iconSource
        }
        Rectangle { // spacer
            anchors.centerIn: parent
            visible: ghost.button === null
            width: parent.width * 0.7; height: 3; radius: 1.5
            color: Kirigami.Theme.highlightColor
        }
    }
    // Drops anywhere on the bar: the placeholder marks the spot
    DropArea {
        anchors.fill: parent
        keys: ["tessera-bar-action"]
        function along(drag) { return rail.horizontal ? drag.x + flick.contentX : drag.y + flick.contentY }
        onPositionChanged: (drag) => { if (rail.editMode && drag.source && drag.source.actionId) rail.updateTarget(drag.source.actionId, along(drag)) }
        onEntered: (drag) => { if (rail.editMode && drag.source && drag.source.actionId) rail.updateTarget(drag.source.actionId, along(drag)) }
        onExited: rail.incomingId = ""
        onDropped: (drop) => {
            if (rail.editMode && drop.source && drop.source.actionId) {
                rail.moveAction(drop.source.actionId, rail.incomingBefore)
                drop.acceptProposedAction()
            }
            rail.incomingId = ""
        }
    }
    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentWidth: rail.horizontal ? Math.max(width, rail.fixedLength) : width
        contentHeight: rail.horizontal ? height : Math.max(height, rail.fixedLength)

        Repeater { // spacers: empty space, outlined while editing
            model: settings.rows.filter(r => r.kind !== "action" && rail.inSection(r)).map(r => r.id)
            Item {
                id: spacer
                required property string modelData
                objectName: "spacer-" + modelData
                readonly property bool outlined: rail.editMode
                x: rail.horizontal ? rail.slotPos(modelData) : 0
                y: rail.horizontal ? 0 : rail.slotPos(modelData)
                width: rail.horizontal ? (rail.slots[modelData] ? rail.slots[modelData].size : 0) : rail.width
                height: rail.horizontal ? rail.buttonExtent : (rail.slots[modelData] ? rail.slots[modelData].size : 0)
                opacity: rail.draggingId === modelData ? 0 : 1
                Behavior on x { enabled: rail.animateSlots; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: rail.animateSlots; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    visible: spacer.outlined
                    color: "transparent"
                    radius: Kirigami.Units.cornerRadius
                    border.width: 1
                    border.color: Qt.alpha(Kirigami.Theme.textColor, 0.35)
                    PC3.Label {
                        anchors.centerIn: parent
                        width: parent.width - 4
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        opacity: 0.7
                        visible: parent.height >= font.pixelSize || parent.height >= 12
                        text: spacer.modelData.indexOf("gap") === 0 ? i18nc("@info bar spacer", "Gap") : i18nc("@info bar spacer", "Stretch")
                    }
                }
                BarDrag { item: spacer; itemId: spacer.modelData; enabled: rail.editMode }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    enabled: rail.editMode
                    onTapped: spacerMenu.popup(spacer, point.position.x, point.position.y)
                }
                PC3.Menu {
                    // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
                    onVisibleChanged: Menus.track(this)
                    id: spacerMenu
                    PC3.MenuItem {
                        text: i18nc("@action:inmenu", "Remove spacer")
                        icon.name: "list-remove"
                        onTriggered: rail.removeSpacer(spacer.modelData)
                    }
                }
            }
        }
        flickableDirection: rail.horizontal ? Flickable.HorizontalFlick : Flickable.VerticalFlick

        RailButton {
            id: menuButton
            actionId: "menu"
            focus: true
            icon.name: "application-menu"
            text: rail.menuTogglesAppList
                ? (rail.appListShown ? i18nc("@action:button", "Pinned tiles") : i18nc("@action:button", "All apps"))
                : (rail.expanded ? i18nc("@action:button", "Collapse") : i18nc("@action:button", "Expand"))
            checkable: rail.menuTogglesAppList
            checked: rail.menuTogglesAppList && rail.appListShown
            onClicked: {
                if (rail.editMode) { rail.editModeRequested(false); return }
                if (rail.menuTogglesAppList) {
                    rail.expanded = false
                    rail.toggleAppList()
                } else if (rail.effectiveMode === "expanding" || rail.effectiveMode === "pill") {
                    rail.expanded = !rail.expanded
                    rail.pinnedOpen = rail.expanded
                }
            }
        }


        RailButton {
            id: userButton
            actionId: "user"
            text: UserInfo.fullName
            icon.name: "user-identity"
            icon.source: UserInfo.avatar
            onClicked: if (!rail.editMode) userMenu.popup(userButton, rail.collapsedWidth, 0)
            PC3.Menu {
                // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
                onVisibleChanged: Menus.track(this)
                id: userMenu
                PC3.MenuItem { text: i18nc("@action:inmenu", "Change account settings"); icon.name: "system-users"; onTriggered: { Launcher.openSystemSettings("kcm_users"); rail.requestClose() } }
                PC3.MenuItem { text: i18nc("@action:inmenu", "Lock"); icon.name: "system-lock-screen"; height: visible ? implicitHeight : 0; visible: Session.canLock; onTriggered: { rail.requestClose(); Session.lock() } }
                PC3.MenuItem { text: i18nc("@action:inmenu", "Sign out"); icon.name: "system-log-out"; height: visible ? implicitHeight : 0; visible: Session.canLogout; onTriggered: { rail.requestClose(); Session.requestLogout() } }
                PC3.MenuItem { text: i18nc("@action:inmenu", "Switch user"); icon.name: "system-switch-user"; height: visible ? implicitHeight : 0; visible: Session.canSwitchUser; onTriggered: { rail.requestClose(); Session.switchUser() } }
            }
        }
        RailButton {
            id: placesButton
            actionId: "places"
            text: i18nc("@action:button", "Places")
            icon.name: "compass"
            checkable: true
            checked: rail.placesOpen
            onClicked: { checked = Qt.binding(() => rail.placesOpen); if (!rail.editMode) rail.placesRequested() }
        }
        RailButton {
            id: documentsButton
            actionId: "documents"
            text: i18nc("@action:button", "Documents")
            icon.name: "folder-documents-symbolic"
            onClicked: { if (rail.editMode) return; Launcher.openPlace("documents"); rail.requestClose() }
        }
        RailButton {
            id: picturesButton
            actionId: "pictures"
            text: i18nc("@action:button", "Pictures")
            icon.name: "folder-pictures-symbolic"
            onClicked: { if (rail.editMode) return; Launcher.openPlace("pictures"); rail.requestClose() }
        }
        // more shortcuts (hidden until turned on in Settings → Layout and typography)
        component PlaceButton: RailButton {
            property string place
            onClicked: { if (rail.editMode) return; Launcher.openPlace(place); rail.requestClose() }
        }
        PlaceButton { id: downloadsButton; actionId: "downloads"; place: "downloads"; text: i18nc("@action:button", "Downloads"); icon.name: "folder-download-symbolic" }
        PlaceButton { id: musicButton; actionId: "music"; place: "music"; text: i18nc("@action:button", "Music"); icon.name: "folder-music-symbolic" }
        PlaceButton { id: videosButton; actionId: "videos"; place: "videos"; text: i18nc("@action:button", "Videos"); icon.name: "folder-videos-symbolic" }
        PlaceButton { id: homeButton; actionId: "home"; place: "home"; text: i18nc("@action:button", "Home"); icon.name: "user-home-symbolic" }
        PlaceButton { id: networkButton; actionId: "network"; place: "network"; text: i18nc("@action:button", "Network"); icon.name: "folder-network-symbolic" }
        RailButton {
            id: fileManagerButton
            actionId: "filemanager"
            text: Launcher.toolName("files") || i18nc("@action:button", "File manager")
            icon.name: "system-file-manager"
            onClicked: { if (rail.editMode) return; Launcher.launchTool("files"); rail.requestClose() }
        }
        RailButton {
            id: fullScreenButton
            objectName: "fullScreenButton"
            actionId: "fullscreen"
            text: rail.fullScreen ? i18nc("@action:button", "Exit Full Screen") : i18nc("@action:button", "Full Screen")
            icon.name: rail.fullScreen ? "view-restore" : "view-fullscreen"
            onClicked: { if (rail.editMode) return; rail.fullScreenToggleRequested() }
        }
        // your own folders
        Repeater {
            id: folderButtons
            model: settings.rows.filter(r => settings.isFolder(r.id))
            RailButton {
                required property var modelData
                actionId: modelData.id
                text: modelData.label
                icon.name: String(modelData.url).indexOf("file:") === 0 ? "folder-symbolic" : "folder-remote-symbolic"
                onClicked: { if (rail.editMode) return; Launcher.openUrl(modelData.url); rail.requestClose() }
            }
        }
        RailButton {
            id: settingsButton
            actionId: "settings"
            text: i18nc("@action:button", "Settings")
            icon.name: "configure"
            onClicked: { if (rail.editMode) return; Launcher.openSystemSettings(); rail.requestClose() }
        }
        RailButton {
            id: powerButton
            actionId: "power"
            text: i18nc("@action:button", "Power")
            icon.name: "system-shutdown"
            onClicked: if (!rail.editMode) powerMenu.popup(powerButton, rail.collapsedWidth, 0)
            PC3.Menu {
                // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
                onVisibleChanged: Menus.track(this)
                id: powerMenu
                PC3.MenuItem { text: i18nc("@action:inmenu", "Sleep"); icon.name: "system-suspend"; height: visible ? implicitHeight : 0; visible: Session.canSuspend; onTriggered: { rail.requestClose(); Session.suspend() } }
                PC3.MenuItem { text: i18nc("@action:inmenu", "Hibernate"); icon.name: "system-suspend-hibernate"; height: visible ? implicitHeight : 0; visible: Session.canHibernate; onTriggered: { rail.requestClose(); Session.hibernate() } }
                PC3.MenuItem { text: i18nc("@action:inmenu", "Restart"); icon.name: "system-reboot"; height: visible ? implicitHeight : 0; visible: Session.canReboot; onTriggered: { rail.requestClose(); Session.requestReboot() } }
                PC3.MenuItem { text: i18nc("@action:inmenu", "Shut down"); icon.name: "system-shutdown"; height: visible ? implicitHeight : 0; visible: Session.canShutdown; onTriggered: { rail.requestClose(); Session.requestShutdown() } }
            }
        }
    }
}
