// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.kirigami as Kirigami
import Tessera.Native

// Full-screen mode: the menu over the whole screen except the panels (a layer-shell surface
// anchored to every edge with exclusion zone 0 keeps clear of the panels' reserved space),
// over a dimmed, blurred desktop. Closes when it loses the focus, like the popup.
Window {
    id: win
    required property var controller       // FullScreenController
    visible: controller.expanded
    color: "transparent"
    title: "Tessera"
    LayerShell.Window.scope: "tessera-fullscreen"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: 0
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.activateOnShow: true

    // built the first time it opens, then kept (opens instantly afterwards)
    property bool built: false
    onVisibleChanged: {
        if (visible) {
            built = true
            blurPending = true
            requestActivate()
        }
        wasActive = false
    }
    property bool wasActive: false
    // blur needs the window's surface, which exists only once a frame is shown
    property bool blurPending: false
    onFrameSwapped: if (blurPending) { blurPending = false; Launcher.setWindowBlur(win, true) }
    onActiveChanged: {
        if (active) wasActive = true
        else if (wasActive) controller.windowDeactivated()
    }

    // checked when it opens (the effect can be switched on and off)
    property bool blurred: false
    onBlurPendingChanged: if (blurPending) blurred = Launcher.blurAvailable()
    Rectangle {   // the dimmed desktop; darker when KWin's blur effect is off
        anchors.fill: parent
        color: Qt.alpha(Kirigami.Theme.backgroundColor, win.blurred ? 0.7 : 0.92)
    }
    Loader {
        id: content
        anchors.fill: parent
        active: win.built
        Component.onCompleted: setSource("FullRepresentation.qml", { plasmoidItem: win.controller, fullScreen: true })
        onLoaded: item.forceActiveFocus()
    }
}
