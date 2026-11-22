// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasmoid
import Tessera.Native

// Settings → Backup: save, restore, start over. Acts right away (no Apply): this page has
// no cfg_ values, so the dialog's Apply can't overwrite what a restore wrote.
KCM.SimpleKCM {
    id: page
    // set by the tests; in Plasma these are the applet's
    property var config: Plasmoid.configuration
    property var tileModel: ownModel
    TileModel {
        id: ownModel
        // the same layout store the menu uses, so a restore shows there at once
        layoutId: page.config ? page.config.layoutId : ""
    }
    BackupDialogs {
        id: dialogs
        config: page.config
        tileModel: page.tileModel
        onDone: if (page.config && page.config.writeConfig) page.config.writeConfig()
    }
    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Backup:")
            QQC2.Button {
                objectName: "backUpButton"
                text: i18nc("@action:button", "Back Up Tiles and Settings…")
                icon.name: "document-save-as"
                onClicked: dialogs.backUp()
            }
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            text: i18nc("@info", "One file with your tiles, groups and folders and all Tessera settings. Only you can read it: it can contain your calendar link.")
        }
        QQC2.Button {
            objectName: "restoreButton"
            text: i18nc("@action:button", "Restore From a Backup…")
            icon.name: "document-open"
            enabled: !page.tileModel || !page.tileModel.readOnly
            onClicked: dialogs.restore()
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.Button {
            Kirigami.FormData.label: i18nc("@label", "Tiles:")
            objectName: "startOverButton"
            text: i18nc("@action:button", "Start Over With the Starter Layout…")
            icon.name: "edit-reset"
            enabled: !page.tileModel || !page.tileModel.readOnly
            onClicked: dialogs.startOver()
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            text: i18nc("@info", "Restoring or starting over saves a copy of how things are now in ~/.local/share/tessera/backups first.")
        }
        Kirigami.InlineMessage {
            objectName: "backupStatus"
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            visible: dialogs.status !== ""
            type: dialogs.failed ? Kirigami.MessageType.Error : Kirigami.MessageType.Positive
            text: dialogs.status
        }
    }
}
