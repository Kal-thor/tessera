// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// Grab strips along the free edges of what Tessera draws, for resizing the menu. Plasma's own
// resize handles sit on the window's outer border, which Tessera's background doesn't draw (and
// which is far from the visible edge while the column is slid shut); the drag itself is still the
// compositor's resize, so it behaves as before.
Item {
    id: edges
    // Qt.TopEdge | Qt.RightEdge …: the edges away from the panel and the screen side
    property int active: Qt.TopEdge | Qt.RightEdge
    property int grip: 6
    // replaceable in tests
    property var startResize: (e) => edges.Window.window && edges.Window.window.startSystemResize(e)

    // which edges are free, for a popup opened from `location` (PlasmaCore.Types: 3 Top,
    // 4 Bottom, 5 Left, 6 Right), whose centre is on the `startSide` half of the screen
    function edgesFor(location, startSide) {
        switch (location) {
        case 3: return Qt.BottomEdge | (startSide ? Qt.RightEdge : Qt.LeftEdge)
        case 5: return Qt.RightEdge | (startSide ? Qt.BottomEdge : Qt.TopEdge)
        case 6: return Qt.LeftEdge | (startSide ? Qt.BottomEdge : Qt.TopEdge)
        default: return Qt.TopEdge | (startSide ? Qt.RightEdge : Qt.LeftEdge)
        }
    }
    signal resizeStarted()
    function press(e) {
        if ((e & active) !== e) return
        resizeStarted()
        startResize(e)
    }

    component Grip: MouseArea {
        property int edge
        visible: (parent.active & edge) === edge
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: edge === (Qt.TopEdge | Qt.LeftEdge) || edge === (Qt.BottomEdge | Qt.RightEdge) ? Qt.SizeFDiagCursor
            : edge === (Qt.TopEdge | Qt.RightEdge) || edge === (Qt.BottomEdge | Qt.LeftEdge) ? Qt.SizeBDiagCursor
            : (edge & (Qt.LeftEdge | Qt.RightEdge)) ? Qt.SizeHorCursor : Qt.SizeVerCursor
        onPressed: parent.press(edge)
    }
    Grip { objectName: "gripTop"; edge: Qt.TopEdge; anchors { top: parent.top; left: parent.left; right: parent.right } height: edges.grip }
    Grip { objectName: "gripBottom"; edge: Qt.BottomEdge; anchors { bottom: parent.bottom; left: parent.left; right: parent.right } height: edges.grip }
    Grip { objectName: "gripLeft"; edge: Qt.LeftEdge; anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: edges.grip }
    Grip { objectName: "gripRight"; edge: Qt.RightEdge; anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: edges.grip }
    // corners last: on top of the strips
    Grip { objectName: "gripTopRight"; edge: Qt.TopEdge | Qt.RightEdge; anchors { top: parent.top; right: parent.right } width: edges.grip * 2; height: edges.grip * 2 }
    Grip { objectName: "gripTopLeft"; edge: Qt.TopEdge | Qt.LeftEdge; anchors { top: parent.top; left: parent.left } width: edges.grip * 2; height: edges.grip * 2 }
    Grip { objectName: "gripBottomRight"; edge: Qt.BottomEdge | Qt.RightEdge; anchors { bottom: parent.bottom; right: parent.right } width: edges.grip * 2; height: edges.grip * 2 }
    Grip { objectName: "gripBottomLeft"; edge: Qt.BottomEdge | Qt.LeftEdge; anchors { bottom: parent.bottom; left: parent.left } width: edges.grip * 2; height: edges.grip * 2 }
}
