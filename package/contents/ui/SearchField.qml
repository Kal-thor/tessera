// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

PlasmaExtras.SearchField {
    id: field
    readonly property bool active: text.length > 0
    // look (Settings → Appearance): corner radius (-1 = theme) and colour (null = theme)
    property int cornerRadius: -1
    property var fillColor: null
    property var highlightOverride: null
    readonly property bool customLook: cornerRadius >= 0 || fillColor !== null || highlightOverride !== null
    Binding { target: field.background; property: "opacity"; value: field.customLook ? 0 : 1; when: field.background !== null }
    Rectangle {
        objectName: "searchBackground"
        z: -1
        anchors.fill: parent
        visible: field.customLook
        radius: field.cornerRadius >= 0 ? Math.min(field.cornerRadius, height / 2) : Kirigami.Units.cornerRadius
        color: field.fillColor || Kirigami.Theme.backgroundColor
        border.width: field.activeFocus ? 2 : 1
        border.color: field.activeFocus ? (field.highlightOverride || Kirigami.Theme.highlightColor) : Qt.alpha(Kirigami.Theme.textColor, 0.25)
    }
    signal moveDown()
    // Ctrl+Z / redo with nothing of its own to undo: the layout's (the box often has the focus
    // right after a tile was dragged)
    signal undoOutside()
    signal redoOutside()

    placeholderText: i18nc("@info:placeholder", "Type to search")
    Accessible.name: i18nc("@label:textbox", "Search apps, files and settings")
    // The first result is pre-selected while typing (Enter opens it, Down moves to the
    // next one), so a screen reader needs to hear what it is.
    property string topResult: ""
    Accessible.description: topResult
        ? i18nc("@info accessible %1 is a search result", "Top result: %1. Press Enter to open, Down for more", topResult) : ""

    function begin(initial) {
        // Set text first: in "list hidden" mode that makes the field visible,
        // and an invisible item can't take focus.
        text = text + initial
        cursorPosition = text.length
        forceActiveFocus()
    }

    Keys.onDownPressed: (event) => { field.moveDown(); event.accepted = true }
    Keys.onPressed: (event) => {
        const redoKey = event.matches(StandardKey.Redo) || (event.key === Qt.Key_Y && event.modifiers === Qt.ControlModifier)
        if (event.matches(StandardKey.Undo) && !field.canUndo) { field.undoOutside(); event.accepted = true }
        else if (redoKey && !field.canRedo) { field.redoOutside(); event.accepted = true }
    }
    Keys.onEscapePressed: (event) => {
        if (text.length) { clear(); event.accepted = true } else { event.accepted = false }
    }
}
