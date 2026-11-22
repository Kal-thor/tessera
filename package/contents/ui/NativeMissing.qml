// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras

Item {
    property string problem: "missing"
    property int nativeApi: -1
    property int requiredApi: 1

    PlasmaExtras.PlaceholderMessage {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 4
        iconName: "dialog-warning"
        text: problem === "mismatch" ? i18nc("@info", "Tessera's native component is the wrong version")
            : problem === "broken" ? i18nc("@info", "Tessera could not start")
            : i18nc("@info", "Tessera's native component is not installed")
        explanation: problem === "mismatch"
                ? i18nc("@info", "This widget needs native API %1, but version %2 is installed. Update both parts to the same release.", requiredApi, nativeApi)
            : problem === "broken"
                ? i18nc("@info", "The interface failed to load. Please report this with the output of \"journalctl --user -b | grep tessera\".")
                : i18nc("@info", "The KDE Store can only install the widget's interface. The compiled part comes from your distribution's package (for example the AUR package \"tessera\") or a source build.")
        helpfulAction: Kirigami.Action {
            icon.name: "internet-services"
            text: i18nc("@action:button", "Installation instructions")
            onTriggered: Qt.openUrlExternally("https://github.com/Kal-thor/tessera#installation")
        }
    }
}
