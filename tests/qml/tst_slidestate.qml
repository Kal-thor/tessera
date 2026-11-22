import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Sliding the list / Places column open inside a window that stays at full width.
TestCase {
    id: test
    name: "SlideState"
    UI.SlideState { id: s; duration: 120 }
    function init() { s.active = true; s.animate = true; s.wanted = ""; s.snap() }
    function test_opensAndCloses() {
        compare(s.reveal, 0)
        compare(s.shownColumn, "")
        s.wanted = "list"
        compare(s.shownColumn, "list", "the column is there from the start")
        verify(s.reveal < 1, "and slides open")
        tryCompare(s, "reveal", 1, 1000)
        s.wanted = ""
        compare(s.shownColumn, "list", "still drawn while it slides shut")
        verify(s.closing)
        tryCompare(s, "reveal", 0, 1000)
        tryCompare(s, "shownColumn", "", 500, "then gone")
        verify(!s.closing)
    }
    function test_switchingColumnsWhileOpen() {
        s.wanted = "list"; tryCompare(s, "reveal", 1, 1000)
        s.wanted = "places"
        compare(s.shownColumn, "places", "one column replaces the other, no slide")
        compare(s.reveal, 1)
    }
    function test_reopenWhileClosing() {
        s.wanted = "list"; tryCompare(s, "reveal", 1, 1000)
        s.wanted = ""
        wait(30)
        s.wanted = "places"
        compare(s.shownColumn, "places")
        verify(!s.closing)
        tryCompare(s, "reveal", 1, 1000)
    }
    function test_noAnimation() {
        s.animate = false
        s.wanted = "list"
        compare(s.reveal, 1, "jumps when not animating (opening the menu, reduced motion)")
        s.wanted = ""
        compare(s.reveal, 0)
        compare(s.shownColumn, "")
    }
    function test_inactive() {
        s.active = false
        s.wanted = ""
        compare(s.reveal, 1, "not sliding: the window does the resizing, nothing hidden")
        compare(s.shownColumn, "")
        s.wanted = "list"
        compare(s.shownColumn, "list")
    }
    function test_overlayWhenTooWide() {
        // window width = 100 chrome + 50 per unit (+ the 300 column room unless overlaying)
        const withRoomChrome = (n) => 400 + 50 * n
        const noRoomChrome = (n) => 100 + 50 * n
        verify(!s.overlayAfter(false, withRoomChrome, 10, 300, 1000), "900 + 50 fits")
        verify(s.overlayAfter(false, withRoomChrome, 12, 300, 1000), "1000 + 50 doesn't: the column overlays")
        verify(s.overlayAfter(true, noRoomChrome, 12, 300, 1000), "stays while big")
        verify(s.overlayAfter(true, noRoomChrome, 11, 300, 1000), "not back after one unit (no flip-flop)")
        verify(!s.overlayAfter(true, noRoomChrome, 10, 300, 1000), "back once two more units fit with the room")
    }
    // live bug: while searching (the list over the tiles) the content stayed moved left by the
    // column's room, so the search box's text was hidden under the side bar
    function test_noShiftWhileCovering() {
        s.wanted = ""
        compare(s.undrawn(300), 300, "closed: that much of the window isn't drawn")
        compare(s.contentShift(300, false), 300, "and the tiles' row is moved left by it")
        compare(s.contentShift(300, true), 0, "something over the tiles: nothing moved")
        s.wanted = "list"; tryCompare(s, "reveal", 1, 1000)
        compare(s.undrawn(300), 0)
        compare(s.contentShift(300, false), 0)
        s.active = false
        compare(s.contentShift(300, false), 0, "not sliding: never moved")
        compare(s.undrawn(300), 0)
    }
}
