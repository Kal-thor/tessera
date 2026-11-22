// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as QtDialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasmoid
import Tessera.Native

// Settings → Saved layouts: save the current tiles under a name, load, rename, export, delete,
// import. Acts right away (no Apply), like the Backup page.
KCM.SimpleKCM {
    id: page
    // set by the tests; in Plasma these are the applet's
    property var config: Plasmoid.configuration
    property var tileModel: ownModel
    property var saved: SavedLayouts
    property var file: BackupFile
    property var kickoffReader: KickoffFavoritesReader
    KickoffImport {
        id: kickoffImport
        reader: page.kickoffReader
        tileModel: page.tileModel
    }
    TileModel {
        id: ownModel
        // the same layout store the menu uses, so a load shows there at once
        layoutId: page.config ? page.config.layoutId : ""
    }
    BackupActions {
        id: actions
        config: page.config
        tileModel: page.tileModel
        file: page.file
        saved: page.saved
    }
    readonly property var layouts: { page.saved.revision; return page.saved.list() }
    property string status: ""
    property bool failed: false
    function report(ok, text) {
        failed = !ok
        status = ok ? text : actions.lastError
        if (ok && page.config && page.config.writeConfig) page.config.writeConfig()
    }

    // delete asks first
    property string pendingDeleteId: ""
    property string pendingDeleteName: ""
    function askDelete(id, name) { pendingDeleteId = id; pendingDeleteName = name; confirmDeleteDialog.open() }
    function confirmDelete() {
        if (pendingDeleteId === "") return
        const name = pendingDeleteName
        failed = !page.saved.remove(pendingDeleteId)
        status = failed ? i18nc("@info", "Couldn't delete “%1”.", name) : i18nc("@info", "Deleted “%1”.", name)
        pendingDeleteId = ""
    }

    QtDialogs.MessageDialog {
        id: confirmDeleteDialog
        title: i18nc("@title:window", "Delete Saved Layout?")
        text: i18nc("@info", "“%1” will be deleted. Your current tiles aren't affected.", page.pendingDeleteName)
        buttons: QtDialogs.MessageDialog.Ok | QtDialogs.MessageDialog.Cancel
        onAccepted: page.confirmDelete()
    }
    QtDialogs.FileDialog {
        id: exportDialog
        property string layoutId: ""
        property string layoutName: ""
        title: i18nc("@title:window", "Export Saved Layout")
        fileMode: QtDialogs.FileDialog.SaveFile
        defaultSuffix: "json"
        nameFilters: [i18nc("@item file type", "Tessera layouts and backups (*.json)")]
        onAccepted: {
            const e = page.saved.exportTo(layoutId, selectedFile)
            page.failed = e !== ""
            page.status = e !== "" ? e : i18nc("@info", "Exported “%1” to %2.", layoutName,
                                               decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
        }
    }
    QtDialogs.FileDialog {
        id: importDialog
        title: i18nc("@title:window", "Import a Layout")
        fileMode: QtDialogs.FileDialog.OpenFile
        nameFilters: [i18nc("@item file type", "Tessera layouts and backups (*.json)")]
        onAccepted: {
            const r = page.saved.importFrom(selectedFile)
            page.failed = !r.ok
            page.status = r.ok ? i18nc("@info", "Imported as “%1”.", r.name) : r.error
        }
    }

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Save current layout:")
            QQC2.TextField {
                id: newName
                objectName: "newLayoutName"
                placeholderText: i18nc("@info:placeholder", "Name, e.g. Work")
                maximumLength: 80
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                onAccepted: if (saveNew.enabled) saveNew.clicked()
            }
            QQC2.Button {
                id: saveNew
                objectName: "saveNewLayoutButton"
                readonly property string clean: newName.text.trim()
                enabled: clean !== ""
                icon.name: "document-save"
                text: clean !== "" && page.saved.exists(clean) ? i18nc("@action:button", "Replace") : i18nc("@action:button", "Save")
                onClicked: {
                    const n = clean
                    page.report(actions.saveNamed(n, withSettings.checked), i18nc("@info", "Saved as “%1”.", n))
                    if (!page.failed) newName.text = ""
                }
            }
        }
        QQC2.CheckBox {
            id: withSettings
            objectName: "saveWithSettings"
            text: i18nc("@option:check", "Include settings (appearance, bar, app list)")
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            text: i18nc("@info", "Without settings, a layout is just your tiles, groups and folders. Load one here or by right-clicking empty space in the menu → Layouts. Ctrl+Z undoes loading the tiles.")
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.Label {
            objectName: "noSavedLayoutsLabel"
            Kirigami.FormData.label: i18nc("@label", "Saved layouts:")
            visible: page.layouts.length === 0
            text: i18nc("@info", "None yet.")
            opacity: 0.8
        }
        ColumnLayout {
            Kirigami.FormData.label: page.layouts.length > 0 ? i18nc("@label", "Saved layouts:") : ""
            visible: page.layouts.length > 0
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: page.layouts
                delegate: RowLayout {
                    id: row
                    objectName: "savedLayoutRow"
                    required property var modelData
                    readonly property string layoutId: modelData.id
                    readonly property string layoutName: modelData.name
                    property bool renaming: false
                    QQC2.Label {
                        visible: !row.renaming
                        text: row.layoutName
                        elide: Text.ElideRight
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    }
                    QQC2.TextField {
                        objectName: "renameSavedField"
                        visible: row.renaming
                        text: row.layoutName
                        maximumLength: 80
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                        onAccepted: {
                            const n = text.trim()
                            if (n !== "" && n !== row.layoutName) {
                                const e = page.saved.rename(row.layoutId, n)
                                page.failed = e !== ""
                                page.status = e !== "" ? e : i18nc("@info", "Renamed to “%1”.", n)
                            }
                            row.renaming = false
                        }
                        Keys.onEscapePressed: row.renaming = false
                    }
                    QQC2.Label {
                        text: row.modelData.hasSettings ? i18nc("@info", "tiles and settings") : i18nc("@info", "tiles")
                        font: Kirigami.Theme.smallFont
                        opacity: 0.7
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                    }
                    QQC2.Button {
                        objectName: "loadSavedButton"
                        text: i18nc("@action:button", "Load")
                        icon.name: "document-open"
                        enabled: !page.tileModel || !page.tileModel.readOnly
                        onClicked: page.report(actions.loadSaved(row.layoutId), i18nc("@info", "Loaded “%1”.", row.layoutName))
                    }
                    QQC2.ToolButton {
                        objectName: "renameSavedButton"
                        icon.name: "edit-rename"
                        display: QQC2.AbstractButton.IconOnly
                        text: i18nc("@action:button", "Rename")
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: row.renaming = true
                    }
                    QQC2.ToolButton {
                        objectName: "exportSavedButton"
                        icon.name: "document-export"
                        display: QQC2.AbstractButton.IconOnly
                        text: i18nc("@action:button", "Export to a file…")
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: {
                            exportDialog.layoutId = row.layoutId
                            exportDialog.layoutName = row.layoutName
                            exportDialog.open()
                        }
                    }
                    QQC2.ToolButton {
                        objectName: "deleteSavedButton"
                        icon.name: "edit-delete"
                        display: QQC2.AbstractButton.IconOnly
                        text: i18nc("@action:button", "Delete")
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: page.askDelete(row.layoutId, row.layoutName)
                    }
                }
            }
        }
        QQC2.Button {
            objectName: "importKickoffButton"
            Kirigami.FormData.label: i18nc("@label", "Kickoff:")
            text: i18nc("@action:button", "Import Kickoff Favourites")
            icon.name: "document-import"
            enabled: !page.tileModel || !page.tileModel.readOnly
            onClicked: {
                const r = kickoffImport.run()
                page.failed = !r.ok
                page.status = r.text
            }
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            text: i18nc("@info", "Adds Kickoff's favourite apps, files and folders as a new group, in Kickoff's order. Ones already pinned are skipped, and Kickoff isn't changed.")
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.Button {
            objectName: "importLayoutButton"
            text: i18nc("@action:button", "Import From a File…")
            icon.name: "document-import"
            onClicked: importDialog.open()
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            text: i18nc("@info", "Any Tessera backup file can be imported as a layout. Loading saves a copy of how things are now in ~/.local/share/tessera/backups first.")
        }
        Kirigami.InlineMessage {
            objectName: "savedStatus"
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            visible: page.status !== ""
            type: page.failed ? Kirigami.MessageType.Error : Kirigami.MessageType.Positive
            text: page.status
        }
    }
}
