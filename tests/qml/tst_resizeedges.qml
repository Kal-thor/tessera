import QtQuick
import QtTest
import "../../package/contents/ui" as UI

TestCase {
    id: test
    name: "ResizeEdges"
    width: 400; height: 300; visible: true
    when: windowShown
    property var asked: []
    UI.ResizeEdges {
        id: re
        width: 300; height: 200
        startResize: (e) => test.asked.push(e)
    }
    SignalSpy { id: started; target: re; signalName: "resizeStarted" }
    function init() { asked = []; re.active = Qt.TopEdge | Qt.RightEdge; started.clear() }
    function test_edgesFor() {
        compare(re.edgesFor(4, true), Qt.TopEdge | Qt.RightEdge, "bottom panel, menu on the left")
        compare(re.edgesFor(4, false), Qt.TopEdge | Qt.LeftEdge)
        compare(re.edgesFor(3, true), Qt.BottomEdge | Qt.RightEdge, "top panel")
        compare(re.edgesFor(5, true), Qt.RightEdge | Qt.BottomEdge, "left panel, near the top")
        compare(re.edgesFor(6, false), Qt.LeftEdge | Qt.TopEdge, "right panel, near the bottom")
    }
    function test_dragTheFreeEdges() {
        mousePress(re, 150, 2)                       // top edge
        mouseRelease(re, 150, 2)
        mousePress(re, 298, 100)                     // right edge
        mouseRelease(re, 298, 100)
        mousePress(re, 298, 2)                       // the corner
        mouseRelease(re, 298, 2)
        compare(asked, [Qt.TopEdge, Qt.RightEdge, Qt.TopEdge | Qt.RightEdge])
        compare(started.count, 3, "tells the menu a resize has started")
    }
    function test_notTheOthers() {
        mousePress(re, 2, 100); mouseRelease(re, 2, 100)        // left: by the screen edge
        mousePress(re, 150, 198); mouseRelease(re, 150, 198)    // bottom: by the panel
        mousePress(re, 150, 100); mouseRelease(re, 150, 100)    // the middle
        compare(asked, [])
        compare(started.count, 0)
        verify(!findChild(re, "gripLeft").visible)
        verify(findChild(re, "gripTop").visible)
    }
}
