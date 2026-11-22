// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3

// Jump grid shown when a letter header is clicked.
FocusScope {
    id: grid
    property Metrics metrics: Metrics {}
    property var available: []
    signal picked(string letter)
    signal dismissed()

    readonly property var letters: ["&", "#"].concat("ABCDEFGHIJKLMNOPQRSTUVWXYZ".split(""))

    onVisibleChanged: if (visible) {
        const first = letters.findIndex(l => available.indexOf(l) >= 0)
        view.currentIndex = Math.max(0, first)
        view.forceActiveFocus()
    }

    GridView {
        id: view
        anchors.centerIn: parent
        readonly property int cols: 4
        width: Math.min(parent.width, cellWidth * cols)
        height: Math.min(parent.height, cellHeight * Math.ceil(count / cols))
        cellWidth: Math.floor(grid.width / cols)
        cellHeight: Math.min(cellWidth, Kirigami.Units.gridUnit * 3)
        model: grid.letters
        focus: true
        keyNavigationEnabled: true
        interactive: false
        Accessible.name: i18nc("@label accessible", "Jump to letter")
        Accessible.role: Accessible.Table

        delegate: PC3.ToolButton {
            required property string modelData
            required property int index
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight
            text: modelData
            font.family: grid.metrics.launcherFont.family
            font.pointSize: grid.metrics.launcherFont.pointSize * 1.6
            enabled: grid.available.indexOf(modelData) >= 0
            highlighted: GridView.isCurrentItem && view.activeFocus
            Accessible.name: enabled ? modelData : i18nc("@info accessible", "%1, no apps", modelData)
            onClicked: grid.picked(modelData)
        }
        Keys.onReturnPressed: if (grid.available.indexOf(grid.letters[currentIndex]) >= 0) grid.picked(grid.letters[currentIndex])
        Keys.onEnterPressed: if (grid.available.indexOf(grid.letters[currentIndex]) >= 0) grid.picked(grid.letters[currentIndex])
        Keys.onEscapePressed: grid.dismissed()
    }
}
