// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// Keeps the tile area at its width while the menu resizes for the column beside it (the list
// or Places opening/closing): the window follows a moment later, and in between the tiles would
// be squeezed or stretched. Call resizeRequested() when the menu has asked for its new width
// and windowResized() on every size change: the first one after the request releases.
QtObject {
    id: freeze
    property bool enabled: true
    property string wantedColumn: ""
    property real currentWidth: 0       // the tile area's width (read when a change starts)
    property int timeoutMs: 600         // never stuck if the window doesn't change after all
    property bool frozen: false
    property bool armed: false
    property real frozenWidth: 0
    onWantedColumnChanged: {
        if (!enabled || currentWidth <= 0) return
        if (!frozen) frozenWidth = currentWidth
        frozen = true
        armed = false
        guard.restart()
    }
    function resizeRequested() { if (frozen) { armed = true; settle.restart() } }
    function windowResized() { if (frozen && armed) Qt.callLater(release) }
    function release() { frozen = false; armed = false; guard.stop(); settle.stop() }
    // asked for the width it already had: nothing will change
    property Timer settle: Timer { interval: 150; onTriggered: freeze.release() }
    property Timer guard: Timer { interval: freeze.timeoutMs; onTriggered: freeze.release() }
}
