import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Folder display modes: inline vs pop-up, one level vs nested.
TestCase {
    id: test
    name: "FolderModes"
    when: windowShown
    width: 1200; height: 800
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
    function folder(id, x, y, items, flat) {
        return Object.assign(t(id, x, y, "medium"), { type: "folder", name: "", count: flat.length,
                             preview: ["utilities-terminal"], items: items, children: flat })
    }
    // f: k1 + subfolder "sub" (s1, s2). One-level view shows k1, s1, s2.
    readonly property var layout: [
        { id: "g1", title: "", column: 0, rows: 2, width: 6, tiles: [
            t("a", 0, 0, "medium"),
            folder("f", 2, 0,
                   [t("k1", 0, 0, "medium"), folder("sub", 2, 0, [t("s1", 0, 0, "medium"), t("s2", 2, 0, "medium")],
                                                    [t("s1", 0, 0, "medium"), t("s2", 2, 0, "medium")])],
                   [t("k1", 0, 0, "medium"), t("s1", 2, 0, "medium"), t("s2", 4, 0, "medium")])
        ] }
    ]
    QtObject {
        id: model
        property bool manualPlacement: false
        property bool readOnly: false
        property bool ready: true
        property int tileCount: 5
        property var calls: []
        property var groups: test.layout
        function moveTile(id, g, before, col) { calls.push(["move", id, g, before]); return true }
        function placeTile(id, g, x, y, col) { calls.push(["place", id, g, x, y]); return true }
        function moveInFolder(id, f, before) { calls.push(["inFolder", id, f, before]); return true }
        function placeInFolder(id, f, x, y) { calls.push(["placeIn", id, f, x, y]); return true }
        function mergeTiles(a, b) { calls.push(["merge", a, b]); return true }
        function moveIntoFolder(a, f) { calls.push(["into", a, f]); return true }
        function previewMove() { return ({}) }
    }
    UI.Metrics { id: metrics }
    UI.TileArea { id: area; anchors.fill: parent; metrics: metrics; tileModel: model; maxColumns: 2 }

    function init() {
        model.calls = []
        area.folderPopup = false
        area.nestedFolders = false
        area.closeAllFolders()
        wait(20)
    }
    function named(item, name) {
        if (item.objectName === name) return item
        for (let child of item.children) { const f = named(child, name); if (f) return f }
        return null
    }
    function shownIds(container) {
        const out = []
        for (const c of container.children) if (c.isTileDelegate && c.visible) out.push(c.tileData.id)
        return out.sort()
    }
    function bandIds() {
        const gi = area.groupItems()[0]
        return area.tileItems().filter(i => i.inFolder).map(i => i.tileData.id).sort()
    }
    function popup() { return named(area, "folderPopup") }
    function popupIds() { return shownIds(named(popup(), "folderPopupGrid")) }
    function tileItem(id) { return area.allTileItems().find(i => i.tileData.id === id) }

    function test_inlineOneLevelShowsAllTilesFlat() {
        area.activate(model.groups[0].tiles[1])
        compare(area.openFolderId, "f")
        compare(bandIds(), ["k1", "s1", "s2"])
        verify(!popup().visible)
    }
    function test_inlineNestedOpensSubfolderInPopup() {
        area.nestedFolders = true
        area.activate(model.groups[0].tiles[1])
        compare(bandIds(), ["k1", "sub"], "subfolder shown as a folder tile")
        area.activate(tileItem("sub").tileData)
        tryVerify(() => popup().visible)
        compare(popupIds(), ["s1", "s2"])
        verify(named(popup(), "folderPopupBack").visible, "back button for a subfolder")
        area.closeFolder()                          // Esc / Back: one level up
        verify(!popup().visible)
        compare(area.openFolderId, "f", "the inline folder stays open")
        area.closeFolder()
        compare(area.openFolderId, "")
    }
    function test_popupModeOpensOverlay() {
        area.folderPopup = true
        area.activate(model.groups[0].tiles[1])
        compare(area.openFolderId, "", "no inline band in pop-up mode")
        tryVerify(() => popup().visible)
        compare(popupIds(), ["k1", "s1", "s2"])
        verify(!named(popup(), "folderPopupBack").visible)
        area.closeFolder()
        verify(!popup().visible)
    }
    function test_popupModeNested() {
        area.folderPopup = true
        area.nestedFolders = true
        area.activate(model.groups[0].tiles[1])
        compare(popupIds(), ["k1", "sub"])
        area.activate(tileItem("sub").tileData)
        compare(popupIds(), ["s1", "s2"])
        verify(named(popup(), "folderPopupBack").visible)
        area.closeFolder()
        compare(popupIds(), ["k1", "sub"], "back to the parent folder")
    }
    function dwellOver(srcId, targetId) {
        const src = tileItem(srcId), target = tileItem(targetId)
        area.startDrag(src.tileData, src, Qt.point(5, 5), "f")
        wait(20)
        area.updateDrag(target.mapToItem(null, target.width / 2, target.height / 2))
        wait(450)
    }
    function test_noSubfoldersInOneLevelMode() {
        area.activate(model.groups[0].tiles[1])
        dwellOver("k1", "s1")
        compare(area.mergeTargetId, "", "dropping on a tile inside a folder must not make a hidden subfolder")
        area.finishDrag()
        verify(model.calls.every(c => c[0] !== "merge"))
    }
    function test_subfoldersInNestedMode() {
        area.nestedFolders = true
        area.folderPopup = true
        area.activate(model.groups[0].tiles[1])
        area.activate(tileItem("sub").tileData)
        dwellOver("s1", "s2")
        compare(area.mergeTargetId, "s2")
        const popupY = popup().y
        area.updateDrag(area.lastScenePos)
        compare(popup().y, popupY, "the pop-up doesn't move while it grows under the drag")
        area.finishDrag()
        compare(model.calls[0], ["merge", "s1", "s2"])
    }
    function test_dragInsidePopup() {
        area.folderPopup = true
        area.activate(model.groups[0].tiles[1])
        const k1 = tileItem("k1"), s2 = tileItem("s2")
        area.startDrag(k1.tileData, k1, Qt.point(5, 5), "f")
        wait(20)
        area.updateDrag(s2.mapToItem(null, s2.width * 0.9, s2.height * 0.2))   // right edge of s2
        compare(area.hover.zone, "folder")
        compare(area.hover.folderId, "f")
        area.finishDrag()
        compare(model.calls[0], ["inFolder", "k1", "f", ""])
    }
    function test_dragOutOfPopupClosesItAndDropsInGroup() {
        area.folderPopup = true
        area.activate(model.groups[0].tiles[1])
        const k1 = tileItem("k1")
        area.startDrag(k1.tileData, k1, Qt.point(5, 5), "f")
        wait(20)
        const gi = area.groupItems()[0]
        area.updateDrag(gi.tilesItem.mapToItem(null, 5.5 * area.step, 1.5 * area.step))   // outside the popup
        tryVerify(() => !popup().visible, 1000, "popup gets out of the way")
        compare(area.hover.zone, "grid")
        area.finishDrag()
        compare(model.calls[0][0], "move")
        compare(model.calls[0][1], "k1")
    }
}
