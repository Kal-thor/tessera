// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.ksvg as KSvg
// importing PlasmaCore makes KSvg use the current Plasma theme
import org.kde.plasma.core as PlasmaCore
import Tessera.Native

// One flat square tile. Tilts toward the press point, hover reveals a highlight.
Item {
    id: tile
    required property var tileData
    required property var metrics
    signal activated(var tileData)
    signal contextMenuRequested(var tileData, Item item, real x, real y)
    // drag and drop (handled by TileArea)
    property bool draggable: true
    property bool isDragSource: false
    property bool isDropTarget: false     // folder-merge target (after dwell)
    property bool folderOpen: false
    property int displayY: tileData.y     // TileArea shifts tiles below an open folder
    signal dragStarted(var tileData, Item item, point grabPos)
    signal dragMoved(point scenePos)
    signal dragFinished(point scenePos)
    signal dragLost()                     // destroyed while dragging
    readonly property bool isFolder: tileData.type === "folder"
    // ---- live tile ----
    LiveFeed {
        id: liveFeed
        feedId: !tile.isFolder && tile.tileData.liveEnabled !== false && tile.tileData.installed ? (tile.tileData.feed || "") : ""
    }
    readonly property var liveData: liveFeed.data
    // small tiles keep their icon (and show the badge); bigger ones show the live content
    readonly property bool live: liveFeed.available && size !== "small"
    // what the app itself publishes for its launcher (LauncherBadges: count, progress)
    property var launcherBadge: tile.metrics.showBadges && tile.tileData.type === "app" && tile.tileData.installed
                                ? (LauncherBadges.revision, LauncherBadges.badgeFor(tile.tileData.key)) : ({})
    // a live tile's own badge wins over the app's count
    readonly property int badge: liveFeed.available && liveData.badge !== undefined ? liveData.badge
                                 : launcherBadge.countVisible ? launcherBadge.count : -1

    readonly property bool reducedMotion: Kirigami.Units.longDuration === 0
    // Colourless glass, or no pane at all.
    // the tile's own colour, else the default one (Settings → Tiles)
    readonly property string colourValue: tileData.color || metrics.defaultTileColor || "accent"
    readonly property bool clearMatte: colourValue === "clearmatte"
    readonly property bool clear: colourValue === "clear" || clearMatte    // the see-through pane
    readonly property bool bare: colourValue === "none"
    readonly property bool colourless: clear || bare
    readonly property bool ownColour: /^#[0-9a-fA-F]{6}$/.test(colourValue)
    readonly property color baseColor: ownColour ? colourValue : (metrics.accentColor || Kirigami.Theme.highlightColor)
    readonly property bool darkBase: (0.299 * baseColor.r + 0.587 * baseColor.g + 0.114 * baseColor.b) < 0.6
    readonly property bool hasImage: !colourless && bgImage.status === Image.Ready
    // solid | glass | matte | satin: the tile's own choice, else the menu's
    readonly property var styles: ["solid", "glass", "matte", "satin"]
    readonly property string effectiveStyle: styles.indexOf(tileData.style) >= 0 ? tileData.style
                                           : styles.indexOf(metrics.tileStyle) >= 0 ? metrics.tileStyle : "solid"
    readonly property bool glass: effectiveStyle === "glass" && !colourless
    readonly property real clarity: Math.max(0, Math.min(1, metrics.glassClarity))
    readonly property real glassTint: 0.30 + 0.20 * clarity     // tile colour over what's behind
    readonly property real glassFrost: 0.02 + 0.26 * clarity    // milky white on top
    // roughly what the name is drawn on (glass: over the menu's own background)
    readonly property color surfaceColor: {
        if (!glass) return baseColor
        const bg = Kirigami.Theme.backgroundColor
        const mix = (a, b, t) => Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
        return mix(mix(bg, baseColor, glassTint), Qt.rgba(1, 1, 1, 1), glassFrost)
    }
    function luminance(c) {
        const f = (v) => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
    }
    // Over a picture the label sits on a dark scrim, so it's always white. Glass picks
    // whichever of white/black reads better; the other styles keep the solid rule.
    readonly property color fg: hasImage ? "white"
                              : colourless ? Kirigami.Theme.textColor
                              : glass ? ((1.05 / (luminance(surfaceColor) + 0.05)) >= ((luminance(surfaceColor) + 0.05) / 0.05) ? "white" : "black")
                              : darkBase ? "white" : "black"
    readonly property bool nameShown: size !== "small" && !tileData.hideName
    readonly property string size: tileData.size
    // Square area for the icon (or the folder's 2x2 preview). Small tiles have no
    // label so the icon nearly fills them; the others keep a band for the label.
    readonly property real iconBox: {
        const side = Math.min(width, height)
        if (size === "small") return Math.max(0, side - 2 * Kirigami.Units.smallSpacing)
        if (metrics.labelOverlay) return Math.round(side * (size === "large" ? 0.66 : 0.8))
        if (size === "large") return Math.round(side * 0.5)
        return Math.round(side * 0.65)   // medium, wide (height-limited)
    }
    // A folder's four mini icons get a bit more room on a large tile.
    readonly property real previewBox: size === "large" && !metrics.labelOverlay ? Math.round(Math.min(width, height) * 0.62) : iconBox
    readonly property int radius: Math.min(metrics.tileRadius, Math.floor(Math.min(width, height) / 2))
    // overlay mode: centre the icon; otherwise lift it to make room for the label
    readonly property real iconOffset: size === "small" || metrics.labelOverlay || !nameShown ? 0 : -Kirigami.Units.smallSpacing * 1.5

    property var previewPos: null          // live drag preview: { x, y } in cells
    x: (previewPos ? previewPos.x : tileData.x) * (metrics.cell + metrics.cellGap)
    y: (previewPos ? previewPos.y : displayY) * (metrics.cell + metrics.cellGap)
    // slide while a preview is shown and back after it; follows reduced-motion
    Behavior on x { enabled: !tile.reducedMotion && tile.animateMoves; NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: !tile.reducedMotion && tile.animateMoves; NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
    property bool animateMoves: false
    onPreviewPosChanged: { animateMoves = true; settle.restart() }
    Timer { id: settle; interval: Kirigami.Units.longDuration * 2; onTriggered: tile.animateMoves = tile.previewPos !== null }
    opacity: isDragSource ? (metrics.dragGhost ? 0.3 : 0) : 1
    z: isDropTarget ? 2 : 0
    width: tileData.w * (metrics.cell + metrics.cellGap) - metrics.cellGap
    height: tileData.h * (metrics.cell + metrics.cellGap) - metrics.cellGap

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: isFolder ? (tileData.name
            ? i18ncp("@info accessible folder tile", "Folder %2, %1 tile", "Folder %2, %1 tiles", tileData.count, tileData.name)
            : i18ncp("@info accessible unnamed folder tile", "Folder, %1 tile", "Folder, %1 tiles", tileData.count))
        : tileData.installed ? tileData.name : i18nc("@info accessible tile", "%1, not installed", tileData.name)
    Accessible.description: tile.live && liveFace ? liveFace.spoken
                            : tile.badge >= 0 ? i18ncp("@info accessible live tile badge", "%1 new item", "%1 new items", tile.badge) : ""
    Accessible.onPressAction: tile.activated(tile.tileData)
    Keys.onReturnPressed: tile.activated(tile.tileData)
    Keys.onEnterPressed: tile.activated(tile.tileData)
    Keys.onSpacePressed: tile.activated(tile.tileData)
    Keys.onMenuPressed: tile.contextMenuRequested(tile.tileData, tile, width / 2, height / 2)
    // arrows / Ctrl+arrows / Ctrl+plus/minus are handled by TileArea
    signal navigationKey(var event)
    // inline rename (folders)
    property bool renaming: false
    readonly property Item liveFace: liveFaceLoader.item
    signal renameAccepted(string text)
    signal renameCancelled()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
            tile.contextMenuRequested(tile.tileData, tile, width / 2, height / 2)
            event.accepted = true
        } else {
            tile.navigationKey(event)
        }
    }

    Item {
        id: face
        anchors.fill: parent
        // monochrome icons on a tile follow the tile's text colour, not the launcher's
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: tile.Kirigami.Theme.colorSet
        Kirigami.Theme.textColor: tile.fg
        Kirigami.Theme.highlightColor: tile.Kirigami.Theme.highlightColor
        Kirigami.Theme.backgroundColor: tile.colourless ? tile.Kirigami.Theme.backgroundColor : tile.baseColor
        transform: [
            Rotation {
                id: tilt
                origin.x: face.width / 2
                origin.y: face.height / 2
                axis { x: tap.pressed ? -(tap.point.position.y - face.height / 2) : 0; y: tap.pressed ? (tap.point.position.x - face.width / 2) : 0; z: 0 }
                angle: tap.pressed && !tile.reducedMotion ? 8 : 0
                Behavior on angle { enabled: !tile.reducedMotion; NumberAnimation { duration: Kirigami.Units.shortDuration } }
            },
            Scale {
                origin.x: face.width / 2
                origin.y: face.height / 2
                xScale: tap.pressed && !tile.reducedMotion ? 0.97 : 1
                yScale: xScale
            }
        ]

        Rectangle {
            objectName: "tileBackground"
            anchors.fill: parent
            visible: !tile.colourless
            radius: tile.radius
            readonly property color solidColor: tile.isFolder ? Qt.darker(tile.baseColor, tile.folderOpen ? 1.45 : 1.25) : tile.baseColor
            color: tile.glass ? Qt.alpha(solidColor, tile.glassTint) : solidColor
            // glass has its own clarity; the transparency slider is for the other styles
            opacity: (tile.tileData.installed ? 1 : 0.45) * (tile.glass ? 1 : tile.metrics.tileOpacity)
        }
        Rectangle {
            objectName: "clearGlass"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.clear
            color: Qt.alpha(tile.Kirigami.Theme.textColor, tile.clearMatte ? 0.11 : 0.08)
        }
        Rectangle {
            objectName: "clearGlassSheen"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.clear && !tile.clearMatte
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.16) }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.03) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
        Rectangle {
            objectName: "clearGlassEdge"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.clear
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(tile.Kirigami.Theme.textColor, 0.22)
        }
        Item { // clear matte: the matte grain over the clear pane
            objectName: "clearMatteGrain"
            anchors.fill: parent
            visible: tile.clearMatte
            layer.enabled: visible && tile.radius > 0
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: imageMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Image {
                objectName: "clearMatteGrainImage"
                anchors.fill: parent
                // on a see-through pane the full matte grain reads as noise: a faint hint only
                opacity: 0.12
                source: Qt.resolvedUrl("../images/grain.png")
                fillMode: Image.Tile
                smooth: false
            }
        }
        Rectangle { // glass: milky frost (clear … frosted)
            objectName: "glassFrost"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.glass
            color: "white"
            opacity: tile.glassFrost
        }
        Rectangle { // glass: light catching the top edge
            objectName: "glassSheen"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.glass
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.20) }
                GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.03) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
        Item { // matte: a very fine grain, clipped to the tile's shape
            objectName: "matteGrain"
            anchors.fill: parent
            visible: tile.effectiveStyle === "matte" && !tile.colourless
            opacity: tile.tileData.installed ? 1 : 0.45
            layer.enabled: visible && tile.radius > 0
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: imageMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("../images/grain.png")
                fillMode: Image.Tile
                smooth: false
            }
        }
        Shape { // satin: a soft diagonal sheen, brighter under the pointer
            objectName: "satinSheen"
            anchors.fill: parent
            visible: tile.effectiveStyle === "satin" && !tile.colourless
            preferredRendererType: Shape.CurveRenderer
            opacity: hover.hovered ? 1 : 0.7
            Behavior on opacity { enabled: !tile.reducedMotion; NumberAnimation { duration: Kirigami.Units.longDuration } }
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    x1: 0; y1: 0
                    x2: tile.width; y2: tile.height
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.04) }
                    GradientStop { position: 0.32; color: Qt.rgba(1, 1, 1, 0.20) }
                    GradientStop { position: 0.52; color: Qt.rgba(1, 1, 1, 0.05) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.12) }
                }
                PathRectangle {
                    x: 0; y: 0
                    width: tile.width; height: tile.height
                    radius: tile.radius
                }
            }
        }
        Item { // picture + its scrim, clipped to the rounded shape when needed
            id: imageLayer
            objectName: "tileImageLayer"
            anchors.fill: parent
            visible: tile.hasImage
            opacity: tile.metrics.tileOpacity
            layer.enabled: tile.radius > 0 && visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: imageMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        Image { // optional background picture (local file); falls back to the colour
            id: bgImage
            objectName: "tileBackgroundImage"
            anchors.fill: parent
            source: tile.tileData.image || ""
            visible: status === Image.Ready
            asynchronous: true
            cache: true
            fillMode: Image.PreserveAspectCrop
            // decode at tile size: a 4K wallpaper must not be held at full resolution
            sourceSize.width: Math.ceil(tile.width * Screen.devicePixelRatio)
            sourceSize.height: Math.ceil(tile.height * Screen.devicePixelRatio)
            opacity: tile.tileData.installed ? 1 : 0.45
        }
        Rectangle { // scrim so the label stays readable on any picture
            visible: bgImage.visible && tile.size !== "small"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.min(parent.height, Kirigami.Units.gridUnit * 2.5)
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) }
            }
        }
        }
        Rectangle { // mask shape for rounded pictures (rendered only into the effect)
            id: imageMask
            anchors.fill: parent
            radius: tile.radius
            visible: false
            layer.enabled: true
            layer.smooth: true
        }
        Rectangle { // drop-to-make-folder feedback
            anchors.fill: parent
            anchors.margins: -3
            visible: tile.isDropTarget
            radius: tile.radius > 0 ? tile.radius + 3 : 0
            color: "transparent"
            border.width: 3
            border.color: Kirigami.Theme.textColor
        }
        // hover reveal highlight: soft light that follows the pointer + 1px border
        Rectangle { // clear tiles: a soft highlight in the theme's text colour on hover
            objectName: "bareHover"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.colourless && hover.hovered
            color: Qt.alpha(Kirigami.Theme.textColor, 0.10)
        }
        Rectangle {
            objectName: "hoverSheen"
            anchors.fill: parent
            radius: tile.radius
            // matte has no shine; satin brightens its own sheen instead
            visible: hover.hovered && !tile.colourless && tile.effectiveStyle !== "matte" && tile.effectiveStyle !== "satin"
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.18) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.04) }
            }
        }
        Rectangle {
            objectName: "tileFocusFrame"
            anchors.fill: parent
            radius: tile.radius
            color: "transparent"
            border.width: tile.activeFocus ? 2 : 1
            readonly property color edge: tile.metrics.highlightOverride ? tile.metrics.highlightOverride
                                        : tile.colourless ? Kirigami.Theme.textColor : Qt.rgba(1, 1, 1, 1)
            // (Tile keyboard focus: Theme draws the theme's focus frame instead, see below)
            readonly property bool ownFocus: tile.activeFocus && !tile.metrics.themeFocus
            border.color: Qt.alpha(edge, ownFocus ? 0.9 : (hover.hovered ? (tile.colourless ? 0.35 : 0.45) : 0))
        }
        Rectangle { // glass: thin bright edge
            objectName: "glassEdge"
            anchors.fill: parent
            radius: tile.radius
            visible: tile.glass && !tile.activeFocus
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.30 + 0.15 * tile.clarity)
        }

        Grid { // folder: mini preview of up to four icons
            id: folderGrid
            visible: tile.isFolder
            anchors.centerIn: parent
            anchors.verticalCenterOffset: tile.iconOffset
            columns: 2
            spacing: Math.max(2, Math.round(Kirigami.Units.smallSpacing / 2))
            Repeater {
                model: tile.isFolder ? tile.tileData.preview : []
                Kirigami.Icon {
                    required property var modelData
                    width: Math.floor((tile.previewBox - folderGrid.spacing) / 2)
                    height: width
                    source: modelData || "application-x-executable"
                }
            }
        }
        // made only while the tile is live: every item costs time each time the menu opens
        Loader {
            id: liveFaceLoader
            anchors.fill: parent
            active: tile.live
            sourceComponent: LiveFace {
                metrics: tile.metrics
                objectName: "liveFace"
                feedData: tile.liveData
                size: tile.size
                fg: tile.fg
                bottomReserve: tile.nameShown ? tileLabel.height + Kirigami.Units.smallSpacing * 2 : 0
                running: tile.metrics.liveRunning
                flipAnimation: tile.metrics.liveFlip
                clip: true
            }
        }
        Rectangle { // live badge (unread count…), on every size
            objectName: "liveBadge"
            visible: tile.badge >= 0 && !tile.isFolder
            anchors { top: parent.top; right: parent.right; margins: Math.max(2, Kirigami.Units.smallSpacing / 2) }
            height: Math.max(badgeText.implicitHeight, Kirigami.Units.gridUnit * 0.9)
            width: Math.max(height, badgeText.implicitWidth + Kirigami.Units.smallSpacing * 2)
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.45)
            z: 2
            Text {
                id: badgeText
                objectName: "liveBadgeText"
                anchors.centerIn: parent
                text: tile.badge > 99 ? "99+" : String(tile.badge)
                textFormat: Text.PlainText
                color: "white"
                font: tile.metrics.smallFont || Kirigami.Theme.smallFont
            }
        }
        Loader { // the app's progress (a download, a copy…), along the bottom edge
            active: !!tile.launcherBadge.progressVisible
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.max(3, Kirigami.Units.smallSpacing)
            z: 3
            sourceComponent: Rectangle {
                objectName: "launcherProgress"
                color: Qt.rgba(0, 0, 0, 0.35)
                bottomLeftRadius: tile.radius
                bottomRightRadius: tile.radius
                Rectangle {
                    objectName: "launcherProgressFill"
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: parent.width * Math.max(0, Math.min(1, tile.launcherBadge.progress || 0))
                    color: Kirigami.Theme.highlightColor
                    bottomLeftRadius: tile.radius
                }
            }
        }
        Kirigami.Icon {
            objectName: "tileIcon"
            visible: !tile.isFolder && !tile.live
            anchors.centerIn: parent
            anchors.verticalCenterOffset: tile.iconOffset
            width: tile.iconBox
            height: width
            source: tile.tileData.iconName || "application-x-executable"
            opacity: tile.tileData.installed ? 1 : 0.6
        }
        Rectangle { // overlay mode: soft band in the tile colour so the name reads over the icon
            objectName: "tileLabelBacking"
            visible: tile.metrics.labelOverlay && tile.metrics.labelBand && tile.nameShown && !imageLayer.visible && !tile.colourless
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: tileLabel.height + Kirigami.Units.smallSpacing * 3
            bottomLeftRadius: tile.radius
            bottomRightRadius: tile.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(tile.baseColor, 0) }
                GradientStop { position: 0.6; color: Qt.alpha(tile.baseColor, Math.min(1, tile.metrics.tileOpacity + 0.15)) }
            }
        }
        PC3.Label {
            id: tileLabel
            objectName: "tileLabel"
            visible: tile.nameShown
            // without the band, an outline keeps the name readable over the icon
            style: !tile.metrics.labelOverlay ? Text.Normal : tile.metrics.labelBand ? Text.Raised : Text.Outline
            styleColor: tile.hasImage || tile.darkBase ? Qt.rgba(0, 0, 0, 0.5) : Qt.rgba(1, 1, 1, 0.5)
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Kirigami.Units.smallSpacing * 1.5 }
            text: tile.isFolder ? (tile.tileData.name || (tile.metrics.showFolderCount ? i18ncp("@label folder tile", "%1 app", "%1 apps", tile.tileData.count) : ""))
                : tile.tileData.installed ? tile.tileData.name : i18nc("@info:status", "Not installed")
            color: tile.fg
            elide: Text.ElideRight
            font: tile.metrics.smallFont || Kirigami.Theme.smallFont
            textFormat: Text.PlainText
        }
    }

    // the folder name field, only while renaming (a text field is many items)
    Loader {
        z: 10
        active: tile.renaming
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Kirigami.Units.smallSpacing }
        sourceComponent: PC3.TextField {
            objectName: "folderNameField"
            placeholderText: i18nc("@info:placeholder", "Folder name")
            maximumLength: 120
            Accessible.name: i18nc("@label accessible", "Folder name")
            property bool hadFocus: false
            Component.onCompleted: { text = tile.tileData.name || ""; selectAll(); forceActiveFocus() }
            // handle Enter here so it never reaches the tile (which would open the folder)
            Keys.onReturnPressed: (event) => { event.accepted = true; tile.renameAccepted(text) }
            Keys.onEnterPressed: (event) => { event.accepted = true; tile.renameAccepted(text) }
            Keys.onEscapePressed: (event) => { tile.renameCancelled(); event.accepted = true }
            // clicking elsewhere saves, but only once the field really had focus
            onActiveFocusChanged: {
                if (activeFocus) hadFocus = true
                else if (hadFocus && tile.renaming) tile.renameAccepted(text)
            }
        }
    }

    HoverHandler { id: hover; cursorShape: dragHandler.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor }
    Component.onDestruction: if (dragHandler.active) tile.dragLost()
    DragHandler {
        id: dragHandler
        target: null
        enabled: tile.draggable
        acceptedButtons: Qt.LeftButton
        dragThreshold: Kirigami.Units.gridUnit / 2
        onActiveChanged: {
            if (active) {
                tile.dragStarted(tile.tileData, tile, centroid.pressPosition)
            } else {
                tile.dragFinished(centroid.scenePosition)
            }
        }
        onCentroidChanged: if (active) tile.dragMoved(centroid.scenePosition)
    }
    TapHandler {
        id: tap
        acceptedButtons: Qt.LeftButton
        onTapped: tile.activated(tile.tileData)
        onLongPressed: tile.contextMenuRequested(tile.tileData, tile, point.position.x, point.position.y)
    }
    // MouseArea (not a TapHandler) so the press is accepted here and the tile
    // area's background menu handler underneath never sees it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: (mouse) => tile.contextMenuRequested(tile.tileData, tile, mouse.x, mouse.y)
    }
    PC3.ToolTip.text: tileData.name
    PC3.ToolTip.visible: hover.hovered && size === "small"
    PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
    // Settings → Appearance → Tile keyboard focus: Theme. The theme's own focus frame (as its
    // flat buttons), made only for the focused tile: one per tile would slow every opening
    Loader {
        anchors.fill: parent
        z: 50
        active: tile.activeFocus && tile.metrics.themeFocus
        sourceComponent: KSvg.FrameSvgItem {
            objectName: "tileThemeFocus"
            imagePath: "widgets/button"
            prefix: ["toolbutton-focus", "focus"]
            anchors {
                fill: parent
                leftMargin: -margins.left; topMargin: -margins.top
                rightMargin: -margins.right; bottomMargin: -margins.bottom
            }
        }
    }
}
