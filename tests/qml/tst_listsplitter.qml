import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../../package/contents/ui" as UI

// The bar between an always-shown app list and the tiles resizes the list.
TestCase {
    id: test
    name: "ListSplitter"
    when: windowShown
    width: 900; height: 400; visible: true
    function i18nc(c, t) { return t }

    UI.Metrics { id: m }
    readonly property int unit: Kirigami.Units.gridUnit
    function test_widthSetting() {
        m.listWidthSetting = 0
        compare(m.listWidth, unit * 15, "unset: the standard width")
        m.listWidthSetting = unit * 20
        compare(m.listWidth, unit * 20)
        m.listWidthSetting = 5
        compare(m.listWidth, m.minListWidth, "never narrower than the minimum")
        m.listWidthSetting = 100000
        compare(m.listWidth, m.maxListWidth, "nor wider than the maximum")
        m.listWidthSetting = unit * 20
        m.appCategories = true
        compare(m.listWidth, unit * 20 + m.categoryWidth, "the category column comes on top")
        m.appCategories = false
        m.listWidthSetting = 0
    }

    Item {
        id: row
        width: 900; height: 400
        Rectangle { id: list; width: m.listWidth; height: 400; color: "#333" }
        UI.ListSplitter {
            id: splitter
            metrics: m
            x: list.width; height: 400
        }
    }
    SignalSpy { id: committed; target: splitter; signalName: "committed" }
    function test_dragResizes() {
        m.listWidthSetting = 0
        committed.clear()
        const start = m.listWidth
        verify(splitter.width >= 4 && splitter.width <= 12, "a thin bar")
        const x0 = splitter.x + splitter.width / 2      // in the row: fixed while the bar moves
        mousePress(row, x0, 200)
        for (let i = 1; i <= 10; ++i) mouseMove(row, x0 + i * 8, 200, 10)
        tryVerify(() => m.listWidth > start + 40, 1000, "follows the pointer " + m.listWidth)
        compare(committed.count, 0, "saved only when let go")
        mouseRelease(row, x0 + 80, 200)
        compare(committed.count, 1)
        compare(committed.signalArguments[0][0], m.listWidthSetting)
        verify(Math.abs(m.listWidthSetting - (start + 80)) <= 4, "about 80 px wider: " + m.listWidthSetting)
    }
    function test_dragClamps() {
        m.listWidthSetting = 0
        const x0 = splitter.x + splitter.width / 2
        mousePress(row, x0, 200)
        for (let i = 1; i <= 10; ++i) mouseMove(row, x0 - i * 30, 200, 10)
        mouseRelease(row, x0 - 300, 200)
        compare(m.listWidth, m.minListWidth)
    }
    function test_doubleClickResets() {
        m.listWidthSetting = unit * 25
        committed.clear()
        mouseDoubleClickSequence(splitter, splitter.width / 2, 200)
        compare(m.listWidthSetting, 0)
        compare(committed.signalArguments[committed.count - 1][0], 0, "back to the standard width")
    }
    function test_cursorAndHover() {
        compare(splitter.cursorShape, Qt.SplitHCursor)
        const line = splitter.children.find(c => c.objectName === "splitterLine")
        verify(line)
        const idle = line.opacity
        mouseMove(splitter, splitter.width / 2, 100)
        tryVerify(() => line.opacity > idle, 1000, "shows itself under the pointer")
    }
}
