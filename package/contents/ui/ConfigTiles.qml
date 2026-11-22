// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import Tessera.Native
import QtQuick.Dialogs as QtDialogs

KCM.SimpleKCM {
    property alias cfg_tileScale: scaleSlider.value
    property alias cfg_tileOpacity: opacitySlider.value
    property string cfg_tileStyle
    property string cfg_tileColor: "clear"
    property int cfg_glassClarity
    property string cfg_pinLabel
    property alias cfg_liveFlip: flipBox.checked
    property alias cfg_dragGhost: dragGhostBox.checked
    property string cfg_weatherName
    property real cfg_weatherLatitude
    property real cfg_weatherLongitude
    property string cfg_weatherUnits
    property string cfg_calendarBackend
    property var cfg_calendarSources: []
    property string cfg_tileCorners
    property alias cfg_tileLabelOverlay: overlayBox.checked
    property alias cfg_tileLabelBand: bandBox.checked
    property alias cfg_folderShowCount: countBox.checked
    property string cfg_folderOpenMode
    property alias cfg_nestedFolders: nestedBox.checked

    function addSource() {
        const s = sourceField.text.trim()
        if (s === "") return
        if (LiveTiles.calendarSourceName(s) === "") { sourceError.visible = true; return }
        if (cfg_calendarSources.indexOf(s) < 0) cfg_calendarSources = cfg_calendarSources.concat([s])
        sourceField.text = ""
    }
    QtDialogs.FileDialog {
        id: icsDialog
        title: i18nc("@title:window", "Choose a calendar file")
        nameFilters: [i18nc("@item:inlistbox file type", "Calendar files (*.ics *.ical *.ifb)")]
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
            sourceField.text = path
            addSource()
        }
    }

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18nc("@label:slider", "Tile size:")
            QQC2.Slider {
                id: scaleSlider
                from: 70; to: 150; stepSize: 5
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                Accessible.name: i18nc("@label accessible", "Tile size")
            }
            QQC2.Label {
                text: i18nc("@label percentage", "%1%", scaleSlider.value)
                Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
            }
            QQC2.Button {
                icon.name: "edit-undo"
                text: i18nc("@action:button", "Reset")
                display: QQC2.AbstractButton.IconOnly
                enabled: scaleSlider.value !== 100
                QQC2.ToolTip.text: i18nc("@info:tooltip", "Back to 100%")
                QQC2.ToolTip.visible: hovered
                onClicked: scaleSlider.value = 100
            }
        }
        QQC2.Label {
            text: i18nc("@info", "Makes every tile, folder and group bigger or smaller. The menu keeps the same number of tile columns.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label:listbox", "Default tile colour:")
            QQC2.ComboBox {
                id: tileColorBox
                objectName: "tileColorBox"
                textRole: "text"
                valueRole: "value"
                model: [
                    { value: "clear", text: i18nc("@item:inlistbox tile colour", "Clear") },
                    { value: "clearmatte", text: i18nc("@item:inlistbox tile colour", "Clear matte") },
                    { value: "accent", text: i18nc("@item:inlistbox tile colour", "Accent colour") },
                    { value: "none", text: i18nc("@item:inlistbox tile colour", "None (no background)") },
                    { value: "custom", text: i18nc("@item:inlistbox tile colour", "Custom…") }
                ]
                currentIndex: /^#[0-9a-fA-F]{6}$/.test(cfg_tileColor) ? 4 : Math.max(0, indexOfValue(cfg_tileColor))
                onActivated: (index) => {
                    if (model[index].value === "custom") tileColorDialog.open()
                    else cfg_tileColor = model[index].value
                }
            }
            Rectangle {
                objectName: "tileColorSwatch"
                visible: /^#[0-9a-fA-F]{6}$/.test(cfg_tileColor)
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                radius: 3
                color: visible ? cfg_tileColor : "transparent"
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.4)
            }
        }
        QQC2.Label {
            text: i18nc("@info", "For tiles without a colour of their own. Right-click a tile to give it one.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
        }
        QQC2.ComboBox {
            objectName: "tileStyleBox"
            Kirigami.FormData.label: i18nc("@label:listbox", "Tile style:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "solid", text: i18nc("@item:inlistbox tile style", "Solid") },
                { value: "glass", text: i18nc("@item:inlistbox tile style", "Glass") },
                { value: "matte", text: i18nc("@item:inlistbox tile style", "Matte") },
                { value: "satin", text: i18nc("@item:inlistbox tile style", "Satin") }
            ]
            currentIndex: Math.max(0, indexOfValue(cfg_tileStyle))
            onActivated: (index) => cfg_tileStyle = model[index].value
        }
        QQC2.Label {
            text: i18nc("@info", "Right-click a tile to give it its own style.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
        }
        RowLayout {
            objectName: "glassClarityRow"
            Kirigami.FormData.label: i18nc("@label:slider", "Glass:")
            QQC2.Label { text: i18nc("@label:slider glass end", "Clear") }
            QQC2.Slider {
                objectName: "glassClaritySlider"
                from: 0; to: 100; stepSize: 5
                value: cfg_glassClarity
                onMoved: cfg_glassClarity = value
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                Accessible.name: i18nc("@label accessible", "Glass clarity, from clear to frosted")
            }
            QQC2.Label { text: i18nc("@label:slider glass end", "Frosted") }
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label:slider", "Tile background opacity:")
            QQC2.Slider {
                id: opacitySlider
                from: 20; to: 100; stepSize: 5
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                Accessible.name: i18nc("@label accessible", "Tile background opacity")
            }
            QQC2.Label {
                text: i18nc("@label percentage", "%1%", opacitySlider.value)
                Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
            }
        }
        QQC2.Label {
            text: i18nc("@info", "Only the tile colour or picture becomes see-through. Icons and names stay solid.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label:listbox", "Tile corners:")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18nc("@item:inlistbox tile corners", "Square"), value: "square" },
                { text: i18nc("@item:inlistbox tile corners", "Slightly rounded"), value: "small" },
                { text: i18nc("@item:inlistbox tile corners", "Rounded"), value: "medium" },
                { text: i18nc("@item:inlistbox tile corners", "Very rounded"), value: "large" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(cfg_tileCorners))
            onActivated: cfg_tileCorners = currentValue
        }
        QQC2.CheckBox {
            id: overlayBox
            Kirigami.FormData.label: i18nc("@label", "App names:")
            text: i18nc("@option:check", "Show the name over the icon (larger icons)")
        }
        QQC2.CheckBox {
            id: bandBox
            enabled: overlayBox.checked
            text: i18nc("@option:check", "Shade behind the name")
            leftPadding: Kirigami.Units.gridUnit
        }
        QQC2.CheckBox {
            id: dragGhostBox
            objectName: "dragGhostBox"
            Kirigami.FormData.label: i18nc("@label", "Moving tiles:")
            text: i18nc("@option:check", "Show a faded copy where the tile came from")
        }
        QQC2.CheckBox {
            id: flipBox
            Kirigami.FormData.label: i18nc("@label", "Live tiles:")
            text: i18nc("@option:check", "Flip between updates")
        }
        QQC2.Label {
            text: i18nc("@info", "Turned off, live tiles fade instead. With Plasma's animation speed set to Instant they switch without animation.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        // ---- weather tile ----
        PlaceSearch {
            id: places
            property bool searched: false     // a search has finished at least once
            onResultsChanged: searched = true
        }
        QQC2.Label {
            objectName: "weatherPlaceLabel"
            Kirigami.FormData.label: i18nc("@label", "Weather place:")
            text: cfg_weatherName ? cfg_weatherName : i18nc("@info", "Not set")
            font.bold: cfg_weatherName !== ""
        }
        ColumnLayout {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            spacing: Kirigami.Units.smallSpacing
            Kirigami.SearchField {
                id: placeField
                objectName: "weatherSearch"
                Layout.fillWidth: true
                placeholderText: i18nc("@info:placeholder", "Search for a city…")
                delaySearch: true                 // searches as you type
                onAccepted: places.search(text)
                // The settings dialog takes Return as "OK": keep it here (search now)
                Keys.onReturnPressed: (event) => { places.search(text); event.accepted = true }
                Keys.onEnterPressed: (event) => { places.search(text); event.accepted = true }
            }
            QQC2.BusyIndicator {
                visible: places.busy
                running: visible
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.5
            }
            QQC2.Label {
                visible: places.error !== ""
                text: i18nc("@info", "Couldn't search: %1", places.error)
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.Label {
                objectName: "noPlaces"
                visible: places.searched && !places.busy && places.error === "" && placeField.text.length >= 2 && places.results.length === 0
                text: i18nc("@info", "No places found")
                opacity: 0.7
            }
            Repeater {
                model: places.results
                QQC2.ItemDelegate {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData.label
                    onClicked: {
                        cfg_weatherName = modelData.name
                        cfg_weatherLatitude = modelData.latitude
                        cfg_weatherLongitude = modelData.longitude
                        placeField.text = ""
                        places.search("")
                    }
                }
            }
            QQC2.Label {
                text: i18nc("@info", "Weather comes from Open-Meteo (open-meteo.com). Only the place's coordinates are sent; searching sends what you type.")
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                font: Kirigami.Theme.smallFont
                opacity: 0.8
            }
        }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label:listbox", "Temperature:")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18nc("@item:inlistbox temperature units", "From the region settings"), value: "auto" },
                { text: i18nc("@item:inlistbox temperature units", "Celsius"), value: "metric" },
                { text: i18nc("@item:inlistbox temperature units", "Fahrenheit"), value: "imperial" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(cfg_weatherUnits))
            onActivated: cfg_weatherUnits = currentValue
        }
        Item { Kirigami.FormData.isSection: true }
        // ---- calendar tile ----
        QQC2.RadioButton {
            id: calendarIcs
            Kirigami.FormData.label: i18nc("@label", "Calendar:")
            text: i18nc("@option:radio calendar source", "Calendar links and files")
            checked: cfg_calendarBackend !== "akonadi" || !LiveTiles.akonadiAvailable
            onToggled: if (checked) cfg_calendarBackend = "ics"
        }
        ColumnLayout {
            visible: calendarIcs.checked
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: cfg_calendarSources
                RowLayout {
                    required property string modelData
                    required property int index
                    Layout.fillWidth: true
                    Kirigami.Icon {
                        source: modelData.startsWith("/") || modelData.startsWith("file:") ? "text-calendar" : "internet-services"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Layout.preferredWidth
                    }
                    QQC2.Label {
                        objectName: "calendarSourceRow"
                        Layout.fillWidth: true
                        text: LiveTiles.calendarSourceName(modelData)   // host or file name: links stay private
                        elide: Text.ElideMiddle
                    }
                    QQC2.ToolButton {
                        objectName: "calendarSourceRemove"
                        icon.name: "list-remove"
                        text: i18nc("@action:button", "Remove")
                        display: QQC2.AbstractButton.IconOnly
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: {
                            const s = cfg_calendarSources.slice()
                            s.splice(index, 1)
                            cfg_calendarSources = s
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                QQC2.TextField {
                    id: sourceField
                    objectName: "calendarSourceField"
                    Layout.fillWidth: true
                    placeholderText: i18nc("@info:placeholder", "Calendar link (https or webcal) or .ics file")
                    onTextChanged: sourceError.visible = false
                    onAccepted: addSource()
                    // the settings dialog takes Return as "OK"
                    Keys.onReturnPressed: (event) => { addSource(); event.accepted = true }
                    Keys.onEnterPressed: (event) => { addSource(); event.accepted = true }
                }
                QQC2.Button {
                    icon.name: "document-open"
                    text: i18nc("@action:button", "Choose a file…")
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    onClicked: icsDialog.open()
                }
                QQC2.Button {
                    objectName: "calendarSourceAdd"
                    text: i18nc("@action:button", "Add")
                    enabled: sourceField.text.trim() !== ""
                    onClicked: addSource()
                }
            }
            QQC2.Label {
                id: sourceError
                objectName: "calendarSourceError"
                visible: false
                text: i18nc("@info", "Use an https or webcal link, or an .ics file.")
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: i18nc("@info", "In Google Calendar, Outlook or Nextcloud, look for the calendar's private iCal address. Treat it like a password. Links refresh every 15 minutes; files when they change.")
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                font: Kirigami.Theme.smallFont
                opacity: 0.8
            }
        }
        QQC2.RadioButton {
            id: calendarAkonadi
            objectName: "calendarAkonadi"
            text: i18nc("@option:radio calendar source", "KDE calendars (Akonadi)")
            enabled: LiveTiles.akonadiAvailable
            checked: cfg_calendarBackend === "akonadi" && LiveTiles.akonadiAvailable
            onToggled: if (checked) cfg_calendarBackend = "akonadi"
        }
        QQC2.Label {
            objectName: "akonadiNote"
            visible: !LiveTiles.akonadiAvailable
            text: i18nc("@info", "Uses the calendars set up in KDE's apps (Merkuro, Kontact). Needs the akonadi-calendar package, and a Tessera built with it.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
            opacity: 0.8
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.ComboBox {
            objectName: "pinLabelBox"
            Kirigami.FormData.label: i18nc("@label:listbox", "In Dolphin and on the desktop:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "start", text: i18nc("@item:inlistbox right-click entry", "Pin to Start") },
                { value: "tessera", text: i18nc("@item:inlistbox right-click entry", "Pin to Tessera") }
            ]
            currentIndex: Math.max(0, indexOfValue(cfg_pinLabel))
            onActivated: (index) => cfg_pinLabel = model[index].value
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label:listbox", "Folders open:")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18nc("@item:inlistbox", "In place, pushing tiles down"), value: "inline" },
                { text: i18nc("@item:inlistbox", "As a pop-up over the tiles"), value: "popup" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(cfg_folderOpenMode))
            onActivated: cfg_folderOpenMode = currentValue
        }
        QQC2.CheckBox {
            id: nestedBox
            text: i18nc("@option:check", "Allow folders inside folders")
        }
        QQC2.Label {
            text: i18nc("@info", "Subfolders open as a pop-up. Turning this off shows their tiles directly in the outer folder; nothing is lost.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        QQC2.CheckBox {
            id: countBox
            text: i18nc("@option:check", "Show the number of apps on unnamed folders")
        }
        QQC2.Label {
            text: i18nc("@info", "Right-click a folder and choose Rename to give it a name; the name then replaces the number.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
    }
    QtDialogs.ColorDialog {
        id: tileColorDialog
        title: i18nc("@title:window", "Default tile colour")
        onAccepted: {
            const h = (v) => ("0" + Math.round(v * 255).toString(16)).slice(-2)
            cfg_tileColor = "#" + h(selectedColor.r) + h(selectedColor.g) + h(selectedColor.b)
        }
    }
}
