import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Right-to-left: the tile canvas is mirrored (first group and first cell on the right),
// while tiles and text read normally; drag and keyboard follow what you see.
TestCase {
    id: test
    name: "RightToLeft"
    when: windowShown
    width: 1400; height: 800
    visible: true
    function i18nc(context, text) {
        let s = text
        for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i])
        return s
    }
    function i18ncp(context, singular, plural, count) {
        let s = (count === 1 ? singular : plural).replace("%1", count)
        for (let i = 4; i < arguments.length; ++i) s = s.replace("%" + (i - 2), arguments[i])
        return s
    }
    function t(id, x, y, size) {
        const w = size === "small" ? 1 : size === "medium" ? 2 : 4
        const h = size === "large" ? 4 : size === "small" ? 1 : 2
        return { id: id, type: "app", key: id + ".desktop", name: id, iconName: "utilities-terminal", size: size,
                 x: x, y: y, w: w, h: h, color: "", image: "", installed: true, url: "", children: [], items: [],
                 preview: [], count: 0, arrange: "", manual: false }
    }
    QtObject {
        id: model
        property bool manualPlacement: true
        property bool readOnly: false
        property bool ready: true
        property int tileCount: 3
        property var calls: []
        property var groups: [
            { id: "g1", title: "Main", column: 0, rows: 2, width: 6, tiles: [t("a", 0, 0, "medium"), t("b", 2, 0, "medium")] },
            { id: "g2", title: "Other", column: 1, rows: 2, width: 6, tiles: [t("z", 0, 0, "medium")] }
        ]
        function moveTile(id, g, before, col) { calls.push(["move", id, g, before]); return true }
        function placeTile(id, g, x, y, col) { calls.push(["place", id, g, x, y]); return true }
        function nudgeTile(id, dir, push) { calls.push(["nudge", id, dir, push]); return true }
        function mergeTiles(a, b) { calls.push(["merge", a, b]); return true }
        function previewMove() { return ({}) }
    }
    UI.Metrics { id: metrics }
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: true
        LayoutMirroring.childrenInherit: true
        UI.TileArea { id: area; anchors.fill: parent; metrics: metrics; tileModel: model; maxColumns: 3 }
    }
    function init() { model.calls = []; model.manualPlacement = true }
    function item(id) { return area.tileItems().find(i => i.tileData.id === id) }
    function sceneX(it, x) { return it.mapToItem(null, x, 0).x }

    function test_mirroredPlacement() {
        verify(area.mirrored)
        const a = item("a"), b = item("b"), z = item("z")
        verify(sceneX(a, 0) > sceneX(b, 0), "first cell is on the right")
        verify(sceneX(z, 0) < sceneX(b, 0), "second column of groups is to the left")
        verify(sceneX(a, a.width) > area.width * 0.6, "tiles start near the right edge")
    }
    function test_tilesNotMirrored() {
        const a = item("a")
        verify(sceneX(a, a.width) > sceneX(a, 0), "tile contents read normally")
        const header = area.groupItems()[0]
        let title = null
        const find = (it) => { if (it.text === "Main") title = it; for (const c of it.children) find(c) }
        find(header)
        verify(title, "group title")
        verify(sceneX(title, title.width) > sceneX(title, 0), "group title reads normally")
    }
    function test_dropWhereYouSee() {
        const a = item("a"), b = item("b")
        // drag b to the right half of where a is shown: in RTL that's a's start (cell 0)
        area.startDrag(b.tileData, b, Qt.point(5, 5), "")
        wait(20)
        const p = a.mapToItem(null, a.width - 10, 10)
        area.updateDrag(p)
        compare(area.hover.zone, "grid")
        compare(area.hover.cx, 0, "a's visual right edge is its first cell")
        area.finishDrag()
    }
    function test_ctrlArrowsFollowWhatYouSee() {
        const b = item("b")
        b.forceActiveFocus()
        keyClick(Qt.Key_Left, Qt.ControlModifier)           // visually left = logically right
        compare(model.calls[0], ["nudge", "b", "right", false])
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        compare(model.calls[1], ["nudge", "b", "left", false])
    }
    function test_arrowFocusFollowsWhatYouSee() {
        item("a").forceActiveFocus()
        keyClick(Qt.Key_Left)                                // a is rightmost; b is to its left
        compare(area.focusedTileId, "b")
    }
}
