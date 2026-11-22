// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

// The column beside the tiles sliding open and shut. With Tessera's own background the window
// stays at its full width and `reveal` (0 … 1) says how much of the column's room is drawn;
// `shownColumn` keeps the closing column on screen until it has slid away.
QtObject {
    id: slide
    property bool active: false        // sliding (own background); else the window resizes
    property bool animate: true        // off while the menu opens, and with reduced motion
    property string wanted: ""         // "list" | "places" | ""
    property int duration: Kirigami.Units.longDuration
    property string shownColumn: ""
    readonly property bool closing: active && wanted === "" && shownColumn !== ""
    property real reveal: active ? 0 : 1

    // Whether the column must open over the tiles (no room left to keep for it): the menu can't
    // get wider than maxWidth. widthFor(n) is the window width for n tile units with the current
    // chrome (which leaves the column's room out while overlaying). Switches when one more unit
    // wouldn't fit with the room, and back only when two more would, so it doesn't flip-flop.
    function overlayAfter(overlay, widthFor, units, room, maxWidth) {
        const withRoom = (n) => widthFor(n) + (overlay ? room : 0)
        if (!overlay) return withRoom(units + 1) > maxWidth
        return withRoom(units + 2) > maxWidth
    }
    // how much of the column's room isn't drawn yet (the window's right-hand part)
    function undrawn(room) { return active ? Math.round((1 - reveal) * room) : 0 }
    // how far the row with the column and tiles is moved left (the column comes out from under
    // the side bar). Not while the list or Places covers the tiles: nothing is beside them.
    function contentShift(room, covering) { return covering ? 0 : undrawn(room) }
    function target() { return !active || wanted !== "" ? 1 : 0 }
    function snap() {
        anim.stop()
        reveal = target()
        shownColumn = wanted
    }
    function update() {
        if (wanted !== "") shownColumn = wanted
        const to = target()
        if (!active || !animate || duration <= 0) { snap(); return }
        if (reveal === to) { anim.stop(); if (to === 0) shownColumn = ""; return }
        anim.stop()
        anim.from = reveal
        anim.to = to
        anim.duration = Math.max(1, Math.round(duration * Math.abs(to - reveal)))
        anim.start()
    }
    onWantedChanged: update()
    onActiveChanged: snap()
    property NumberAnimation anim: NumberAnimation {
        target: slide; property: "reveal"; easing.type: Easing.OutCubic
        onFinished: if (slide.wanted === "" && slide.reveal === 0) slide.shownColumn = ""
    }
}
