// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

// The panel button's layout: the icon (a square the panel's thickness) and, on horizontal
// panels, an optional label beside it (Settings → General → Panel button label).
Item {
    id: panelLabel
    property string text: ""
    property bool horizontal: true
    // the icon goes in here
    default property alias iconData: iconBox.data
    readonly property string shownText: String(text).replace(/[\u0000-\u001f\u007f]/g, "").trim().slice(0, 30)
    readonly property bool shown: horizontal && shownText.length > 0
    readonly property real iconExtent: horizontal ? height : width
    readonly property real wantedWidth: shown ? iconExtent + Kirigami.Units.smallSpacing + label.implicitWidth + Kirigami.Units.smallSpacing
                                              : iconExtent

    Item {
        id: iconBox
        width: panelLabel.iconExtent
        height: panelLabel.horizontal ? panelLabel.height : panelLabel.iconExtent
    }
    PC3.Label {
        id: label
        objectName: "panelLabelText"
        visible: panelLabel.shown
        x: panelLabel.iconExtent + Kirigami.Units.smallSpacing
        anchors.verticalCenter: parent.verticalCenter
        text: panelLabel.shownText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        width: Math.max(0, panelLabel.width - x)
    }
}
