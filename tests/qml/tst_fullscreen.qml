import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Full-screen mode: opening, closing, and the panel-button click that closes it (the press
// deactivates the window first; the click must not open it again).
TestCase {
    id: test
    name: "FullScreenController"
    property real clock: 1000
    UI.FullScreenController { id: fs; enabled: true; now: () => test.clock }

    function init() { fs.enabled = true; fs.expanded = false; fs.closedAt = 0; test.clock = 1000 }
    function test_toggle() {
        fs.toggle()
        verify(fs.expanded)
        fs.toggle()
        verify(!fs.expanded)
    }
    function test_clickAfterFocusLossDoesntReopen() {
        fs.toggle()
        fs.windowDeactivated()          // pressing the panel button takes the focus away
        verify(!fs.expanded)
        test.clock += 150
        fs.toggle()                     // …then the click arrives
        verify(!fs.expanded, "stays closed")
        test.clock += 2000
        fs.toggle()
        verify(fs.expanded, "a later click opens it again")
    }
    function test_closeFromInside() {
        fs.toggle()
        fs.expanded = false             // launching an app, Esc: FullRepresentation.close()
        test.clock += 50
        fs.toggle()
        verify(fs.expanded, "closing from inside doesn't block the next click")
    }
    function test_offClosesIt() {
        fs.toggle()
        fs.enabled = false
        verify(!fs.expanded)
        fs.toggle()
        verify(!fs.expanded, "nothing opens while the mode is off")
    }
}
