// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // Must match TESSERA_NATIVE_API of the compiled module.
    readonly property int requiredNativeApi: 1
    // true while an app/search result is being dragged out of the menu
    property bool menuDragActive: false

    IconChoices { id: iconChoices }
    // the same icon as the button (tooltips, the widget's own settings)
    Plasmoid.icon: {
        const s = iconChoices.source(Plasmoid.configuration.buttonIcon, Plasmoid.configuration.icon, false)
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.slice(7)) : s
    }
    preferredRepresentation: compactRepresentation
    // Full-screen mode (Settings → General / the side bar): the menu opens in its own
    // full-screen window instead of the popup
    readonly property bool fullScreenMode: Plasmoid.configuration.fullScreen
    preloadFullRepresentation: !fullScreenMode      // keep the popup ready: opens instantly
    activationTogglesExpanded: !fullScreenMode      // Meta toggles (full screen: onActivated)
    expandedOnDragHover: !fullScreenMode
    // the panel button, Meta, drag-hover
    function toggleMenu() { if (fullScreenMode) fullScreen.toggle(); else expanded = !expanded }
    function openMenu() { if (fullScreenMode) { if (!fullScreen.expanded) fullScreen.toggle() } else expanded = true }
    // the side bar's switch: into full screen from the popup, or back
    function switchMode() {
        const goFull = !fullScreenMode
        Plasmoid.configuration.fullScreen = goFull
        if (goFull) { expanded = false; Qt.callLater(() => fullScreen.expanded = true) }
        else { fullScreen.expanded = false; Qt.callLater(() => { root.expanded = true }) }
    }
    onExpandedChanged: () => { if (root.expanded && root.fullScreenMode) { root.expanded = false; root.openMenu() } }
    FullScreenController {
        id: fullScreen
        enabled: root.fullScreenMode
        menuDragActive: root.menuDragActive
        onSwitchModeRequested: root.switchMode()
    }
    Connections {
        target: Plasmoid
        function onActivated() { if (root.fullScreenMode) fullScreen.toggle() }
    }
    // the window itself (layer shell + the native module): loaded only in full-screen mode
    Loader {
        active: root.fullScreenMode
        Component.onCompleted: setSource("FullScreenWindow.qml", { controller: fullScreen })
    }
    hideOnWindowDeactivate: true
    toolTipMainText: Plasmoid.title
    toolTipSubText: ""

    compactRepresentation: CompactButton {}

    // Layouts per Activity (switches layoutId when the Activity changes). Needs the native module.
    Loader { source: "ActivityLayoutChooser.qml" }

    // The Meta key ("Meta key: Opens Tessera"). Loaded separately: needs the native module.
    Loader { source: "MetaKeyActivation.qml" }

    // Power-user menu on the panel button (Win+X style). Empty if the native module is missing.
    Loader {
        id: powerUser
        source: "PowerUserActions.qml"
    }
    Connections {
        target: powerUser.item
        function onRequestClose() { root.expanded = false; fullScreen.expanded = false }
    }
    Plasmoid.contextualActions: powerUser.item ? powerUser.item.actions : []

    fullRepresentation: Item {
        id: wrapper
        readonly property Item content: mainLoader.item
        Layout.minimumWidth: content ? content.Layout.minimumWidth : Kirigami.Units.gridUnit * 24
        Layout.minimumHeight: content ? content.Layout.minimumHeight : Kirigami.Units.gridUnit * 16
        Layout.maximumWidth: content ? content.Layout.maximumWidth : Infinity
        Layout.preferredWidth: content ? content.Layout.preferredWidth : Kirigami.Units.gridUnit * 30
        Layout.preferredHeight: content ? content.Layout.preferredHeight : Kirigami.Units.gridUnit * 30

        // Probe the compiled module separately so a missing/mismatched native
        // part shows instructions instead of a broken popup (KDE Store case).
        Loader {
            id: probe
            source: "NativeProbe.qml"
            asynchronous: false
        }
        readonly property string nativeProblem: probe.status === Loader.Error || !probe.item ? "missing"
            : probe.item.apiVersion !== root.requiredNativeApi ? "mismatch" : ""

        Loader {
            id: mainLoader
            anchors.fill: parent
            active: wrapper.nativeProblem === ""
            Component.onCompleted: setSource("FullRepresentation.qml", { plasmoidItem: root })
            // Settings that are read when the controls are made (Buttons and rows): build the
            // menu again, now if it's closed, else once it closes
            property string builtStyle: Plasmoid.configuration.controlStyle
            property bool rebuildPending: false
            function rebuild() {
                rebuildPending = false
                builtStyle = Plasmoid.configuration.controlStyle
                setSource("")
                setSource("FullRepresentation.qml", { plasmoidItem: root })
            }
            Connections {
                target: Plasmoid.configuration
                function onControlStyleChanged() {
                    if (Plasmoid.configuration.controlStyle === mainLoader.builtStyle) return
                    if (root.expanded) mainLoader.rebuildPending = true
                    else mainLoader.rebuild()
                }
            }
            Connections {
                target: root
                function onExpandedChanged() { if (!root.expanded && mainLoader.rebuildPending) Qt.callLater(mainLoader.rebuild) }
            }
        }
        Loader {
            anchors.fill: parent
            active: wrapper.nativeProblem !== "" || mainLoader.status === Loader.Error
            sourceComponent: NativeMissing {
                problem: wrapper.nativeProblem || "broken"
                nativeApi: probe.item ? probe.item.apiVersion : -1
                requiredApi: root.requiredNativeApi
            }
        }
    }
}
