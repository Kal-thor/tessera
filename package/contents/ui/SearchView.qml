// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras
import Tessera.Native

// KRunner results: apps, files, settings, calculator, … grouped by category.
FocusScope {
    id: view
    property Metrics metrics: Metrics {}
    property var resultsSource: results
    property var highlightOverride: null   // Settings → Appearance → Highlight colour
    property bool flatControls: false      // Settings → Appearance → Buttons and rows: Tessera
    property alias queryString: results.queryString
    property var tileModel: null
    signal requestClose()
    signal escapeToField()

    SearchResultMenu {
        id: resultMenu
        results: results
        tileModel: view.tileModel
        onDone: view.requestClose()
    }

    function runCurrent() {
        const row = list.currentIndex >= 0 ? list.currentIndex : 0
        if (list.count > 0 && results.runRow(row)) {
            view.requestClose()
        }
    }
    // accessible name of the result Enter would open (row 0 until the user moves)
    readonly property string topResult: list.count > 0 && list.currentItem ? (list.currentItem.Accessible.name || "") : ""
    function focusResults() {
        if (list.count > 0) {
            list.currentIndex = Math.min(list.count - 1, Math.max(0, list.currentIndex + 1))
            list.forceActiveFocus()
        }
    }

    SearchModel {
        id: results
        limit: 30
        onQueryStringChanged: list.currentIndex = 0
    }

    PC3.ScrollView {
        anchors.fill: parent
        ListView {
            id: list
            clip: true
            model: view.resultsSource
            currentIndex: 0
            highlightMoveDuration: 0
            keyNavigationEnabled: true
            Accessible.name: i18nc("@label accessible", "Search results")
            Accessible.role: Accessible.List

            Keys.onUpPressed: (event) => {
                if (currentIndex <= 0) view.escapeToField()
                else decrementCurrentIndex()
            }
            Keys.onMenuPressed: if (currentItem) resultMenu.openFor(currentIndex, currentItem, currentItem.width / 2, currentItem.height / 2)
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier) && currentItem) {
                    resultMenu.openFor(currentIndex, currentItem, currentItem.width / 2, currentItem.height / 2)
                    event.accepted = true
                }
            }
            Keys.onReturnPressed: view.runCurrent()
            Keys.onEnterPressed: view.runCurrent()

            section.property: "category"
            section.delegate: PlasmaExtras.Heading {
                required property string section
                level: 5
                text: section
                width: ListView.view.width
                leftPadding: Kirigami.Units.largeSpacing
                topPadding: Kirigami.Units.largeSpacing
                textFormat: Text.PlainText
            }

            delegate: PC3.ItemDelegate {
                id: item
                required property int index
                required property var model
                readonly property string label: model.display ?? ""
                readonly property var iconSource: model.decoration
                readonly property string subtext: model.subtext ?? ""
                width: ListView.view.width
                HighlightOverlay { control: item; colour: view.highlightOverride; flat: view.flatControls; parent: item }
                highlighted: ListView.isCurrentItem
                text: label
                Accessible.name: subtext ? i18nc("@info accessible result, subtitle", "%1, %2", label, subtext) : label
                readonly property var pinTarget: results.pinTargetAt(index)
                AppDragSource {
                    storageId: item.pinTarget.kind === "app" ? item.pinTarget.storageId : ""
                    url: item.pinTarget.kind === "url" ? item.pinTarget.url : ""
                    imageItem: resultIcon
                }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        id: resultIcon
                        objectName: "resultIcon"
                        Layout.preferredWidth: view.metrics.searchIconSize
                        Layout.preferredHeight: view.metrics.searchIconSize
                        source: item.iconSource
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        PC3.Label { objectName: "resultName"; font: view.metrics.launcherFont; Layout.fillWidth: true; text: item.label; elide: Text.ElideRight; textFormat: Text.PlainText }
                        PC3.Label {
                            Layout.fillWidth: true; visible: text.length > 0; text: item.subtext
                            elide: Text.ElideRight; opacity: 0.7; font: view.metrics.smallFont; textFormat: Text.PlainText
                        }
                    }
                }
                onClicked: { list.currentIndex = index; view.runCurrent() }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (eventPoint) => {
                        list.currentIndex = item.index
                        resultMenu.openFor(item.index, item, eventPoint.position.x, eventPoint.position.y)
                    }
                }
            }

            PlasmaExtras.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 4
                visible: list.count === 0 && !results.querying && view.queryString.length > 0
                iconName: "edit-find"
                text: i18nc("@info", "No results")
            }
        }
    }
}
