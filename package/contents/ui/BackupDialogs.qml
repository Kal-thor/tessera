// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Dialogs as QtDialogs
import Tessera.Native

// The file pickers and confirmations for backup / restore / start over.
Item {
    id: dialogs
    property alias config: actions.config
    property alias tileModel: actions.tileModel
    signal done()
    // what happened last, for the page to show
    property string status: ""
    property bool failed: false
    function report(ok, text) { failed = !ok; status = ok ? text : actions.lastError }
    BackupActions { id: actions; file: BackupFile }

    function backUp() { saveDialog.selectedFile = BackupFile.suggestedUrl(); saveDialog.open() }
    function restore() { openDialog.open() }
    function startOver() { confirmStartOver.open() }

    QtDialogs.FileDialog {
        id: saveDialog
        title: i18nc("@title:window", "Back Up Tessera")
        fileMode: QtDialogs.FileDialog.SaveFile
        defaultSuffix: "json"
        nameFilters: [i18nc("@item file type", "Tessera backups (*.json)")]
        onAccepted: dialogs.report(actions.exportTo(selectedFile),
                                    i18nc("@info", "Saved to %1.", decodeURIComponent(String(selectedFile).replace(/^file:\/\//, ""))))
    }
    QtDialogs.FileDialog {
        id: openDialog
        title: i18nc("@title:window", "Restore Tessera From a Backup")
        fileMode: QtDialogs.FileDialog.OpenFile
        nameFilters: [i18nc("@item file type", "Tessera backups (*.json)")]
        onAccepted: { confirmRestore.url = selectedFile; confirmRestore.open() }
    }
    QtDialogs.MessageDialog {
        id: confirmRestore
        property url url
        title: i18nc("@title:window", "Restore From Backup?")
        text: i18nc("@info", "Your tiles and Tessera settings will be replaced with the ones in the backup.")
        informativeText: i18nc("@info", "A copy of how things are now is saved first, in ~/.local/share/tessera/backups.")
        buttons: QtDialogs.MessageDialog.Ok | QtDialogs.MessageDialog.Cancel
        onAccepted: {
            dialogs.report(actions.restoreFrom(url), i18nc("@info", "Restored. Your previous setup was saved in ~/.local/share/tessera/backups."))
            if (!dialogs.failed) dialogs.done()
        }
    }
    QtDialogs.MessageDialog {
        id: confirmStartOver
        title: i18nc("@title:window", "Start Over?")
        text: i18nc("@info", "Your tiles will be replaced with the starter layout (Productivity, Web and Media). Settings are kept.")
        informativeText: i18nc("@info", "A copy of how things are now is saved first, in ~/.local/share/tessera/backups.")
        buttons: QtDialogs.MessageDialog.Ok | QtDialogs.MessageDialog.Cancel
        onAccepted: dialogs.report(actions.startOver(), i18nc("@info", "Started over. Your previous tiles were saved in ~/.local/share/tessera/backups."))
    }
}
