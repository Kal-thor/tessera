// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

// The highlight colour from Settings → Appearance, for a control whose own (theme) hover
// and selection drawing can't be recoloured: hides the theme's and draws this instead.
// With `colour` null nothing changes.
//
// `flat` (Settings → Appearance → Buttons and rows: Tessera): the control gets no theme frame at
// all and this draws hover and selection, in the theme's highlight colour unless one is chosen.
// The theme's frames are made per control and Plasma has every item re-read its theme each time
// the menu opens, so leaving them out makes opening faster. Read when the control is made: the
// menu is rebuilt when the setting changes (main.qml).
//
// "Theme highlight" is `flat` plus shared theme frames (see SharedHighlights).
Rectangle {
    id: overlay
    required property Item control
    property var colour: null
    property bool flat: false
    readonly property color drawn: colour ? colour : Kirigami.Theme.highlightColor
    readonly property bool strong: !!(control.highlighted || control.down || control.checked || control.visualFocus)
    // "Theme highlight" style: the menu's shared theme frames (SharedHighlights) draw hover and
    // selection instead, unless a highlight colour is chosen. Found from the control's
    // ancestors (`sharedHighlights`), once it's in the menu.
    property var host: null
    property bool hostSearched: false
    readonly property bool shared: host !== null && colour === null
    readonly property string kind: control.flat !== undefined ? "button" : "row"
    readonly property bool sharedHover: shared && control.hovered && control.enabled
    readonly property bool sharedStrong: shared && strong
    function findHost() {
        if (!flat || hostSearched) return
        for (let p = control.parent; p; p = p.parent) {
            if (p.sharedHighlights !== undefined) {
                hostSearched = true
                host = p.sharedHighlights
                return
            }
        }
    }
    onSharedHoverChanged: if (host) host.setHover(control, kind, sharedHover)
    onSharedStrongChanged: if (host) host.setStrong(control, kind, sharedStrong)
    Component.onCompleted: { findHost(); if (!hostSearched) Qt.callLater(findHost) }
    Component.onDestruction: if (host) { host.setHover(control, kind, false); host.setStrong(control, kind, false) }
    Connections {   // a delegate put in the menu later: look again when it's first used
        target: overlay.control
        enabled: overlay.flat && !overlay.hostSearched
        function onHoveredChanged() { overlay.findHost() }
    }

    anchors.fill: parent
    z: -1
    radius: Kirigami.Units.cornerRadius
    visible: (colour !== null || (flat && !shared)) && (strong || control.hovered)
    color: Qt.alpha(drawn, strong ? 0.45 : 0.22)
    border.width: control.visualFocus ? 1 : 0
    border.color: drawn
    Binding { target: overlay.control.background; property: "opacity"; value: 0; when: overlay.colour !== null && overlay.control.background !== null }
    // set before the control makes its default background, so that one is never made
    Binding { target: overlay.control; property: "background"; value: null; when: overlay.flat; restoreMode: Binding.RestoreNone }
}
