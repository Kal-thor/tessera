// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as QtDialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

// Settings → Appearance: the launcher's own look. "Plasma theme" keeps today's frame;
// "Custom" lets Tessera draw the background.
KCM.SimpleKCM {
    id: root
    property string cfg_launcherBackground
    property string cfg_launcherStyle
    property string cfg_launcherColor
    property int cfg_launcherOpacity
    property int cfg_launcherRadius
    property string cfg_launcherImage
    property bool cfg_launcherBlur
    property bool cfg_launcherShadow
    property string cfg_railColor
    property int cfg_railOpacity
    property string cfg_listColor
    property int cfg_listOpacity
    property int cfg_searchRadius
    property string cfg_searchColor
    property string cfg_highlightColor
    property string cfg_controlStyle
    property string cfg_tileFocusStyle
    property bool cfg_launcherFloat
    property int cfg_launcherFloatGap

    readonly property bool custom: cfg_launcherBackground === "custom"

    // A colour setting: a swatch button (opens a colour picker) and "Use theme colour".
    component ColorRow: RowLayout {
        id: row
        required property string key
        property string label
        readonly property string value: root["cfg_" + key]
        signal picked(string colour)
        signal reset()
        onPicked: (colour) => root["cfg_" + key] = colour
        onReset: root["cfg_" + key] = ""
        Kirigami.FormData.label: label
        QQC2.Button {
            Accessible.name: i18nc("@action:button accessible %1 is a setting", "Choose colour: %1", row.label)
            implicitWidth: Kirigami.Units.gridUnit * 3
            contentItem: Rectangle {
                implicitHeight: Kirigami.Units.gridUnit
                radius: Kirigami.Units.cornerRadius
                color: row.value || "transparent"
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.3)
                QQC2.Label {
                    anchors.centerIn: parent
                    visible: !row.value
                    text: i18nc("@label colour not set", "Theme")
                    font: Kirigami.Theme.smallFont
                }
            }
            onClicked: {
                colourDialog.target = row
                colourDialog.selectedColor = row.value || Kirigami.Theme.highlightColor
                colourDialog.open()
            }
        }
        QQC2.ToolButton {
            visible: row.value !== ""
            icon.name: "edit-undo"
            text: i18nc("@action:button", "Use theme colour")
            display: QQC2.AbstractButton.IconOnly
            QQC2.ToolTip.text: text
            QQC2.ToolTip.visible: hovered
            onClicked: row.reset()
        }
    }
    QtDialogs.ColorDialog {
        id: colourDialog
        property var target: null
        onAccepted: if (target) target.picked(selectedColor.toString().slice(0, 7))
    }
    QtDialogs.FileDialog {
        id: imageDialog
        title: i18nc("@title:window", "Choose a background picture")
        nameFilters: [i18nc("@item:inlistbox file type", "Pictures (*.png *.jpg *.jpeg *.webp *.svg)")]
        onAccepted: cfg_launcherImage = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
    }

    Kirigami.FormLayout {
        // where the popup sits: attached to the panel (Plasma's default) or hovering over it
        QQC2.CheckBox {
            objectName: "launcherFloatBox"
            Kirigami.FormData.label: i18nc("@label", "Position:")
            text: i18nc("@option:check", "Float above the panel instead of attaching to it")
            checked: cfg_launcherFloat
            onToggled: cfg_launcherFloat = checked
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label:spinbox", "Gap:")
            QQC2.SpinBox {
                objectName: "launcherFloatGapSpin"
                enabled: cfg_launcherFloat
                from: 0; to: 48
                value: cfg_launcherFloatGap
                onValueModified: cfg_launcherFloatGap = value
                Accessible.name: i18nc("@label accessible", "Gap between the launcher and the panel, in pixels")
            }
            QQC2.Label { text: i18nc("@label unit", "px"); enabled: cfg_launcherFloat }
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.RadioButton {
            Kirigami.FormData.label: i18nc("@label", "Launcher background:")
            text: i18nc("@option:radio", "Plasma theme")
            checked: !root.custom
            onToggled: if (checked) cfg_launcherBackground = "theme"
        }
        QQC2.RadioButton {
            objectName: "launcherCustom"
            text: i18nc("@option:radio", "Custom")
            checked: root.custom
            onToggled: if (checked) cfg_launcherBackground = "custom"
        }
        QQC2.ComboBox {
            objectName: "launcherStyleBox"
            enabled: root.custom
            Kirigami.FormData.label: i18nc("@label:listbox", "Style:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "solid", text: i18nc("@item:inlistbox launcher style", "Solid") },
                { value: "glass", text: i18nc("@item:inlistbox launcher style", "Glass") },
                { value: "matte", text: i18nc("@item:inlistbox launcher style", "Matte") },
                { value: "satin", text: i18nc("@item:inlistbox launcher style", "Satin") },
                { value: "clear", text: i18nc("@item:inlistbox launcher style", "Clear (blur only)") }
            ]
            currentIndex: Math.max(0, indexOfValue(cfg_launcherStyle))
            onActivated: (index) => cfg_launcherStyle = model[index].value
        }
        ColorRow { objectName: "launcherColorRow"; key: "launcherColor"; label: i18nc("@label", "Colour:"); enabled: root.custom }
        RowLayout {
            enabled: root.custom
            Kirigami.FormData.label: cfg_launcherStyle === "glass" ? i18nc("@label:slider", "Frost:") : i18nc("@label:slider", "Opacity:")
            QQC2.Slider {
                objectName: "launcherOpacitySlider"
                from: 20; to: 100; stepSize: 5
                value: cfg_launcherOpacity
                onMoved: cfg_launcherOpacity = value
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
            }
            QQC2.Label { text: i18nc("@label percentage", "%1%", cfg_launcherOpacity) }
        }
        QQC2.SpinBox {
            objectName: "launcherRadiusSpin"
            enabled: root.custom
            Kirigami.FormData.label: i18nc("@label:spinbox", "Rounded corners:")
            from: 0; to: 40
            value: cfg_launcherRadius
            onValueModified: cfg_launcherRadius = value
            textFromValue: (v) => i18nc("@label pixels", "%1 px", v)
            valueFromText: (t) => parseInt(t) || 0
        }
        RowLayout {
            enabled: root.custom
            Kirigami.FormData.label: i18nc("@label", "Picture:")
            QQC2.TextField {
                objectName: "launcherImageField"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                readOnly: true
                text: cfg_launcherImage
                placeholderText: i18nc("@info:placeholder", "None")
            }
            QQC2.Button { icon.name: "document-open"; text: i18nc("@action:button", "Choose…"); onClicked: imageDialog.open() }
            QQC2.ToolButton {
                visible: cfg_launcherImage !== ""
                icon.name: "edit-clear"
                text: i18nc("@action:button", "Remove picture")
                display: QQC2.AbstractButton.IconOnly
                onClicked: cfg_launcherImage = ""
            }
        }
        QQC2.CheckBox {
            objectName: "launcherBlurBox"
            enabled: root.custom
            Kirigami.FormData.label: i18nc("@label", "Effects:")
            text: i18nc("@option:check", "Blur what's behind the launcher")
            checked: cfg_launcherBlur
            onToggled: cfg_launcherBlur = checked
        }
        QQC2.CheckBox {
            objectName: "launcherShadowBox"
            enabled: root.custom
            text: i18nc("@option:check", "Shadow")
            checked: cfg_launcherShadow
            onToggled: cfg_launcherShadow = checked
        }

        Item { Kirigami.FormData.isSection: true }
        ColorRow { objectName: "railColorRow"; key: "railColor"; label: i18nc("@label", "Side bar background:") }
        QQC2.Slider {
            visible: cfg_railColor !== ""
            from: 0; to: 100; stepSize: 5
            value: cfg_railOpacity
            onMoved: cfg_railOpacity = value
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
        }
        ColorRow { objectName: "listColorRow"; key: "listColor"; label: i18nc("@label", "App list background:") }
        QQC2.Slider {
            visible: cfg_listColor !== ""
            from: 0; to: 100; stepSize: 5
            value: cfg_listOpacity
            onMoved: cfg_listOpacity = value
            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
        }

        Item { Kirigami.FormData.isSection: true }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Search box corners:")
            QQC2.CheckBox {
                objectName: "searchRadiusOwn"
                text: i18nc("@option:check", "Custom")
                checked: cfg_searchRadius >= 0
                onToggled: cfg_searchRadius = checked ? Math.max(0, searchSpin.value) : -1
            }
            QQC2.SpinBox {
                id: searchSpin
                objectName: "searchRadiusSpin"
                enabled: cfg_searchRadius >= 0
                from: 0; to: 40
                value: cfg_searchRadius >= 0 ? cfg_searchRadius : 6
                onValueModified: cfg_searchRadius = value
                textFromValue: (v) => i18nc("@label pixels", "%1 px", v)
                valueFromText: (t) => parseInt(t) || 0
            }
        }
        ColorRow { objectName: "searchColorRow"; key: "searchColor"; label: i18nc("@label", "Search box colour:") }
        ColorRow { objectName: "highlightColorRow"; key: "highlightColor"; label: i18nc("@label", "Highlight colour:") }
        QQC2.Label {
            text: i18nc("@info", "Used for selected and hovered rows and tile outlines. Tiles keep their own colours.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
        }
        QQC2.ComboBox {
            objectName: "tileFocusBox"
            Kirigami.FormData.label: i18nc("@label:listbox", "Tile keyboard focus:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "tessera", text: i18nc("@item:inlistbox tile focus style", "Tessera outline") },
                { value: "theme", text: i18nc("@item:inlistbox tile focus style", "Theme") },
            ]
            currentIndex: Math.max(0, indexOfValue(cfg_tileFocusStyle))
            onActivated: cfg_tileFocusStyle = currentValue
        }
        QQC2.ComboBox {
            objectName: "controlStyleBox"
            Kirigami.FormData.label: i18nc("@label:listbox", "Buttons and rows:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "theme", text: i18nc("@item:inlistbox button style", "Theme") },
                { value: "tessera", text: i18nc("@item:inlistbox button style", "Tessera (opens faster)") },
                { value: "shared", text: i18nc("@item:inlistbox button style", "Theme highlight (opens faster)") },
            ]
            currentIndex: Math.max(0, indexOfValue(cfg_controlStyle))
            onActivated: cfg_controlStyle = currentValue
        }
        QQC2.Label {
            text: i18nc("@info", "Tessera draws the hover and selection of the bar, list and Places itself, in the highlight colour, instead of using the Plasma theme's button artwork. Theme highlight keeps the theme's artwork but shares one highlight that moves to the item under the pointer or selected. Both have fewer parts than Theme, so the menu opens faster.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
        }
    }
}
