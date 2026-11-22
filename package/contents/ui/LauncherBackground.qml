// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

// Tessera's own popup background (Settings → Appearance → Launcher background: Custom):
// solid, glass, matte, satin or clear; a colour, opacity, rounded corners, an optional
// picture and a soft shadow. Fills its parent; `shape` is the drawn area (inside the
// shadow margin).
Item {
    id: bg
    property string style: "solid"          // solid | glass | matte | satin | clear
    property color color: Kirigami.Theme.backgroundColor
    property real opacityLevel: 0.95        // 0.2 … 1 (glass: how milky)
    property int radius: 12
    property string image: ""                // absolute local path
    property bool shadow: true
    property int shadowSize: 16
    readonly property alias shape: panel
    // what text is drawn on, roughly: for picking a readable text colour
    readonly property color surfaceColor: {
        if (style === "clear") return Kirigami.Theme.backgroundColor
        const a = style === "glass" ? 0.35 + 0.45 * opacityLevel : opacityLevel
        const b = Kirigami.Theme.backgroundColor
        const mix = (x, y, t) => Qt.rgba(x.r + (y.r - x.r) * t, x.g + (y.g - x.g) * t, x.b + (y.b - x.b) * t, 1)
        const tinted = mix(b, color, a)
        return style === "glass" ? mix(tinted, Qt.rgba(1, 1, 1, 1), 0.04 + 0.12 * opacityLevel) : tinted
    }

    RectangularShadow {
        objectName: "launcherShadow"
        anchors.fill: panel
        visible: bg.shadow && bg.style !== "clear"
        radius: bg.radius
        blur: bg.shadowSize
        spread: 0
        offset.y: Math.round(bg.shadowSize / 4)
        color: Qt.rgba(0, 0, 0, 0.45)
    }

    Item {
        id: panel
        objectName: "launcherPanel"
        anchors.fill: parent
        anchors.margins: bg.shadow ? bg.shadowSize : 0

        Rectangle { // the colour
            objectName: "launcherFill"
            anchors.fill: parent
            radius: bg.radius
            visible: bg.style !== "clear"
            color: bg.style === "glass" ? Qt.alpha(bg.color, 0.35 + 0.45 * bg.opacityLevel)
                                        : Qt.alpha(bg.color, bg.opacityLevel)
        }
        Item { // optional picture, under a veil of the colour so text stays readable
            objectName: "launcherImage"
            anchors.fill: parent
            visible: picture.status === Image.Ready && bg.style !== "clear"
            layer.enabled: visible && bg.radius > 0
            layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            Image {
                id: picture
                anchors.fill: parent
                source: bg.image ? "file://" + bg.image : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: Math.ceil(width * Screen.devicePixelRatio)
                sourceSize.height: Math.ceil(height * Screen.devicePixelRatio)
                opacity: bg.opacityLevel
            }
            Rectangle { anchors.fill: parent; color: Qt.alpha(bg.color, 0.45) }
        }
        Rectangle { // glass: frost and a top sheen
            objectName: "launcherGlass"
            anchors.fill: parent
            radius: bg.radius
            visible: bg.style === "glass"
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.10 + 0.08 * bg.opacityLevel) }
                GradientStop { position: 0.3; color: Qt.rgba(1, 1, 1, 0.03 + 0.10 * bg.opacityLevel) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.02 + 0.10 * bg.opacityLevel) }
            }
        }
        Item { // matte grain
            objectName: "launcherGrain"
            anchors.fill: parent
            visible: bg.style === "matte"
            layer.enabled: visible && bg.radius > 0
            layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            Image { anchors.fill: parent; source: Qt.resolvedUrl("../images/grain.png"); fillMode: Image.Tile; smooth: false }
        }
        Shape { // satin sheen
            objectName: "launcherSatin"
            anchors.fill: parent
            visible: bg.style === "satin"
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    x1: 0; y1: 0
                    x2: panel.width; y2: panel.height
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.03) }
                    GradientStop { position: 0.3; color: Qt.rgba(1, 1, 1, 0.11) }
                    GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.03) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.10) }
                }
                PathRectangle { x: 0; y: 0; width: panel.width; height: panel.height; radius: bg.radius }
            }
        }
        Rectangle { // edge: thin and light (bright for glass)
            objectName: "launcherEdge"
            anchors.fill: parent
            radius: bg.radius
            color: "transparent"
            visible: bg.style !== "clear"
            border.width: 1
            border.color: bg.style === "glass" ? Qt.rgba(1, 1, 1, 0.35) : Qt.alpha(Kirigami.Theme.textColor, 0.12)
        }
        Rectangle { // mask shape for the picture and grain
            id: mask
            anchors.fill: parent
            radius: bg.radius
            visible: false
            layer.enabled: true
        }
    }
}
