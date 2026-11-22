// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import Tessera.Native

// Power-user menu (right-click the panel button). Loaded through a Loader from
// main.qml so the widget still loads when the native module is missing.
QtObject {
    id: pu
    signal requestClose()

    function tool(id) { pu.requestClose(); Launcher.launchTool(id) }

    readonly property list<QtObject> actions: [
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Apps and software")
            icon.name: "plasmadiscover"
            visible: Launcher.canLaunchTool("apps")
            onTriggered: pu.tool("apps")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Power settings")
            icon.name: "preferences-system-power-management"
            visible: Launcher.canLaunchTool("power")
            onTriggered: pu.tool("power")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "System information")
            icon.name: "hwinfo"
            visible: Launcher.canLaunchTool("sysinfo")
            onTriggered: pu.tool("sysinfo")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu %1 is the disk tool's name", "Disks (%1)", Launcher.toolName("disks"))
            icon.name: "drive-harddisk"
            visible: Launcher.canLaunchTool("disks")
            onTriggered: pu.tool("disks")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "System Monitor")
            icon.name: "utilities-system-monitor"
            visible: Launcher.canLaunchTool("monitor")
            onTriggered: pu.tool("monitor")
        },
        PlasmaCore.Action { isSeparator: true },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Terminal")
            icon.name: "utilities-terminal"
            onTriggered: pu.tool("terminal")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "File manager")
            icon.name: "system-file-manager"
            visible: Launcher.canLaunchTool("files")
            onTriggered: pu.tool("files")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Settings")
            icon.name: "preferences-system"
            visible: Launcher.canLaunchTool("settings")
            onTriggered: pu.tool("settings")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Run…")
            icon.name: "system-run"
            onTriggered: pu.tool("run")
        },
        PlasmaCore.Action { isSeparator: true },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Lock")
            icon.name: "system-lock-screen"
            visible: Session.canLock
            onTriggered: { pu.requestClose(); Session.lock() }
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Sign out…")
            icon.name: "system-log-out"
            visible: Session.canLogout
            onTriggered: { pu.requestClose(); Session.requestLogout() }
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Sleep")
            icon.name: "system-suspend"
            visible: Session.canSuspend
            onTriggered: { pu.requestClose(); Session.suspend() }
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Restart…")
            icon.name: "system-reboot"
            visible: Session.canReboot
            onTriggered: { pu.requestClose(); Session.requestReboot() }
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Shut down…")
            icon.name: "system-shutdown"
            visible: Session.canShutdown
            onTriggered: { pu.requestClose(); Session.requestShutdown() }
        },
        PlasmaCore.Action { isSeparator: true }
    ]
}
