// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

// The bar between an always-shown app list and the tiles: drag to resize the list (live),
// double-click for the standard width. `committed(width)` asks the caller to save it (0 = standard).
MouseArea {
    id: splitter
    property Metrics metrics
    signal committed(int width)
    readonly property bool active: pressed
    width: metrics ? metrics.splitterWidth : Kirigami.Units.smallSpacing * 2
    hoverEnabled: true
    cursorShape: Qt.SplitHCursor
    preventStealing: true
    Accessible.role: Accessible.Separator
    Accessible.name: i18nc("@info accessible", "Resize the app list")

    property real pressX: 0
    property int pressWidth: 0
    // in the layout's direction: dragging toward the tiles widens the list
    readonly property int direction: LayoutMirroring.enabled ? -1 : 1
    function clamp(w) { return Math.round(Math.max(metrics.minListWidth, Math.min(metrics.maxListWidth, w))) }
    onPressed: (mouse) => {
        pressX = mapToItem(null, mouse.x, 0).x
        pressWidth = metrics.listWidth - (metrics.appCategories ? metrics.categoryWidth : 0)
    }
    onPositionChanged: (mouse) => {
        if (!pressed) return
        metrics.listWidthSetting = clamp(pressWidth + direction * (mapToItem(null, mouse.x, 0).x - pressX))
    }
    onReleased: committed(metrics.listWidthSetting)
    onDoubleClicked: { metrics.listWidthSetting = 0; committed(0) }

    Rectangle {
        objectName: "splitterLine"
        anchors.horizontalCenter: parent.horizontalCenter
        width: splitter.pressed ? 3 : 1
        height: parent.height
        color: splitter.pressed || splitter.containsMouse ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
        opacity: splitter.pressed || splitter.containsMouse ? 0.8 : 0.12
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
    }
}
