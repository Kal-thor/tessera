import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Rows that can be dragged out (All apps, search) must still launch on a click, once.
TestCase {
    id: test
    name: "AppDragSource"
    when: windowShown
    width: 400; height: 300; visible: true
    function i18nc(c, t) { return t }
    property bool menuDragActive: false     // what AppDragSource reports to the menu (root.menuDragActive)
    readonly property var root: test
    UI.AppRow { id: row; width: 300; storageId: "org.kde.kate.desktop"; name: "Kate"; comment: "Text editor" }
    SignalSpy { id: launched; target: row; signalName: "launch" }
    function find(item, pred) {
        if (pred(item)) return item
        for (const c of item.children) { const f = find(c, pred); if (f) return f }
        return null
    }
    function test_clickLaunchesOnce() {
        launched.clear()
        mouseClick(row, 150, row.height / 2)
        compare(launched.count, 1)
        compare(launched.signalArguments[0][0], "org.kde.kate.desktop")
        mouseClick(row, 20, row.height / 2)
        compare(launched.count, 2, "anywhere on the row")
    }
    function test_keyboardStillLaunches() {
        launched.clear()
        row.forceActiveFocus()
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(launched.count, 2)
    }
    function test_dragStillStarts() {
        launched.clear()
        const src = find(row, i => i.hasOwnProperty("dragging") && i.hasOwnProperty("storageId"))
        verify(src)
        mousePress(row, 50, row.height / 2)
        for (let i = 1; i <= 10; ++i) mouseMove(row, 50 + i * 6, row.height / 2 + i * 2, 10)
        tryVerify(() => src.dragging, 1000, "dragging")
        mouseRelease(row, 110, row.height / 2 + 20)
        compare(launched.count, 0, "a drag is not a click")
    }
}
