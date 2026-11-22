// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import Tessera.Native

// One app in the list (also used for Recently added / Most used).
PC3.ItemDelegate {
    id: row
    property Metrics metrics: Metrics {}
    font: metrics.launcherFont
    property string storageId
    property string name
    property string iconName
    property string subtitle               // generic name ("Web Browser")
    property string comment                // the app's description
    property bool showDescription: metrics.appDescriptions
    // like Kickoff: the comment, else the generic name
    readonly property string description: comment || subtitle
    property bool isNew: false
    // the count the app publishes for its launcher (unread mail, messages…)
    property var launcherBadge: metrics.showBadges && storageId !== "" ? (LauncherBadges.revision, LauncherBadges.badgeFor(storageId)) : ({})
    readonly property int badgeCount: launcherBadge.countVisible ? launcherBadge.count : 0
    property var highlightOverride: null   // Settings → Appearance → Highlight colour
    property bool flatControls: false      // Settings → Appearance → Buttons and rows: Tessera
    signal launch(string storageId)
    signal contextMenuRequested(string storageId, Item item, real x, real y)

    width: ListView.view ? ListView.view.width : implicitWidth
    text: name
    Accessible.name: {
        const n = isNew ? i18nc("@info:accessible app name, newly installed", "%1, new", name) : name
        return badgeCount > 0 ? i18nc("@info:accessible app name and its unread count", "%1, %2 new items", n, badgeCount) : n
    }
    Accessible.description: description
    highlighted: activeFocus || (ListView.view && ListView.isCurrentItem && ListView.view.activeFocus)
    hoverEnabled: true

    HighlightOverlay { objectName: "rowHighlight"; control: row; colour: row.highlightOverride; flat: row.flatControls; parent: row }

    AppDragSource {
        storageId: row.storageId
        imageItem: appIcon
    }

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            id: appIcon
            objectName: "appIcon"
            Layout.preferredWidth: row.metrics.appIconSize
            Layout.preferredHeight: row.metrics.appIconSize
            source: row.iconName || "application-x-executable"
            animated: false
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PC3.Label {
                Layout.fillWidth: true
                objectName: "appName"
                font: row.metrics.launcherFont
                text: row.name
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            PC3.Label {
                Layout.fillWidth: true
                objectName: "appDescription"
                visible: row.showDescription && text !== ""
                font: row.metrics.smallFont
                opacity: 0.7
                text: row.description
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
            }
        }
        PC3.Label {
            objectName: "appBadge"
            visible: row.badgeCount > 0
            text: row.badgeCount > 99 ? "99+" : String(row.badgeCount)
            textFormat: Text.PlainText
            font: row.metrics.smallFont
            color: Kirigami.Theme.highlightedTextColor
            leftPadding: Kirigami.Units.smallSpacing * 1.5
            rightPadding: leftPadding
            background: Rectangle {
                radius: height / 2
                color: Kirigami.Theme.highlightColor
            }
        }
        PC3.Label {
            visible: row.isNew
            text: i18nc("@info:status newly installed app", "New")
            color: Kirigami.Theme.highlightColor
            font: row.metrics.smallFont
        }
    }
    onClicked: row.launch(row.storageId)
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (eventPoint) => row.contextMenuRequested(row.storageId, row, eventPoint.position.x, eventPoint.position.y)
    }
    Keys.onMenuPressed: row.contextMenuRequested(row.storageId, row, row.width / 2, row.height / 2)
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
            row.contextMenuRequested(row.storageId, row, row.width / 2, row.height / 2)
            event.accepted = true
        }
    }
    Keys.onReturnPressed: row.launch(row.storageId)
    Keys.onEnterPressed: row.launch(row.storageId)
}
