// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras
import Tessera.Native

FocusScope {
    id: appList
    property Metrics metrics: Metrics {}
    property bool showRecentlyAdded: true
    property bool showMostUsed: true
    property bool alphabetShown: false
    // Kickoff-style categories: "" = All applications, else a menu category id
    property string category: ""
    readonly property bool categoriesShown: metrics.appCategories
    onCategoriesShownChanged: category = ""
    signal launch(string storageId)
    signal requestClose()
    property var tileModel: null
    property var highlightOverride: null
    property bool flatControls: false      // Settings → Appearance → Buttons and rows: Tessera

    AppContextMenu {
        id: appMenu
        tileModel: appList.tileModel
        recentLimit: appList.metrics.recentFilesCount
        onDone: appList.requestClose()
    }
    function showMenu(id, item, x, y) { appMenu.openFor(id, item, x, y) }

    function reset() {
        alphabetShown = false
        category = ""
        list.currentIndex = -1
        list.positionViewAtBeginning()
        list.pinTop = true
        list.pinning = true
        list.contentY = list.originY   // include the Recently added / Most used header
        list.pinning = false
    }
    function jumpTo(section) {
        category = ""
        const idx = AppsModel.indexOfSection(section)
        // Stop header anchoring before positioning: virtualized delegates change
        // originY during the jump, and pinTop would otherwise reset the scroll.
        list.pinTop = false
        alphabetShown = false
        if (idx >= 0) {
            list.currentIndex = idx
            list.positionViewAtIndex(idx, ListView.Beginning)
        }
        list.forceActiveFocus()
    }

    // Settings → General: how many most used apps (1–15)
    property int mostUsedCount: 6
    readonly property alias mostUsedModel: mostUsed
    MostUsedModel { id: mostUsed; limit: appList.showMostUsed ? Math.max(1, Math.min(15, appList.mostUsedCount)) : 0 }

    // ---- categories, like Kickoff: a column of categories beside the apps ----
    component CategoryItem: PC3.ItemDelegate {
        property string categoryId
        objectName: "categoryItem"
        font: appList.metrics.launcherFont
        checkable: true
        checked: appList.category === categoryId
        highlighted: checked || activeFocus
        onClicked: { appList.category = categoryId; appList.alphabetShown = false }
        Keys.onRightPressed: (appList.category === "" ? list : categoryApps).forceActiveFocus()
        HighlightOverlay { control: parent; colour: appList.highlightOverride; flat: appList.flatControls; parent: parent }
    }
    Item {
        id: categoryColumn
        objectName: "categoryColumn"
        visible: appList.categoriesShown
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: visible ? appList.metrics.categoryWidth : 0
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            CategoryItem {
                id: allCategories
                Layout.fillWidth: true
                categoryId: ""
                text: i18nc("@item:inlistbox app category", "All applications")
                icon.name: "view-list-icons"
                KeyNavigation.down: categoryView
            }
            Rectangle { // a separator under All applications, as in Kickoff
                objectName: "categorySeparator"
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.bottomMargin: Kirigami.Units.smallSpacing
                implicitHeight: 1
                color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
            }
            PC3.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ListView {
                    id: categoryView
                    clip: true
                    keyNavigationEnabled: true
                    model: AppsModel.categories
                    delegate: CategoryItem {
                        required property var modelData
                        width: ListView.view.width
                        categoryId: modelData.id
                        text: modelData.name
                        icon.name: modelData.icon || "applications-other"
                    }
                    Keys.onUpPressed: (event) => { if (currentIndex <= 0) allCategories.forceActiveFocus(); else event.accepted = false }
                }
            }
        }
    }
    Rectangle {
        visible: appList.categoriesShown
        anchors { left: categoryColumn.right; top: parent.top; bottom: parent.bottom }
        width: 1
        color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
    }
    PC3.ScrollView {
        id: categoryScroll
        anchors { fill: parent; leftMargin: categoryColumn.width + (appList.categoriesShown ? 1 : 0) }
        visible: appList.categoriesShown && appList.category !== ""
        ListView {
            id: categoryApps
            objectName: "categoryApps"
            clip: true
            keyNavigationEnabled: true
            highlightMoveDuration: 0
            currentIndex: -1
            model: appList.category ? AppsModel.appsIn(appList.category) : []
            delegate: AppRow {
                required property var modelData
                required property int index
                objectName: "categoryAppRow"
                metrics: appList.metrics
                highlightOverride: appList.highlightOverride
                flatControls: appList.flatControls
                storageId: modelData.storageId
                name: modelData.name
                iconName: modelData.iconName
                isNew: modelData.isNew
                subtitle: modelData.genericName
                comment: modelData.comment
                onLaunch: (id) => appList.launch(id)
                onContextMenuRequested: (id, item, x, y) => appList.showMenu(id, item, x, y)
                onActiveFocusChanged: if (activeFocus) categoryApps.currentIndex = index
                Keys.onLeftPressed: categoryView.forceActiveFocus()
            }
        }
    }

    PC3.ScrollView {
        id: scroll
        anchors { fill: parent; leftMargin: categoryColumn.width + (appList.categoriesShown ? 1 : 0) }
        visible: !appList.alphabetShown && !(appList.categoriesShown && appList.category !== "")
        focus: !appList.alphabetShown

        ListView {
            id: list
            focus: true
            clip: true
            model: AppsModel
            keyNavigationEnabled: true
            highlightMoveDuration: 0
            currentIndex: -1
            reuseItems: true
            // Keep the header (Recently added / Most used) visible while it
            // loads asynchronously, until the user scrolls or navigates.
            property bool pinTop: true
            property bool pinning: false
            onOriginYChanged: if (pinTop) { pinning = true; contentY = originY; pinning = false }
            onMovementStarted: pinTop = false
            // wheel and trackpad scrolling move contentY without a "movement": any change we
            // didn't make ourselves means the user scrolled, so stop pinning the header
            onContentYChanged: if (pinTop && !pinning && Math.abs(contentY - originY) > 1) pinTop = false
            onCurrentIndexChanged: if (currentIndex >= 0) pinTop = false
            Accessible.name: i18nc("@label accessible", "All apps")
            Accessible.role: Accessible.List

            // Down from the very top starts at "Recently added" / "Most used", not at "A".
            Keys.onDownPressed: (event) => {
                if (currentIndex < 0 && headerItem && headerItem.firstItem) {
                    headerItem.firstItem.forceActiveFocus()
                } else {
                    incrementCurrentIndex()
                }
            }
            Keys.onUpPressed: (event) => {
                if (currentIndex <= 0 && headerItem && headerItem.lastItem) {
                    currentIndex = -1
                    headerItem.lastItem.forceActiveFocus()
                } else {
                    decrementCurrentIndex()
                }
            }

            header: ColumnLayout {
                id: headerCol
                width: list.width
                spacing: 0
                // Up/Down through "Recently added" then "Most used", then into the A–Z list
                function rows() {
                    const out = []
                    for (let i = 0; i < recentRepeater.count; ++i) out.push(recentRepeater.itemAt(i))
                    for (let i = 0; i < mostUsedRepeater.count; ++i) out.push(mostUsedRepeater.itemAt(i))
                    return out.filter(r => r)
                }
                function step(row, delta) {
                    const r = rows()
                    const i = r.indexOf(row) + delta
                    if (i >= r.length) { list.currentIndex = 0; list.forceActiveFocus() }
                    else if (i >= 0) r[i].forceActiveFocus()
                }
                property Item firstItem: recentRepeater.count ? recentRepeater.itemAt(0)
                                    : mostUsedRepeater.count ? mostUsedRepeater.itemAt(0) : null
                property Item lastItem: mostUsedRepeater.count ? mostUsedRepeater.itemAt(mostUsedRepeater.count - 1)
                                    : recentRepeater.count ? recentRepeater.itemAt(recentRepeater.count - 1) : null

                PlasmaExtras.Heading {
                    visible: appList.showRecentlyAdded && recentRepeater.count > 0
                    level: 5
                    text: i18nc("@title:group", "Recently added")
                    Layout.margins: Kirigami.Units.smallSpacing
                }
                Repeater {
                    id: recentRepeater
                    model: appList.showRecentlyAdded ? AppsModel.recentlyAdded : []
                    AppRow {
                        Layout.fillWidth: true
                        required property var modelData
                        storageId: modelData.storageId; name: modelData.name; iconName: modelData.iconName
                        subtitle: modelData.genericName || ""; comment: modelData.comment || ""
                        metrics: appList.metrics
                        highlightOverride: appList.highlightOverride
                        flatControls: appList.flatControls
                        onLaunch: (id) => appList.launch(id)
                        onContextMenuRequested: (id, item, x, y) => appList.showMenu(id, item, x, y)
                        Keys.onDownPressed: headerCol.step(this, 1)
                        Keys.onUpPressed: headerCol.step(this, -1)
                    }
                }
                PlasmaExtras.Heading {
                    visible: mostUsedRepeater.count > 0
                    level: 5
                    text: i18nc("@title:group", "Most used")
                    Layout.margins: Kirigami.Units.smallSpacing
                }
                Repeater {
                    id: mostUsedRepeater
                    model: mostUsed.items
                    AppRow {
                        Layout.fillWidth: true
                        required property var modelData
                        required property int index
                        storageId: modelData.storageId; name: modelData.name; iconName: modelData.iconName
                        subtitle: modelData.genericName || ""; comment: modelData.comment || ""
                        metrics: appList.metrics
                        highlightOverride: appList.highlightOverride
                        flatControls: appList.flatControls
                        onLaunch: (id) => appList.launch(id)
                        onContextMenuRequested: (id, item, x, y) => appList.showMenu(id, item, x, y)
                        Keys.onDownPressed: headerCol.step(this, 1)
                        Keys.onUpPressed: headerCol.step(this, -1)
                    }
                }
                Item { implicitHeight: Kirigami.Units.smallSpacing }
                // without letter headings nothing marks where the A–Z list starts: a thin line
                Rectangle {
                    objectName: "listStartSeparator"
                    visible: appList.metrics.appSections === "none" && headerCol.firstItem !== null
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                    Layout.rightMargin: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.largeSpacing
                    implicitHeight: 1
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.2)
                }
            }

            // letter headings: Start-menu style (a letter button), Kickoff style (a small letter
            // with a line after it), or none; a letter opens the alphabet either way
            section.property: appList.metrics.appSections === "none" ? "" : "section"
            section.criteria: ViewSection.FullString
            section.delegate: Loader {
                id: sectionLoader
                required property string section
                width: ListView.view.width
                sourceComponent: appList.metrics.appSections === "kickoff" ? kickoffSection : startSection
            }

            delegate: AppRow {
                required property var model
                required property int index
                storageId: model.storageId
                metrics: appList.metrics
                        highlightOverride: appList.highlightOverride
                        flatControls: appList.flatControls
                name: model.name
                iconName: model.iconName
                isNew: model.isNew
                subtitle: model.genericName
                comment: model.comment
                onLaunch: (id) => appList.launch(id)
                        onContextMenuRequested: (id, item, x, y) => appList.showMenu(id, item, x, y)
                onActiveFocusChanged: if (activeFocus) list.currentIndex = index
            }

            PlasmaExtras.PlaceholderMessage {
                anchors.centerIn: parent
                visible: list.count === 0
                text: AppsModel.loading ? i18nc("@info", "Loading apps…") : i18nc("@info", "No apps found")
            }
        }
    }

    Component {
        id: startSection
        PC3.ItemDelegate {
            id: ss
            objectName: "startSection"
            readonly property string section: parent ? parent.section : ""
            width: parent ? parent.width : 0
            text: section
            font.bold: true
            Accessible.name: i18nc("@action:button accessible", "%1, show alphabet", section)
            onClicked: appList.alphabetShown = true
            HighlightOverlay { control: ss; colour: appList.highlightOverride; flat: appList.flatControls; parent: ss }
        }
    }
    Component {
        id: kickoffSection
        PC3.ItemDelegate {
            id: kh
            objectName: "kickoffSection"
            readonly property string section: parent ? parent.section : ""
            width: parent ? parent.width : 0
            Accessible.name: i18nc("@action:button accessible", "%1, show alphabet", section)
            background: Item {}
            contentItem: RowLayout {
                spacing: Kirigami.Units.smallSpacing
                PC3.Label {
                    text: kh.section
                    font: appList.metrics.smallFont
                    opacity: kh.hovered ? 1 : 0.75
                    textFormat: Text.PlainText
                }
                Rectangle {
                    objectName: "sectionLine"
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    height: 1
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.2)
                }
            }
            onClicked: appList.alphabetShown = true
        }
    }

    AlphabetGrid {
        metrics: appList.metrics
        anchors { fill: parent; leftMargin: categoryColumn.width + (appList.categoriesShown ? 1 : 0) }
        visible: appList.alphabetShown
        focus: appList.alphabetShown
        available: AppsModel.sections
        onPicked: (letter) => appList.jumpTo(letter)
        onDismissed: { appList.alphabetShown = false; list.forceActiveFocus() }
    }
    onAlphabetShownChanged: if (!alphabetShown) list.forceActiveFocus()
}
