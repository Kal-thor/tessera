import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Bug: dragging a tile from one group toward another froze the menu. Hovering past a group's
// right edge "widens" it; the wider column no longer fit, the column count dropped, every
// tile was rebuilt, and the dragged tile (which owns the pointer grab) went with it. The drag
// never finished: the ghost stayed and nothing worked until that tile was dragged again.
TestCase {
    id: test
    name: "CrossGroupDrag"
    when: windowShown
    width: 1000; height: 700
    visible: true
    function i18nc(c, t) { let s = t; for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i]); return s }
    function i18ncp(c, s1, s2, n) { return (n === 1 ? s1 : s2).replace("%1", n) }
    function t(id, x, y) {
        return { id: id, type: "app", key: id + ".desktop", name: id, iconName: "utilities-terminal", size: "medium",
                 x: x, y: y, w: 2, h: 2, color: "", image: "", installed: true, url: "", children: [], items: [],
                 preview: [], count: 0, arrange: "", manual: false }
    }
    QtObject {
        id: model
        property bool manualPlacement: false
        property bool readOnly: false
        property bool ready: true
        property int tileCount: 3
        property var calls: []
        property var groups: [
            { id: "g1", title: "Main", column: 0, rows: 2, width: 6, tiles: [test.t("a", 0, 0)] },
            { id: "g2", title: "", column: 1, rows: 4, width: 6, tiles: [test.t("b", 0, 0), test.t("c", 0, 2)] }
        ]
        function moveTile(id, g, before, col) { calls.push(["move", id, g, before]); return true }
        function placeTile(id, g, x, y, col) { calls.push(["place", id, g, x, y]); return true }
        function widenGroupAndDrop(id, g, w, x, y) { calls.push(["widen", id, g, w]); return true }
        function moveTileUnder(id, under) { calls.push(["under", id, under]); return true }
        function mergeTiles(a, b) { calls.push(["merge", a, b]); return true }
        function previewMove() { return ({}) }
    }
    UI.Metrics { id: metrics }
    UI.TileArea {
        id: area
        metrics: metrics
        tileModel: model
        maxColumns: 3
        height: parent.height
    }
    // the narrowest width where two 6-cell columns fit: widening the first by 2 cells
    // would push the second out
    function initTestCase() {
        let w = 200
        while (area.columns < 2 && w < 3000) { area.width = w; w += 4 }
        verify(area.columns === 2, "found a two-column width")
    }
    function tileItem(id) { return area.allTileItems().find(i => i.tileData.id === id) }

    function init() { model.calls = []; wait(20) }

    function test_widenHoverKeepsColumnsAndTheDraggedTile() {
        compare(area.columns, 2)
        const c = tileItem("c")
        let destroyed = false
        c.Component.destruction.connect(() => destroyed = true)
        // drag c with the real mouse, to just past Main's right edge
        mousePress(c, c.width / 2, c.height / 2)
        mouseMove(c, c.width / 2 - 20, c.height / 2, 30)
        mouseMove(c, c.width / 2 - 40, c.height / 2, 30)
        verify(area.drag !== null, "dragging")
        const g1 = area.groupItems()[0]
        const edge = g1.tilesItem.mapToItem(c, 6 * area.step + 4, area.step)
        mouseMove(c, edge.x, edge.y, 30)
        mouseMove(c, edge.x + 2, edge.y, 30)
        verify(area.hover && area.hover.widen, "hovering past the edge widens Main")
        compare(area.columns, 2, "no column drops out while dragging")
        verify(!destroyed, "the dragged tile survives")
        mouseRelease(c, edge.x + 2, edge.y)
        tryVerify(() => area.drag === null, 1000, "the drag finishes")
        compare(model.calls.length, 1, JSON.stringify(model.calls))
        compare(model.calls[0][0], "widen")
        compare(model.calls[0][1], "c")
    }
    function test_lostDragIsCancelledNotFrozen() {
        // safety net: if the dragged tile goes away anyway (the layout changed underneath),
        // the drag is cancelled instead of hanging
        const b = tileItem("b")
        mousePress(b, b.width / 2, b.height / 2)
        mouseMove(b, b.width / 2 - 20, b.height / 2, 30)
        mouseMove(b, b.width / 2 - 40, b.height / 2, 30)
        verify(area.drag !== null)
        const saved = model.groups
        model.groups = [saved[0]]           // its group goes away underneath (e.g. a change saved elsewhere)
        tryVerify(() => area.drag === null, 1000, "drag cancelled")
        verify(!area.hover && !area.preview)
        compare(model.calls.length, 0, "nothing was moved")
        mouseRelease(area, 10, 10)
        model.groups = saved
        wait(20)
        // and the next drag works
        const a = tileItem("a")
        mousePress(a, a.width / 2, a.height / 2)
        mouseMove(a, a.width / 2 + 20, a.height / 2, 30)
        mouseMove(a, a.width / 2 + 40, a.height / 2, 30)
        verify(area.drag !== null && area.drag.id === "a")
        mouseRelease(a, a.width / 2 + 40, a.height / 2)
        tryVerify(() => area.drag === null)
    }
}
