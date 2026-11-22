// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

// Shows an IconChoices source. Generated (data:) SVGs go through a plain Image: inside
// plasmashell Kirigami.Icon resolves sources through the icon theme and can't load them.
Item {
    id: icon
    property string source
    property bool isMask: false
    property color color: Kirigami.Theme.textColor
    property bool active: false
    readonly property bool generated: source.indexOf("data:") === 0
    Image {
        objectName: "generatedIcon"
        anchors.fill: parent
        visible: icon.generated
        source: icon.generated ? icon.source : ""
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: icon.active ? 1 : 0.92
    }
    Kirigami.Icon {
        objectName: "themeIcon"
        anchors.fill: parent
        visible: !icon.generated
        source: icon.generated ? "" : icon.source
        isMask: icon.isMask
        color: icon.color
        active: icon.active
    }
}
