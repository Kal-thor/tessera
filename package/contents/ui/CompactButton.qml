// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import QtQuick.Layouts

MouseArea {
    id: compact
    hoverEnabled: true
    activeFocusOnTab: true
    property bool wasExpanded: false

    Accessible.name: Plasmoid.title
    Accessible.description: i18nc("@info:tooltip", "Open the start menu")
    Accessible.role: Accessible.Button

    onPressed: wasExpanded = root.expanded
    onClicked: if (root.fullScreenMode) root.toggleMenu(); else root.expanded = !wasExpanded
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Enter || event.key === Qt.Key_Return || event.key === Qt.Key_Select) {
            root.toggleMenu()
            event.accepted = true
        }
    }

    // Drag something over the button: open the menu so it can be dropped on the
    // tiles (Plasma's built-in expandedOnDragHover only covers the default button).
    // Dropping on the button itself pins it at the end.
    DropArea {
        anchors.fill: parent
        onEntered: (ev) => { ev.accept(Qt.CopyAction); hoverOpen.restart() }
        onExited: hoverOpen.stop()
        onDropped: (ev) => {
            hoverOpen.stop()
            const ids = ev.formats.indexOf("application/x-tessera-app") >= 0 ? [ev.getDataAsString("application/x-tessera-app")] : []
            const task = ev.formats.indexOf("text/x-orgkdeplasmataskmanager_taskurl") >= 0 ? ev.getDataAsString("text/x-orgkdeplasmataskmanager_taskurl") : ""
            const urls = ids.length ? [] : task ? [task] : (ev.hasUrls ? ev.urls.slice(0, 50) : [])
            if (pinner.item && pinner.item.pinDropped(ids, urls, task !== "").length > 0) ev.accept(Qt.CopyAction)
        }
    }
    Timer { id: hoverOpen; interval: Kirigami.Units.longDuration * 2 + 250; onTriggered: root.openMenu() }
    Loader { id: pinner; source: "DropPinner.qml" }

    IconChoices {
        id: icons
        // the panel's colours: the "Theme colours" icon follows the global theme and accent
        accent: compact.Kirigami.Theme.highlightColor
        text: compact.Kirigami.Theme.textColor
        base: compact.Kirigami.Theme.backgroundColor
    }
    // Settings → General → Panel button label: text beside the icon on horizontal panels
    readonly property bool horizontalPanel: Plasmoid.formFactor !== PlasmaCore.Types.Vertical
    Layout.minimumWidth: horizontalPanel ? buttonLayout.wantedWidth : -1
    Layout.preferredWidth: horizontalPanel ? buttonLayout.wantedWidth : -1
    Layout.maximumWidth: horizontalPanel ? buttonLayout.wantedWidth : -1
    PanelLabel {
        id: buttonLayout
        anchors.fill: parent
        text: Plasmoid.configuration.buttonLabel
        horizontal: compact.horizontalPanel
        TesseraIcon {
            objectName: "buttonIcon"
            anchors.fill: parent
            source: icons.source(Plasmoid.configuration.buttonIcon, Plasmoid.configuration.icon, Plasmoid.configuration.buttonIconSymbolic,
                                 Plasmoid.configuration.buttonIconPalette, Plasmoid.configuration.buttonIconColors)
            isMask: icons.isMask(Plasmoid.configuration.buttonIcon, Plasmoid.configuration.buttonIconSymbolic)
            color: Kirigami.Theme.textColor
            active: compact.containsMouse || compact.activeFocus
        }
    }
}
