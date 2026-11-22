// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3

// "Save current layout as…": a small prompt inside the menu (a separate dialog window would
// close the popup). Tiles only by default; optionally with the settings too.
QQC2.Popup {
    id: prompt
    // (name) => bool: is there a saved layout with this name (it would be replaced)
    property var existsCheck: (n) => false
    signal saveRequested(string name, bool withSettings)

    function openPrompt() {
        nameField.text = ""
        settingsBox.checked = false
        open()
        nameField.forceActiveFocus()
    }
    readonly property string cleanName: nameField.text.trim()
    function accept() {
        if (cleanName === "") return
        saveRequested(cleanName, settingsBox.checked)
        close()
    }

    modal: true
    focus: true
    anchors.centerIn: parent
    padding: Kirigami.Units.largeSpacing
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside
    onOpened: nameField.forceActiveFocus()

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        PC3.Label {
            text: i18nc("@title", "Save Current Layout")
            font.bold: true
        }
        PC3.TextField {
            id: nameField
            objectName: "layoutNameField"
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
            placeholderText: i18nc("@info:placeholder", "Name, e.g. Work")
            maximumLength: 80
            onAccepted: prompt.accept()
            Keys.onEnterPressed: prompt.accept()
        }
        PC3.CheckBox {
            id: settingsBox
            objectName: "withSettingsBox"
            text: i18nc("@option:check", "Include settings (appearance, bar, app list)")
        }
        PC3.Label {
            visible: prompt.cleanName !== "" && prompt.existsCheck(prompt.cleanName)
            text: i18nc("@info", "Replaces the saved layout with this name.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            PC3.Button {
                objectName: "saveLayoutButton"
                enabled: prompt.cleanName !== ""
                icon.name: "document-save"
                text: prompt.cleanName !== "" && prompt.existsCheck(prompt.cleanName)
                      ? i18nc("@action:button", "Replace") : i18nc("@action:button", "Save")
                onClicked: prompt.accept()
            }
            PC3.Button {
                icon.name: "dialog-cancel"
                text: i18nc("@action:button", "Cancel")
                onClicked: prompt.close()
            }
        }
    }
}
