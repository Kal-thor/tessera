// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.iconthemes as KIconThemes
import QtQuick.Dialogs as QtDialogs
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: root
    property string cfg_snapUnit
    property string cfg_tilePlacement
    property alias cfg_layoutLocked: lockBox.checked
    property alias cfg_layoutPerActivity: perActivityBox.checked
    property alias cfg_fullScreen: fullScreenBox.checked
    property alias cfg_appListHidden: hiddenBox.checked
    property alias cfg_appListShare: shareBox.checked
    property alias cfg_showRecentlyAdded: recentBox.checked
    property alias cfg_showMostUsed: mostUsedBox.checked
    property alias cfg_mostUsedCount: mostUsedCount.value
    property alias cfg_buttonLabel: buttonLabelField.text
    property alias cfg_metaKeyOpens: metaKeyBox.checked
    property alias cfg_appDescriptions: descriptionsBox.checked
    property alias cfg_showBadges: badgesBox.checked
    property alias cfg_showRecentFiles: recentFilesBox.checked
    property alias cfg_recentFilesCount: recentFilesCount.value
    property string cfg_appSections: "start"
    property string cfg_appListView: "list"
    property alias cfg_newAppDays: newDays.value
    property string cfg_icon
    property string cfg_buttonIcon: "flip"
    property bool cfg_buttonIconSymbolic: false
    property string cfg_buttonIconPalette: "graphite"
    property string cfg_buttonIconColors: ""
    readonly property bool coloursApply: cfg_buttonIcon !== "custom" && !cfg_buttonIconSymbolic && !!icons.builtin(cfg_buttonIcon).flip
    readonly property var currentColours: icons.flipColours(cfg_buttonIconPalette, cfg_buttonIconColors)
    function setColour(which, colour) {
        const c = currentColours.slice()
        c[which] = icons.hex(colour)
        cfg_buttonIconColors = c.join(",")
        cfg_buttonIconPalette = "custom"
    }
    IconChoices { id: icons }
    readonly property int choiceIndex: cfg_buttonIcon === "custom" ? icons.builtins.length
                                       : Math.max(0, icons.builtins.findIndex(b => b.id === cfg_buttonIcon))

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: fullScreenBox
            objectName: "fullScreenBox"
            Kirigami.FormData.label: i18nc("@label", "Open:")
            text: i18nc("@option:check", "Full screen (the panel stays visible)")
        }
        QQC2.CheckBox {
            id: metaKeyBox
            objectName: "metaKeyBox"
            Kirigami.FormData.label: i18nc("@label", "Meta key:")
            text: i18nc("@option:check", "Opens Tessera")
        }
        QQC2.Label {
            text: i18nc("@info", "Plasma gives the Meta key to the first launcher it created, whatever the panel order. This moves Meta from Plasma's “Activate Application Launcher” to Tessera's own keyboard shortcut; turning it off gives it back. Alt+F1 still opens the other launcher.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
        }
        QQC2.TextField {
            id: buttonLabelField
            objectName: "buttonLabelField"
            Kirigami.FormData.label: i18nc("@label:textbox", "Panel button label:")
            placeholderText: i18nc("@info:placeholder", "None")
            maximumLength: 30
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label:listbox", "Panel icon:")
            TesseraIcon {
                objectName: "buttonIconPreview"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                source: icons.source(root.cfg_buttonIcon, root.cfg_icon, root.cfg_buttonIconSymbolic, root.cfg_buttonIconPalette, root.cfg_buttonIconColors)
                isMask: icons.isMask(root.cfg_buttonIcon, root.cfg_buttonIconSymbolic)
                color: Kirigami.Theme.textColor
            }
            QQC2.ComboBox {
                objectName: "buttonIconBox"
                model: icons.builtins.map(b => b.name).concat([i18nc("@item:inlistbox panel icon", "Custom…")])
                currentIndex: root.choiceIndex
                onActivated: (index) => root.cfg_buttonIcon = index < icons.builtins.length ? icons.builtins[index].id : "custom"
            }
            QQC2.Button {
                objectName: "buttonIconChoose"
                visible: root.cfg_buttonIcon === "custom"
                text: i18nc("@action:button", "Choose…")
                icon.name: "document-open"
                onClicked: iconDialog.open()
            }
        }
        QQC2.CheckBox {
            objectName: "buttonIconSymbolicBox"
            enabled: root.cfg_buttonIcon !== "custom"
            text: i18nc("@option:check", "One-colour version (follows the panel's text colour)")
            checked: root.cfg_buttonIconSymbolic
            onToggled: root.cfg_buttonIconSymbolic = checked
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label:listbox", "Icon colours:")
            QQC2.ComboBox {
                objectName: "buttonIconPaletteBox"
                enabled: root.coloursApply
                model: icons.palettes.map(p => p.name).concat([i18nc("@item:inlistbox icon colours", "Custom")])
                currentIndex: root.cfg_buttonIconPalette === "custom" ? icons.palettes.length
                              : Math.max(0, icons.palettes.findIndex(p => p.id === root.cfg_buttonIconPalette))
                onActivated: (index) => {
                    if (index < icons.palettes.length) {
                        root.cfg_buttonIconPalette = icons.palettes[index].id
                    } else {
                        // start from the colours shown now
                        root.cfg_buttonIconColors = root.currentColours.join(",")
                        root.cfg_buttonIconPalette = "custom"
                    }
                }
            }
            // the swatch sits beside the button: the desktop style draws a button's text itself,
            // so a custom contentItem doubled the label
            component ColourButton: RowLayout {
                id: cb
                required property int which
                required property string label
                visible: root.cfg_buttonIconPalette === "custom" && root.coloursApply
                spacing: Kirigami.Units.smallSpacing
                Rectangle {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    radius: 3
                    color: root.currentColours[cb.which]
                    border.color: Qt.alpha(Kirigami.Theme.textColor, 0.4)
                }
                QQC2.Button {
                    text: cb.label
                    onClicked: { colourDialog.which = cb.which; colourDialog.selectedColor = root.currentColours[cb.which]; colourDialog.open() }
                }
            }
            ColourButton { objectName: "buttonIconBackColour"; which: 0; label: i18nc("@action:button icon colour", "Back tile…") }
            ColourButton { objectName: "buttonIconFrontColour"; which: 1; label: i18nc("@action:button icon colour", "Front tile…") }
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.ComboBox {
            id: snapCombo
            Kirigami.FormData.label: i18nc("@label:listbox", "Menu width snaps to:")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18nc("@item:inlistbox", "Whole tile groups"), value: "group" },
                { text: i18nc("@item:inlistbox", "Single tile cells"), value: "cell" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(cfg_snapUnit))
            onActivated: cfg_snapUnit = currentValue
        }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label:listbox", "Tile arrangement:")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18nc("@item:inlistbox", "Automatic (tiles fill gaps)"), value: "auto" },
                { text: i18nc("@item:inlistbox", "Manual (tiles stay where you drop them)"), value: "manual" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(cfg_tilePlacement))
            onActivated: cfg_tilePlacement = currentValue
        }
        QQC2.Label {
            text: i18nc("@info", "Drag tiles to rearrange them. Drop a tile onto another and hold briefly to make a folder.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        QQC2.CheckBox {
            id: perActivityBox
            objectName: "layoutPerActivityBox"
            text: i18nc("@option:check", "Each Activity has its own tiles")
        }
        QQC2.Label {
            text: i18nc("@info", "Switching Activity switches the tiles. This Activity keeps the tiles you have now; another Activity starts empty the first time.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        QQC2.CheckBox {
            id: lockBox
            objectName: "layoutLockedBox"
            text: i18nc("@option:check", "Lock the tile layout")
        }
        QQC2.Label {
            text: i18nc("@info", "Tiles and groups can't be moved, resized, unpinned or dropped onto by accident. Pin to Start and Undo still work. Also in the menu when you right-click empty space.")
            wrapMode: Text.Wrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            font: Kirigami.Theme.smallFont
        }
        QQC2.CheckBox {
            id: hiddenBox
            Kirigami.FormData.label: i18nc("@label", "App list:")
            text: i18nc("@option:check", "Start hidden; show it with the menu button")
        }
        QQC2.CheckBox {
            id: shareBox
            objectName: "appListShareBox"
            enabled: hiddenBox.checked
            leftPadding: Kirigami.Units.gridUnit
            text: i18nc("@option:check", "When shown, put it beside the tiles (the menu widens)")
        }
        QQC2.CheckBox {
            id: recentBox
            text: i18nc("@option:check", "Show recently added apps")
        }
        RowLayout {
            QQC2.CheckBox {
                id: mostUsedBox
                text: i18nc("@option:check", "Show most used apps:")
            }
            QQC2.SpinBox {
                id: mostUsedCount
                objectName: "mostUsedCountSpin"
                enabled: mostUsedBox.checked
                from: 1; to: 15
                Accessible.name: i18nc("@label accessible", "Number of most used apps")
            }
        }
        QQC2.CheckBox {
            id: badgesBox
            objectName: "showBadgesBox"
            Kirigami.FormData.label: i18nc("@label", "Apps:")
            text: i18nc("@option:check", "Show unread counts and progress that apps publish")
        }
        RowLayout {
            QQC2.CheckBox {
                id: recentFilesBox
                objectName: "showRecentFilesBox"
                text: i18nc("@option:check", "Show an app's recent files when right-clicking it:")
            }
            QQC2.SpinBox {
                id: recentFilesCount
                objectName: "recentFilesCountSpin"
                enabled: recentFilesBox.checked
                from: 1; to: 15
                Accessible.name: i18nc("@label accessible", "Number of recent files")
            }
        }
        QQC2.CheckBox {
            id: descriptionsBox
            objectName: "appDescriptionsBox"
            text: i18nc("@option:check", "Show a description under each app's name")
        }
        QQC2.ComboBox {
            objectName: "appSectionsBox"
            Kirigami.FormData.label: i18nc("@label:listbox", "Letter headings:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "start", text: i18nc("@item:inlistbox letter headings", "Start menu style") },
                { value: "kickoff", text: i18nc("@item:inlistbox letter headings", "Kickoff style (letter and line)") },
                { value: "none", text: i18nc("@item:inlistbox letter headings", "None") }
            ]
            currentIndex: Math.max(0, indexOfValue(root.cfg_appSections))
            onActivated: index => root.cfg_appSections = model[index].value
        }
        QQC2.ComboBox {
            objectName: "appListViewBox"
            Kirigami.FormData.label: i18nc("@label:listbox", "Show apps as:")
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "list", text: i18nc("@item:inlistbox app list layout", "One A–Z list") },
                { value: "categories", text: i18nc("@item:inlistbox app list layout", "Categories beside the list (like Kickoff)") }
            ]
            currentIndex: Math.max(0, indexOfValue(root.cfg_appListView))
            onActivated: index => root.cfg_appListView = model[index].value
        }
        QQC2.SpinBox {
            id: newDays
            Kirigami.FormData.label: i18nc("@label:spinbox", "Mark apps as new for:")
            from: 0; to: 60
            textFromValue: (v) => i18ncp("@item:valuesuffix", "%1 day", "%1 days", v)
            valueFromText: (t) => parseInt(t)
        }
    }
    // a theme icon, or "Browse…" for any picture file
    KIconThemes.IconDialog {
        id: iconDialog
        onIconNameChanged: (name) => { if (name) { root.cfg_icon = name; root.cfg_buttonIcon = "custom" } }
    }
    QtDialogs.ColorDialog {
        id: colourDialog
        property int which: 0
        title: i18nc("@title:window", "Icon colour")
        onAccepted: root.setColour(which, selectedColor)
    }
}
