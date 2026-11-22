import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// While the menu widens or narrows for the list / Places column, the tiles keep their width
// (no squeeze or stretch for a frame); released once the window has followed.
TestCase {
    id: test
    name: "TileFreeze"
    UI.TileFreeze { id: f; currentWidth: 600; timeoutMs: 300 }
    function init() { f.release(); f.currentWidth = 600 }
    function test_columnChangeFreezes() {
        verify(!f.frozen)
        f.wantedColumn = "list"
        verify(f.frozen, "frozen as soon as the column is wanted")
        compare(f.frozenWidth, 600, "at the width it had")
        f.currentWidth = 300                     // the layout would squeeze it now
        compare(f.frozenWidth, 600, "kept")
        f.windowResized()                        // some other size change first (not ours)
        wait(50)
        verify(f.frozen, "only the resize that follows the menu's own request counts")
        f.resizeRequested()                      // the menu asked for its new width
        f.windowResized()                        // ...and the window has it: done
        tryVerify(() => !f.frozen, 200)
        f.wantedColumn = ""
        verify(f.frozen)
    }
    function test_noResizeNeeded() {
        f.wantedColumn = "list"
        f.resizeRequested()                      // asked, but the width was already right
        tryVerify(() => !f.frozen, 400, "released soon even without a size change")
        f.wantedColumn = ""
        f.release()
    }
    function test_timeoutReleases() {
        f.wantedColumn = "places"
        verify(f.frozen)
        tryVerify(() => !f.frozen, 1000, "never stuck")
    }
    function test_disabled() {
        f.enabled = false
        f.wantedColumn = "list"
        verify(!f.frozen, "nothing to keep (e.g. the menu isn't shown)")
        f.enabled = true
        f.wantedColumn = ""
    }
}
