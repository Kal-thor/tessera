// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import QtQuick.Dialogs as Dialogs

KCM.SimpleKCM {
    id: root
    property string cfg_barMode: "expanding"
    property string cfg_barPlacement: "left"
    property string cfg_barLayout: ""
    property int cfg_railIconSize: 0
    property int cfg_appIconSize: 0
    property int cfg_searchIconSize: 0
    property int cfg_railWidth: 0
    property int cfg_railGap: 0
    property int cfg_launcherFontSize: 0
    property string cfg_launcherFontFamily: ""
    property bool cfg_placesShare: false
    property string cfg_placesSections: "favorites,places,network,devices,recent,frequent"
    readonly property var placesSectionIds: ["favorites", "places", "network", "devices", "recent", "frequent"]
    function setPlacesSection(id, on) {
        const now = cfg_placesSections.split(",").filter(s => placesSectionIds.indexOf(s) >= 0 && s !== id)
        if (on) now.push(id)
        cfg_placesSections = placesSectionIds.filter(s => now.indexOf(s) >= 0).join(",")
    }
    BarSettings { id: settings; layoutJson: root.cfg_barLayout }
    function addFolder(url) {
        root.cfg_barLayout = settings.withFolder(String(url), "", root.cfg_barPlacement === "bottom" ? "bottom" : "side", "settings")
    }
    function actionTitle(id) {
        if (/^gap-/.test(id)) return i18nc("@item bar spacer", "Gap")
        if (/^stretch-/.test(id)) return i18nc("@item bar spacer", "Stretchy spacer")
        if (settings.isFolder(id)) {
            const row = settings.rows.find(r => r.id === id)
            return row ? row.label : id
        }
        return ({downloads: i18nc("@action:button", "Downloads"), music: i18nc("@action:button", "Music"), videos: i18nc("@action:button", "Videos"),
                 home: i18nc("@action:button", "Home"), network: i18nc("@action:button", "Network"), filemanager: i18nc("@action:button", "File manager"), fullscreen: i18nc("@action:button", "Full screen"),
                 menu: i18nc("@action:button", "All apps / menu"), user: i18nc("@action:button", "Account"), places: i18nc("@action:button", "Places"), documents: i18nc("@action:button", "Documents"),
                 pictures: i18nc("@action:button", "Pictures"), settings: i18nc("@action:button", "Settings"),
                 power: i18nc("@action:button", "Power")})[id] || id
    }
    component SizeRow: RowLayout {
        id: row
        required property string key
        required property string label
        property int minimum: 16
        property int maximum: 64
        property int themeValue: 32
        property bool themeOption: true
        Kirigami.FormData.label: label
        QQC2.CheckBox {
            visible: row.themeOption
            text: i18nc("@option:check", "Custom")
            Accessible.name: row.label + " " + text
            checked: root["cfg_" + row.key] !== 0
            onToggled: root["cfg_" + row.key] = checked ? row.themeValue : 0
        }
        QQC2.Slider {
            objectName: row.key + "Slider"
            Accessible.name: row.label
            enabled: !row.themeOption || root["cfg_" + row.key] !== 0
            from: row.minimum; to: row.maximum; stepSize: 1
            value: root["cfg_" + row.key] || (row.themeOption ? row.themeValue : 0)
            onMoved: root["cfg_" + row.key] = Math.round(value)
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
        }
        QQC2.Label { text: root["cfg_" + row.key] === 0 && row.themeOption ? i18nc("@label", "Theme") : String(root["cfg_" + row.key]) }
    }
    Kirigami.FormLayout {
        QQC2.ComboBox {
            objectName: "barModeBox"
            Kirigami.FormData.label: i18nc("@label", "Bar type:")
            textRole: "text"; valueRole: "value"
            model: [
                {value:"expanding", text:i18nc("@item:inlistbox", "Expanding rail")},
                {value:"icons", text:i18nc("@item:inlistbox", "Icons with tooltips")},
                {value:"names", text:i18nc("@item:inlistbox", "Always show names")},
                {value:"pill", text:i18nc("@item:inlistbox", "Floating pill")},
                {value:"compact", text:i18nc("@item:inlistbox", "Compact bottom strip")}
            ]
            currentIndex: Math.max(0, indexOfValue(root.cfg_barMode))
            onActivated: index => root.cfg_barMode = model[index].value
        }
        QQC2.ComboBox {
            objectName: "barPlacementBox"
            Kirigami.FormData.label: i18nc("@label", "Bar position:")
            enabled: root.cfg_barMode !== "compact"
            textRole: "text"; valueRole: "value"
            model: [{value:"left",text:i18nc("@item:inlistbox", "Side")}, {value:"bottom",text:i18nc("@item:inlistbox", "Bottom")}, {value:"split",text:i18nc("@item:inlistbox", "Split side and bottom")}]
            currentIndex: Math.max(0, indexOfValue(root.cfg_barPlacement))
            onActivated: index => root.cfg_barPlacement = model[index].value
        }
        QQC2.Label {
            text: i18nc("@info", "Reorder actions below or right-click the bar and choose Edit bar, then drag. The All apps / menu button can move but is always shown. Compact mode uses the bottom edge.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 28
        }
        ColumnLayout {
            Kirigami.FormData.label: i18nc("@label", "Actions:")
            Repeater {
                model: settings.rows
                RowLayout {
                    id: actionRow
                    required property var modelData
                    required property int index
                    QQC2.Label {
                        objectName: actionRow.modelData.id + "-label"
                        visible: actionRow.modelData.kind !== "action"
                        text: root.actionTitle(actionRow.modelData.id)
                        font.italic: true
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                    }
                    QQC2.CheckBox {
                        objectName: actionRow.modelData.kind === "action" ? actionRow.modelData.id + "-visible" : ""
                        visible: actionRow.modelData.kind === "action"
                        text: root.actionTitle(actionRow.modelData.id)
                        checked: actionRow.modelData.visible
                        enabled: actionRow.modelData.id !== "menu"     // always shown, so All apps stays reachable
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                        onToggled: root.cfg_barLayout = settings.updated(actionRow.modelData.id, "visible", checked)
                    }
                    QQC2.ComboBox {
                        objectName: actionRow.modelData.id + "-placement"
                        Accessible.name: i18nc("@label accessible", "%1 position", root.actionTitle(actionRow.modelData.id))
                        enabled: root.cfg_barPlacement === "split" && root.cfg_barMode !== "compact"
                        model: [i18nc("@item:inlistbox", "Side"), i18nc("@item:inlistbox", "Bottom"),
                                i18nc("@item:inlistbox the square where the side and bottom bars meet", "Corner")]
                        readonly property var values: ["side", "bottom", "corner"]
                        currentIndex: Math.max(0, values.indexOf(actionRow.modelData.placement))
                        onActivated: index => root.cfg_barLayout = settings.updated(actionRow.modelData.id, "placement", values[index])
                    }
                    QQC2.ToolButton {
                        objectName: actionRow.modelData.id + "-up"
                        icon.name: "go-up"
                        text: i18nc("@action:button", "Move %1 up", root.actionTitle(actionRow.modelData.id))
                        display: QQC2.AbstractButton.IconOnly
                        enabled: actionRow.index > 0
                        onClicked: {
                            const json = settings.shifted(actionRow.modelData.id, -1)
                            Qt.callLater(() => root.cfg_barLayout = json)
                        }
                    }
                    QQC2.ToolButton {
                        objectName: actionRow.modelData.id + "-down"
                        icon.name: "go-down"
                        text: i18nc("@action:button", "Move %1 down", root.actionTitle(actionRow.modelData.id))
                        display: QQC2.AbstractButton.IconOnly
                        enabled: actionRow.index < settings.rows.length - 1
                        onClicked: {
                            const json = settings.shifted(actionRow.modelData.id, 1)
                            Qt.callLater(() => root.cfg_barLayout = json)
                        }
                    }
                    QQC2.ToolButton {
                        readonly property bool removable: actionRow.modelData.kind !== "action" || settings.isFolder(actionRow.modelData.id)
                        objectName: removable ? actionRow.modelData.id + "-remove" : ""
                        visible: removable
                        icon.name: "list-remove"
                        text: i18nc("@action:button", "Remove %1", root.actionTitle(actionRow.modelData.id))
                        display: QQC2.AbstractButton.IconOnly
                        onClicked: {
                            const json = settings.removed(actionRow.modelData.id)
                            Qt.callLater(() => root.cfg_barLayout = json)
                        }
                    }
                }
            }
        }
        RowLayout {
            QQC2.Button {
                objectName: "addGapButton"
                text: i18nc("@action:button", "Add gap")
                icon.name: "list-add"
                onClicked: root.cfg_barLayout = settings.withSpacer("gap", root.cfg_barPlacement === "bottom" ? "bottom" : "side", "")
            }
            QQC2.Button {
                objectName: "addStretchButton"
                text: i18nc("@action:button", "Add stretchy spacer")
                icon.name: "list-add"
                onClicked: root.cfg_barLayout = settings.withSpacer("stretch", root.cfg_barPlacement === "bottom" ? "bottom" : "side", "")
            }
            QQC2.Button {
                objectName: "addFolderButton"
                text: i18nc("@action:button", "Add folder…")
                icon.name: "folder-new"
                onClicked: folderDialog.open()
            }
            QQC2.Button { text: i18nc("@action:button", "Reset actions"); onClicked: root.cfg_barLayout = "" }
        }
        Dialogs.FolderDialog {
            id: folderDialog
            title: i18nc("@title:window", "Add a Folder to the Bar")
            onAccepted: root.addFolder(selectedFolder)
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.CheckBox {
            objectName: "placesShareBox"
            Kirigami.FormData.label: i18nc("@label", "Places panel:")
            text: i18nc("@option:check", "Open beside the tiles instead of over them")
            checked: root.cfg_placesShare
            onToggled: root.cfg_placesShare = checked
        }
        ColumnLayout {
            Kirigami.FormData.label: i18nc("@label", "Places panel shows:")
            Repeater {
                model: [
                    { id: "favorites", text: i18nc("@option:check", "Favorites (hidden while empty)") },
                    { id: "places", text: i18nc("@option:check", "Places (from Dolphin)") },
                    { id: "network", text: i18nc("@option:check", "Network locations") },
                    { id: "devices", text: i18nc("@option:check", "Drives") },
                    { id: "recent", text: i18nc("@option:check", "Recent files") },
                    { id: "frequent", text: i18nc("@option:check", "Frequently used") }
                ]
                QQC2.CheckBox {
                    required property var modelData
                    objectName: "placesSection-" + modelData.id
                    text: modelData.text
                    checked: root.cfg_placesSections.split(",").indexOf(modelData.id) >= 0
                    onToggled: root.setPlacesSection(modelData.id, checked)
                }
            }
        }
        Item { Kirigami.FormData.isSection: true }
        SizeRow { key: "railIconSize"; label: i18nc("@label", "Bar icons (px):"); themeValue: Kirigami.Units.iconSizes.smallMedium }
        SizeRow { key: "appIconSize"; label: i18nc("@label", "App list icons (px):"); themeValue: Kirigami.Units.iconSizes.medium }
        SizeRow { key: "searchIconSize"; label: i18nc("@label", "Search result icons (px):"); themeValue: Kirigami.Units.iconSizes.medium }
        SizeRow { key: "railWidth"; label: i18nc("@label", "Bar width (px):"); minimum: 32; maximum: 120; themeValue: Kirigami.Units.gridUnit * 2 + Kirigami.Units.largeSpacing }
        SizeRow { key: "railGap"; label: i18nc("@label", "Bar gaps (px):"); minimum: 0; maximum: 24; themeOption: false }
        SizeRow { key: "launcherFontSize"; label: i18nc("@label", "Launcher font size (pt):"); minimum: 8; maximum: 32; themeValue: Kirigami.Theme.defaultFont.pointSize }
        QQC2.ComboBox {
            objectName: "launcherFontFamilyBox"
            Kirigami.FormData.label: i18nc("@label", "Launcher font family:")
            Accessible.name: i18nc("@label accessible", "Launcher font family")
            // installed families only: generic names like "Serif" don't resolve inside Plasma
            model: [i18nc("@item:inlistbox", "Theme font")].concat(Qt.fontFamilies())
            currentIndex: root.cfg_launcherFontFamily === "" ? 0 : Math.max(0, find(root.cfg_launcherFontFamily))
            onActivated: index => root.cfg_launcherFontFamily = index <= 0 ? "" : textAt(index)
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
        }
    }
}
