import QtQuick
import QtTest
import Tessera.Native
import "../../package/contents/ui" as UI
import "../../package/contents/ui/tilenav.js" as Nav

TestCase {
    id: test
    name: "TileKeyboard"
    when: windowShown
    width: 1200; height: 800
    visible: true
    function i18nc(context, text) { return text.replace("%1", arguments[2]) }
    function i18ncp(context, singular, plural, count) { return count === 1 ? singular : plural }

    // ---- pure spatial navigation ----
    // a(0,0 2x2)  b(2,0 1x1)  c(3,0 1x1)
    //             d(2,1 1x1)
    // e(0,2 4x2)
    readonly property var rects: [
        { id: "a", x: 0, y: 0, w: 2, h: 2 }, { id: "b", x: 2, y: 0, w: 1, h: 1 },
        { id: "c", x: 3, y: 0, w: 1, h: 1 }, { id: "d", x: 2, y: 1, w: 1, h: 1 },
        { id: "e", x: 0, y: 2, w: 4, h: 2 }
    ]
    function test_nav_data() {
        return [
            { tag: "a right", from: "a", dir: "right", want: "b" },
            { tag: "b right", from: "b", dir: "right", want: "c" },
            { tag: "b down", from: "b", dir: "down", want: "d" },
            { tag: "d left", from: "d", dir: "left", want: "a" },
            { tag: "d down", from: "d", dir: "down", want: "e" },
            { tag: "e up", from: "e", dir: "up", want: "a" },
            { tag: "c right edge", from: "c", dir: "right", want: "" },
            { tag: "a up edge", from: "a", dir: "up", want: "" }
        ]
    }
    function test_nav(data) {
        compare(Nav.pick(rects.find(r => r.id === data.from), rects, data.dir), data.want)
    }

    // ---- key handling on the real TileArea ----
    UI.Metrics { id: metrics }
    function t(id, x, y, size) {
        const w = size === "small" ? 1 : size === "medium" ? 2 : 4
        const h = size === "large" ? 4 : size === "small" ? 1 : 2
        return { id: id, type: "app", key: id + ".desktop", name: id, iconName: "utilities-terminal", size: size,
                 x: x, y: y, w: w, h: h, color: "", image: "", installed: true, url: "", children: [], preview: [], count: 0 }
    }
    QtObject {
        id: model
        property bool manualPlacement: false
        property bool readOnly: false
        property bool ready: true
        property int tileCount: 4
        property var calls: []
        property var groups: [
            { id: "g1", title: "", column: 0, rows: 2, width: 6, tiles: [test.t("a", 0, 0, "medium"), test.t("b", 2, 0, "small"), test.t("c", 3, 0, "small")] },
            { id: "g2", title: "", column: 0, rows: 2, width: 6, tiles: [test.t("z", 0, 0, "medium")] }
        ]
        function moveTile(id, groupId, beforeId, column) { calls.push(groupId ? ["move", id, groupId, beforeId] : ["move", id, "", beforeId, column]); return true }
        function placeTile(id, groupId, x, y, column) { calls.push(["place", id, groupId, x, y]); return true }
        function resizeTile(id, size) { calls.push(["resize", id, size]) }
        function moveTileUnder(id, anchor) { calls.push(["under", id, anchor]); return true }
        function widenGroupAndDrop(id, groupId, width, x, y) { calls.push(["widen", id, groupId, width, x, y]); return true }
        function setGroupWidths(map) { calls.push(["widths", map]); return true }
        function setGroupWidth(id, w) { calls.push(["width", id, w]); return true }
        function setFolderTitle(id, title) { calls.push(["folderTitle", id, title]); return true }
        function moveInFolder(id, folder, before) { calls.push(["inFolder", id, folder, before]); return true }
        function placeInFolder(id, folder, x, y) { calls.push(["placeIn", id, folder, x, y]); return true }
        function setFolderArrangement(id, mode) { calls.push(["arrange", id, mode]); return true }
        function setFolderWidth(id, w) { calls.push(["folderWidth", id, w]); return true }
        function nudgeTile(id, dir, push) { calls.push(["nudge", id, dir, push]); return true }
        property bool canUndo: true
        property bool canRedo: true
        function undo() { calls.push(["undo"]); return true }
        function redo() { calls.push(["redo"]); return true }
        function setFolderHeight(id, h) { calls.push(["folderHeight", id, h]); return true }
        function growFolderAndDrop(id, folder, h, x, y, before) { calls.push(["growFolder", id, folder, h, x, y]); return true }
        function widenFolderAndDrop(id, folder, w, x, y, before) { calls.push(["widenFolder", id, folder, w, x, y]); return true }
        function setLiveEnabled(id, on) { calls.push(["live", id, on]); return true }
        function mergeTiles(a, b) { calls.push(["merge", a, b]); return true }
        function moveIntoFolder(a, f) { calls.push(["into", a, f]); return true }
        property bool applyGroupMoves: false
        function moveGroup(g, col, before) {
            calls.push(["moveGroup", g, col, before])
            // like the real model: the groups are rebuilt during the call
            if (applyGroupMoves) groups = groups.map(x => x.id === g ? Object.assign({}, x, { column: col }) : x)
            return true
        }
        property int previewCalls: 0
        property var placeCalls: []
        // pretend: placing anything at (0, 0) pushes a two rows down
        function previewPlace(id, groupId, x, y) {
            placeCalls.push([id, groupId, x, y])
            return x === 0 && y === 0 ? ({ [id]: { x: 0, y: 0 }, a: { x: 0, y: 2 } }) : ({})
        }
        // pretend: moving anything before "a" pushes a one row down
        function previewMove(id, groupId, beforeId, underId) {
            previewCalls++
            return beforeId === "a" ? ({ [id]: { x: 0, y: 0 }, a: { x: 0, y: 1 } }) : ({})
        }
    }
    FocusScope {   // like the popup: focus arrives through an outer scope
        id: outer
        anchors.fill: parent
        UI.TileArea { id: area; anchors.fill: parent; metrics: metrics; tileModel: model; maxColumns: 2 }
    }
    Item { id: elsewhere; focus: false; activeFocusOnTab: true; width: 1; height: 1 }

    property var initialGroups
    Component.onCompleted: initialGroups = model.groups
    function init() { model.calls = []; model.manualPlacement = false; area.renamingId = ""; area.openFolderId = ""; area.locked = false }
    function cleanup() { if (model.groups !== initialGroups) { model.groups = initialGroups; wait(20) } }
    function focusTile(id) {
        area.forceActiveFocus()
        wait(0)
        area.focusTile(id)
        verify(area.focusedTileId === id, "focused " + area.focusedTileId)
    }
    function test_focusEntersFirstTile() {
        elsewhere.forceActiveFocus()
        area.focusedTileId = ""
        for (const c of area.tileItems()) c.focus = false      // fresh: no remembered tile
        area.forceActiveFocus()
        tryVerify(() => area.Window.activeFocusItem && area.Window.activeFocusItem.isTileDelegate === true,
                  1000, "a tile, not the area, must end up with keyboard focus")
        compare(area.focusedTileId, "a")
    }
    // Live bug: the popup activated with the area itself as the focus item.
    function test_areaHoldingFocusHandsItToATile() {
        area.focusedTileId = ""
        area.forceActiveFocus()
        for (const c of area.tileItems()) c.focus = false
        area.forceActiveFocus()
        compare(area.Window.activeFocusItem, area, "precondition: the area itself has focus")
        keyClick(Qt.Key_Right)
        compare(area.focusedTileId, "a")
        verify(area.Window.activeFocusItem.isTileDelegate === true)
        area.forceActiveFocus()
        for (const c of area.tileItems()) c.focus = false
        area.forceActiveFocus()
        area.windowActivated()              // popup window becomes active
        tryVerify(() => area.Window.activeFocusItem && area.Window.activeFocusItem.isTileDelegate === true, 1000)
    }
    function test_arrowsMoveFocus() {
        focusTile("a")
        keyClick(Qt.Key_Right)
        compare(area.focusedTileId, "b")
        keyClick(Qt.Key_Right)
        compare(area.focusedTileId, "c")
        keyClick(Qt.Key_Down)          // next group below
        compare(area.focusedTileId, "z")
        compare(model.calls.length, 0)
    }
    function test_ctrlArrowsReorderInAutoMode() {
        focusTile("b")
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        compare(model.calls[0], ["move", "b", "g1", ""])       // after c = end
        focusTile("b")
        keyClick(Qt.Key_Left, Qt.ControlModifier)
        compare(model.calls[1], ["move", "b", "g1", "a"])
        focusTile("a")
        keyClick(Qt.Key_Left, Qt.ControlModifier)               // already first: no-op
        compare(model.calls.length, 2)
    }
    function test_ctrlArrowsNudgeInManualMode() {
        model.manualPlacement = true
        focusTile("b")
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls[0], ["nudge", "b", "down", false], "Ctrl: swap (the same in every direction)")
        focusTile("b")
        keyClick(Qt.Key_Up, Qt.ControlModifier | Qt.AltModifier)  // top row: Ctrl+Alt stops at the edge
        focusTile("c")
        keyClick(Qt.Key_Right, Qt.ControlModifier | Qt.AltModifier)
        compare(model.calls[1], ["nudge", "c", "right", true], "Ctrl+Alt: push")
        focusTile("a")
        keyClick(Qt.Key_Left, Qt.ControlModifier)               // at the left edge: no-op
        focusTile("a")
        keyClick(Qt.Key_Up, Qt.ControlModifier)                 // top row: no-op
        compare(model.calls.length, 2)
    }
    function test_ctrlAltNeverLeavesTheGroup() {
        model.manualPlacement = true
        focusTile("z")                                           // g2's top row, g1 above
        keyClick(Qt.Key_Up, Qt.ControlModifier | Qt.AltModifier)
        compare(model.calls.length, 0, "Ctrl+Alt stops at the edge")
        keyClick(Qt.Key_Up, Qt.ControlModifier)
        compare(model.calls[0][0], "place", "Ctrl crosses into the group above")
    }
    // ---- drop below another tile (auto mode) ----
    function cellPos(gi, cx, cy) {
        return gi.tilesItem.mapToItem(null, (cx + 0.5) * area.step, (cy + 0.5) * area.step)
    }
    function named(item, name) {
        if (item.objectName === name) return item
        for (let child of item.children) { const f = named(child, name); if (f) return f }
        return null
    }
    function test_dropBelowTileStacksIt() {
        const gi = area.groupItems()[0]
        const rowsBefore = gi.tilesItem.height
        const c = area.tileItems().find(i => i.tileData.id === "c")
        area.startDrag(c.tileData, c, Qt.point(5, 5), "")
        wait(20)   // let positioners lay out the "new group" starters, as in a live drag
        area.updateDrag(cellPos(gi, 2, 1))              // empty cell right under b
        verify(area.hover.under && area.hover.under.id === "b", "anchor is the tile above: " + JSON.stringify(area.hover) + " manual " + area.manual)
        verify(gi.tilesItem.height >= rowsBefore + area.step, "hovered group grows to make room below")
        const ind = named(gi, "underIndicator")
        verify(ind.visible)
        compare(ind.x, 2 * area.step)
        compare(ind.y, 1 * area.step)
        area.finishDrag()
        compare(model.calls[0], ["under", "c", "b"])
        tryCompare(gi.tilesItem, "height", rowsBefore)  // shrinks back after the drop
    }
    function test_dropInGrownSpaceBelowLargeTile() {
        const gi = area.groupItems()[0]
        const b = area.tileItems().find(i => i.tileData.id === "b")
        area.startDrag(b.tileData, b, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(cellPos(gi, 0, 1))              // over a: not an empty cell
        area.updateDrag(cellPos(gi, 1, 2))              // first row of the grown space, under a
        verify(area.hover.zone === "grid" && area.hover.under && area.hover.under.id === "a")
        area.finishDrag()
        compare(model.calls[0], ["under", "b", "a"])
    }
    function test_emptyCellWithNothingAboveStillAppends() {
        const gi = area.groupItems()[0]
        const b = area.tileItems().find(i => i.tileData.id === "b")
        area.startDrag(b.tileData, b, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(cellPos(gi, 5, 0))              // empty, top row
        verify(!area.hover.under)
        area.finishDrag()
        compare(model.calls[0][0], "move")
    }
    // ---- clicking a live tile opens its app (clock, weather, calendar) or the player ----
    QtObject {
        id: fakeLauncher
        property var opened: []
        property var launched: []
        function openLiveTile(feed, showPlayer) {
            opened.push(feed)
            if (feed === "tessera.media") showPlayer("org.kde.elisa", "org.kde.elisa.desktop")
            return feed.startsWith("tessera.")
        }
        function launchApp(id) { launched.push(id); return true }
        function openUrl(u) {}
    }
    SignalSpy { id: closeSpy; target: area; signalName: "requestClose" }
    function test_liveTileClickOpensItsApp() {
        area.launcher = fakeLauncher
        fakeLauncher.opened = []
        closeSpy.clear()
        area.activate({ id: "l1", type: "live", feed: "tessera.clock", installed: true })
        compare(fakeLauncher.opened, ["tessera.clock"])
        compare(closeSpy.count, 1, "the menu closes, like opening an app")
        area.activate({ id: "l2", type: "live", feed: "my.script", installed: true })
        compare(fakeLauncher.opened, ["tessera.clock", "my.script"])
        compare(closeSpy.count, 1, "nothing to open: the menu stays")
        compare(fakeLauncher.launched, [])
    }
    QtObject {
        id: fakeWindows
        property var running: []
        property var activated: []
        function activate(appId) { if (running.indexOf(appId) < 0) return false; activated.push(appId); return true }
    }
    function test_mediaTileShowsThePlayer() {
        area.launcher = fakeLauncher
        area.windowActivator = fakeWindows
        fakeLauncher.launched = []
        fakeWindows.running = ["org.kde.elisa"]
        area.activate({ id: "m", type: "live", feed: "tessera.media", installed: true })
        compare(fakeWindows.activated, ["org.kde.elisa"], "its window comes forward")
        compare(fakeLauncher.launched, [])
        fakeWindows.running = []
        area.activate({ id: "m", type: "live", feed: "tessera.media", installed: true })
        compare(fakeLauncher.launched, ["org.kde.elisa.desktop"], "no window: started")
        area.windowActivator = null
        area.activate({ id: "m", type: "live", feed: "tessera.media", installed: true })
        compare(fakeLauncher.launched.length, 2, "without the task model: started")
    }
    // ---- live reorder preview ----
    function test_tilesSlideAsideWhileDragging() {
        const gi = area.groupItems()[0]
        const a = area.tileItems().find(i => i.tileData.id === "a")
        const c = area.tileItems().find(i => i.tileData.id === "c")
        area.startDrag(c.tileData, c, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(cellPos(gi, 0, 0))             // over a's left half: insert before a
        verify(area.hover.tile && area.hover.tile.id === "a" && !area.hover.after)
        tryCompare(a, "y", 1 * area.step, 2000, "a slides down to make room")
        const calls = model.previewCalls
        area.updateDrag(cellPos(gi, 0, 0))             // same target: no new preview computation
        compare(model.previewCalls, calls)
        area.finishDrag()
        tryCompare(a, "y", 0, 2000, "back in place once the drop is handled")
        compare(area.preview, null)
    }
    // manual placement: tiles that would be pushed move out of the way while dragging
    function test_manualPreviewShowsPushedTiles() {
        model.manualPlacement = true
        model.placeCalls = []
        const gi = area.groupItems()[0]
        const a = area.tileItems().find(i => i.tileData.id === "a")
        const c = area.tileItems().find(i => i.tileData.id === "c")
        area.startDrag(c.tileData, c, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(cellPos(gi, 0, 0))
        compare(model.placeCalls[model.placeCalls.length - 1], ["c", gi.groupData.id, 0, 0], "the cell the drop would use")
        tryCompare(a, "y", 2 * area.step, 2000, "a moves down out of the way")
        const n = model.placeCalls.length
        area.updateDrag(cellPos(gi, 0, 0))
        compare(model.placeCalls.length, n, "same cell: no new computation")
        area.updateDrag(cellPos(gi, 5, 0))                 // free cell: nothing pushed
        tryCompare(a, "y", 0, 2000, "back when the drop wouldn't push it")
        area.updateDrag(cellPos(gi, 0, 0))
        tryCompare(a, "y", 2 * area.step, 2000)
        area.finishDrag()
        tryCompare(a, "y", 0, 2000, "back in place once the drop is handled")
        compare(area.preview, null)
    }
    // ---- wider groups ----
    function cellsPx(n) { return n * area.step - metrics.cellGap }
    function test_groupWidthFromModel() {
        const groups = model.groups
        model.groups = [Object.assign({}, groups[0], { width: 8, column: 0 }), Object.assign({}, groups[1], { column: 1 })]
        wait(20)
        const gi = area.groupItems()
        compare(gi[0].width, cellsPx(8))
        // the second column starts after the wider first one
        const x1 = gi[1].mapToItem(area, 0, 0).x - gi[0].mapToItem(area, 0, 0).x
        compare(x1, cellsPx(8) + metrics.groupGap)
        model.groups = groups
        wait(20)
    }
    function test_dropPastRightEdgeWidensGroup() {
        const gi = area.groupItems()[0]
        const c = area.tileItems().find(i => i.tileData.id === "c")
        const before = gi.width
        area.startDrag(c.tileData, c, Qt.point(5, 5), "")
        wait(20)
        // just past the last cell, in the gap
        area.updateDrag(gi.tilesItem.mapToItem(null, cellsPx(6) + metrics.groupGap / 4, area.step * 0.5))
        verify(area.hover.widen === true, "hover: " + JSON.stringify(area.hover))
        compare(gi.width, before + area.step, "the group grows by the dragged tile's width while hovering")
        verify(named(gi, "widenIndicator").visible)
        area.updateDrag(gi.tilesItem.mapToItem(null, 6.5 * area.step, area.step * 0.5))   // into the new cell
        verify(area.hover.widen === true)
        area.finishDrag()
        compare(model.calls[0][0], "widen")
        compare(model.calls[0][1], "c")
        compare(model.calls[0][2], "g1")
        compare(model.calls[0][3], 7)
        tryCompare(gi, "width", before)
    }
    // ---- folder rename ----
    function test_renameFolder() {
        const groups = model.groups
        const folder = Object.assign(test.t("f", 4, 0, "medium"), { type: "folder", name: "", count: 2,
                                     preview: ["utilities-terminal", "utilities-terminal"], children: [] })
        model.groups = [Object.assign({}, groups[0], { tiles: [groups[0].tiles[0], folder] }), groups[1]]
        wait(20)
        area.renameFolder("f")
        const ft = area.tileItems().find(i => i.tileData.id === "f")
        const field = named(ft, "folderNameField")
        verify(field && field.visible, "inline name field")
        tryVerify(() => field.activeFocus)
        field.text = ""
        keyClick(Qt.Key_D); keyClick(Qt.Key_E); keyClick(Qt.Key_V)
        keyClick(Qt.Key_Return)
        compare(model.calls[0], ["folderTitle", "f", "dev"])
        compare(model.calls.length, 1)
        tryVerify(() => named(ft, "folderNameField") === null, 1000, "the field goes")
        wait(20)
        compare(area.openFolderId, "", "Enter in the name field must not open the folder")
        model.groups = groups
        wait(20)
    }
    function test_renameFolderFromMenu() {
        const groups = model.groups
        const folder = Object.assign(test.t("f", 4, 0, "medium"), { type: "folder", name: "", count: 2,
                                     preview: ["utilities-terminal", "utilities-terminal"], children: [] })
        model.groups = [Object.assign({}, groups[0], { tiles: [groups[0].tiles[0], folder] }), groups[1]]
        wait(20)
        const ft = area.tileItems().find(i => i.tileData.id === "f")
        ft.forceActiveFocus()
        area.tileMenu.openFor(ft.tileData, ft, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        let item = null
        for (let i = 0; i < area.tileMenu.count; ++i) {
            const it = area.tileMenu.itemAt(i)
            if (it && it.text === "Rename folder…") item = it
        }
        verify(item, "menu has Rename folder…")
        item.click()                                   // like a real click: triggers, then the menu closes
        tryVerify(() => !area.tileMenu.visible)
        const field = named(ft, "folderNameField")
        tryVerify(() => field.visible && field.activeFocus, 1000, "field stays open with focus after the menu closes")
        wait(100)
        verify(field.visible, "still open")
        compare(model.calls.length, 0, "nothing committed yet")
    }
    // ---- arranging inside a folder ----
    function openFolderWith(manual, extra) {
        const groups = model.groups
        const k1 = test.t("k1", 0, 0, "medium"), k2 = test.t("k2", 2, 0, "small")
        const folder = Object.assign(test.t("f", 4, 0, "medium"), { type: "folder", name: "", count: 2, manual: manual,
                                     arrange: manual ? "manual" : "", preview: [], children: [k1, k2] }, extra || {})
        model.groups = [Object.assign({}, groups[0], { tiles: [groups[0].tiles[0], folder] }), groups[1]]
        area.openFolderId = "f"
        wait(30)
        const gi = area.groupItems()[0]
        return { gi: gi, band: gi.band, k2: area.tileItems().find(i => i.tileData.id === "k2") }
    }
    function bandCell(o, cx, cy) {
        return o.gi.tilesItem.mapToItem(null, (cx + 0.3) * area.step, (o.band.y + cy + 0.5) * area.step)
    }
    function test_reorderInsideAutoFolder() {
        const o = openFolderWith(false)
        area.startDrag(o.k2.tileData, o.k2, Qt.point(5, 5), "f")
        wait(20)
        area.updateDrag(bandCell(o, 0, 0))                 // left part of k1
        compare(area.hover.zone, "folder")
        verify(named(o.gi, "folderInsertIndicator").visible, "insertion bar inside the folder")
        area.finishDrag()
        compare(model.calls[0], ["inFolder", "k2", "f", "k1"])
        area.openFolderId = ""
    }
    function test_placeInsideManualFolder() {
        const o = openFolderWith(true)
        area.startDrag(o.k2.tileData, o.k2, Qt.point(5, 5), "f")
        wait(20)
        area.updateDrag(bandCell(o, 4, 1))                 // empty cell, gap allowed
        const ind = named(o.gi, "folderPlaceIndicator")
        verify(ind.visible, "cell outline inside the folder")
        const lowest = Math.max(...o.gi.band.folder.children.map(c => c.y + c.h))
        compare(o.gi.band.rows, lowest, "not pulled down: the folder keeps its size")
        verify(ind.y + ind.height <= (o.gi.band.y + o.gi.band.rows) * area.step, "outline stays inside the folder")
        area.finishDrag()
        compare(model.calls[0], ["placeIn", "k2", "f", 4, 1])
        area.openFolderId = ""
    }
    function test_dropIntoFolderFromOutsideKeepsPosition() {
        const o = openFolderWith(false)
        const b = area.tileItems().find(i => i.tileData.id === "z")   // tile from the other group
        area.startDrag(b.tileData, b, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(bandCell(o, 2, 0))                 // over k2's left part
        area.finishDrag()
        compare(model.calls[0], ["inFolder", "z", "f", "k2"])
        area.openFolderId = ""
    }
    function test_ctrlArrowsInsideFolders() {
        let o = openFolderWith(false)
        o.k2.forceActiveFocus()
        keyClick(Qt.Key_Left, Qt.ControlModifier)
        compare(model.calls[0], ["inFolder", "k2", "f", "k1"])
        o = openFolderWith(true)
        o.k2.forceActiveFocus()
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls[1], ["nudge", "k2", "down", false])
        area.openFolderId = ""
    }
    // folders have their own width, like groups
    function test_folderOwnWidth() {
        const o = openFolderWith(false, { folderWidth: 10, ownWidth: true })
        compare(o.band.cells, 10)
        compare(o.gi.displayCells, 10, "the group shows as wide as its open folder")
        area.openFolderId = ""
        wait(20)
        compare(area.groupItems()[0].displayCells, 6, "and back when it closes")
    }
    function test_dragPastFolderEdgeWidensIt() {
        const o = openFolderWith(false, { folderWidth: 4, ownWidth: true })
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(bandCell(o, 4, 0))                 // just past the folder's 4 columns
        compare(area.hover.zone, "folder")
        verify(area.hover.widen, "past the folder's edge")
        verify(named(o.gi, "folderWidenIndicator").visible)
        compare(o.gi.displayCells, 6, "4 + the tile's 2")
        area.finishDrag()
        compare(model.calls[0], ["widenFolder", "a", "f", 6, 0, 0])
        area.openFolderId = ""
    }
    function test_dragPastManualFolderEdge() {
        const o = openFolderWith(true, { folderWidth: 4, ownWidth: true })
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(bandCell(o, 5, 1))
        verify(area.hover.widen)
        area.finishDrag()
        compare(model.calls[0], ["widenFolder", "a", "f", 7, 5, 1])
        area.openFolderId = ""
    }
    function test_folderWidthMenu() {
        openFolderWith(false, { folderWidth: 6, ownWidth: false })
        const ft = area.tileItems().find(i => i.tileData.id === "f")
        area.tileMenu.openFor(ft.tileData, ft, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        const sub = area.tileMenu.folderWidthMenu
        verify(sub && sub.enabled, "Folder width submenu")
        const items = []
        for (let i = 0; i < sub.count; ++i) if (sub.itemAt(i) && sub.itemAt(i).text) items.push(sub.itemAt(i))
        compare(items[0].text, "Same as the group")
        verify(items[0].checked)
        compare(items[1].cells, 2)                           // widest tile inside: medium
        compare(items[items.length - 1].cells, 12)
        items.find(i => i.cells === 8).click()
        compare(model.calls[0], ["folderWidth", "f", 8])
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        area.openFolderId = ""
    }
    // folders can keep empty rows (their own height)
    function test_folderOwnHeight() {
        let o = openFolderWith(false)
        compare(o.band.rows, 2, "fits its tiles: no spare row, so a full folder looks full")
        area.openFolderId = ""
        o = openFolderWith(false, { folderHeight: 6, ownHeight: true })
        compare(o.band.rows, 6, "its own height: no spare row")
        area.openFolderId = ""
    }
    // the folder grows only when a tile is pulled down to its bottom edge
    function test_folderGrowsOnlyWhenPulledDown() {
        const o = openFolderWith(true)
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(bandCell(o, 1, 0))
        compare(area.hover.zone, "folder")
        compare(area.groupItems()[0].band.rows, 2, "over its tiles: same size")
        area.updateDrag(bandCell(o, 1, 2))                 // the row just below
        compare(area.hover.zone, "folder")
        compare(area.groupItems()[0].band.rows, 4, "pulled down: room for the tile")
        wait(20)
        area.updateDrag(bandCell(o, 1, 3))
        compare(area.groupItems()[0].band.rows, 4, "stays while the pointer is in the new rows")
        area.updateDrag(bandCell(o, 1, 0))
        compare(area.groupItems()[0].band.rows, 2, "back up: shrinks again")
        area.cancelDrag ? area.cancelDrag() : area.finishDrag()
        model.calls = []
        area.openFolderId = ""
    }
    function test_dragBelowFolderGrowsIt() {
        const o = openFolderWith(false, { folderHeight: 4, ownHeight: true })
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(bandCell(o, 1, 3))                 // the folder's last row…
        wait(20)
        area.updateDrag(bandCell(o, 1, 4))                 // …then just below its 4 rows
        compare(area.hover.zone, "folder")
        verify(area.hover.grow, "below the folder's bottom edge")
        compare(area.groupItems()[0].band.rows, 6, "grows by the tile's height while hovering")
        verify(named(o.gi, "folderGrowIndicator").visible)
        area.finishDrag()
        compare(model.calls[0], ["growFolder", "a", "f", 6, 0, 0])
        area.openFolderId = ""
    }
    function test_dragBelowManualFolder() {
        const o = openFolderWith(true, { folderHeight: 4, ownHeight: true })
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        wait(20)
        for (const r of [3, 4, 5]) { area.updateDrag(bandCell(o, 1, r)); wait(20) }
        verify(area.hover.grow)
        area.finishDrag()
        compare(model.calls[0], ["growFolder", "a", "f", 7, 1, 5])
        area.openFolderId = ""
    }
    function test_fitFolderDoesNotStoreAHeight() {
        const o = openFolderWith(true)
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        wait(20)
        area.updateDrag(bandCell(o, 1, 2))                 // pulled down below: placed there, as before
        verify(!area.hover.grow)
        area.finishDrag()
        compare(model.calls[0], ["placeIn", "a", "f", 1, 2])
        area.openFolderId = ""
    }
    function test_folderHeightMenu() {
        openFolderWith(false)
        const ft = area.tileItems().find(i => i.tileData.id === "f")
        area.tileMenu.openFor(ft.tileData, ft, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        const sub = area.tileMenu.folderHeightMenu
        verify(sub && sub.enabled, "Folder height submenu")
        const items = []
        for (let i = 0; i < sub.count; ++i) if (sub.itemAt(i) && sub.itemAt(i).text) items.push(sub.itemAt(i))
        compare(items[0].text, "Fit the tiles")
        verify(items[0].checked)
        compare(items[1].rows, 2)                            // tallest tile inside: medium
        compare(items[items.length - 1].rows, 12)
        items.find(i => i.rows === 6).click()
        compare(model.calls[0], ["folderHeight", "f", 6])
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        area.openFolderId = ""
    }
    function test_folderArrangementMenu() {
        const o = openFolderWith(false)
        const ft = area.tileItems().find(i => i.tileData.id === "f")
        area.tileMenu.openFor(ft.tileData, ft, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        const sub = named(area.tileMenu.contentItem, "arrangeMenu") || area.tileMenu.arrangeMenu
        verify(sub, "Arrange tiles submenu")
        const items = []
        for (let i = 0; i < sub.count; ++i) items.push(sub.itemAt(i))
        compare(items.map(i => i.text), ["Same as the rest of the menu", "Automatic", "Manual"])
        compare(items.map(i => i.checked), [true, false, false])
        items[2].click()
        compare(model.calls[0], ["arrange", "f", "manual"])
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        area.openFolderId = ""
    }
    function menuItem(menu, name) {
        for (let i = 0; i < menu.count; ++i) if (menu.itemAt(i) && menu.itemAt(i).objectName === name) return menu.itemAt(i)
        return null
    }
    function test_liveToggleInMenu() {
        const it = area.tileItems()[0]
        const data = Object.assign({}, it.tileData, { feed: "test.menu", liveEnabled: true })
        area.tileMenu.openFor(data, it, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        let item = menuItem(area.tileMenu, "liveToggle")
        verify(item && !item.visible, "no feed: no switch")
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        LiveTiles.push("test.menu", JSON.stringify({ format: "tessera-feed", version: 1, id: "test.menu", template: "text", frames: [{ title: "x" }] }))
        area.tileMenu.openFor(data, it, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        item = menuItem(area.tileMenu, "liveToggle")
        verify(item.visible)
        compare(item.text, "Turn live tile off")
        item.triggered()
        compare(model.calls[0], ["live", data.id, false])
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        // turned off: the switch stays so it can be turned back on, even without a feed
        LiveTiles.clear("test.menu")
        area.tileMenu.openFor(Object.assign({}, data, { liveEnabled: false }), it, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        item = menuItem(area.tileMenu, "liveToggle")
        verify(item.visible)
        compare(item.text, "Turn live tile on")
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
    }
    // ---- keyboard gaps: between groups, out of / into folders, moving groups ----
    function test_ctrlArrowsCrossIntoNeighbourGroup() {
        focusTile("c")                                           // last tile of g1 (g2 is below it)
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls[0], ["move", "c", "g2", "z"], "to the start of the group below")
        focusTile("z")
        keyClick(Qt.Key_Up, Qt.ControlModifier)
        compare(model.calls[1], ["move", "z", "g1", ""], "to the end of the group above")
        focusTile("a")
        keyClick(Qt.Key_Left, Qt.ControlModifier)                // nothing to the left
        compare(model.calls.length, 2)
    }
    function test_ctrlArrowsCrossColumns() {
        model.groups = [initialGroups[0], Object.assign({}, initialGroups[1], { id: "g3", column: 1, tiles: [test.t("q", 0, 0, "medium")] })]
        wait(30)
        focusTile("c")
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        compare(model.calls[0], ["move", "c", "g3", "q"], "into the group to the right, at its start")
        focusTile("q")
        keyClick(Qt.Key_Left, Qt.ControlModifier)
        compare(model.calls[1], ["move", "q", "g1", ""], "into the group to the left, at its end")
    }
    function test_ctrlArrowsCrossInManualMode() {
        model.manualPlacement = true
        focusTile("z")                                           // g2, top row
        keyClick(Qt.Key_Up, Qt.ControlModifier)
        compare(model.calls[0], ["place", "z", "g1", 0, 2], "below the last row of the group above")
        focusTile("a")                                           // touches g1's bottom
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls[1], ["place", "a", "g2", 0, 0], "to the top of the group below")
    }
    function test_ctrlDownPastTheLastGroupStartsANewOne() {
        model.groups = [initialGroups[0]]
        wait(30)
        focusTile("c")
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls[0], ["move", "c", "", "", 0], "a new group under it, same column")
        model.groups = [initialGroups[1]]                        // its only tile: nothing to do
        wait(30)
        focusTile("z")
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls.length, 1)
    }
    function test_ctrlArrowsLeaveAFolder() {
        openFolderWith(false)                                    // g1: a, f(k1, k2)
        focusTile("k2")
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        compare(model.calls[0], ["move", "k2", "g1", ""], "out, after the folder")
        focusTile("k1")
        keyClick(Qt.Key_Left, Qt.ControlModifier)
        compare(model.calls[1], ["move", "k1", "g1", "f"], "out, before the folder")
        area.openFolderId = ""
    }
    function test_moveToFolderMenu() {
        openFolderWith(false)
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.tileMenu.openFor(a.tileData, a, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        const sub = area.tileMenu.folderTargetMenu
        verify(sub && sub.enabled, "Move to folder submenu")
        const items = []
        for (let i = 0; i < sub.count; ++i) if (sub.itemAt(i) && sub.itemAt(i).folderId) items.push(sub.itemAt(i))
        compare(items.map(i => i.folderId), ["f"])
        items[0].click()
        compare(model.calls[0], ["into", "a", "f"])
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        const k1 = area.tileItems().find(i => i.tileData.id === "k1")
        area.tileMenu.openFor(k1.tileData, k1, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        verify(!area.tileMenu.folderTargetMenu.enabled, "already in the only folder")
        area.tileMenu.close()
        tryVerify(() => !area.tileMenu.visible)
        area.openFolderId = ""
    }
    function header(i) { return area.groupItems()[i].header }
    function test_movedGroupKeepsTitleFocus() {
        model.applyGroupMoves = true
        header(0).forceActiveFocus()
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        model.applyGroupMoves = false
        compare(model.calls[0], ["moveGroup", "g1", 1, ""])
        tryVerify(() => { const gi = area.groupItems().find(x => x.groupData.id === "g1"); return gi && gi.header.activeFocus }, 1000,
                  "the moved group's title keeps the focus, so Ctrl+arrows can go on")
    }
    function test_arrowsReachGroupTitles() {
        focusTile("b")                                           // g1's top row
        keyClick(Qt.Key_Up)
        verify(header(0).activeFocus, "Up from the top row: the group's title")
        verify(named(header(0), "groupFocusFrame").visible, "and it shows")
        keyClick(Qt.Key_Down)
        compare(area.focusedTileId, "a", "Down: back into its tiles")
        focusTile("z")                                           // g2, below g1
        keyClick(Qt.Key_Up)
        verify(header(1).activeFocus)
        keyClick(Qt.Key_Up)
        verify(["a", "b", "c"].includes(area.focusedTileId), "Up from a title: the tiles above, " + area.focusedTileId)
    }
    function test_groupHeaderKeys() {
        header(1).forceActiveFocus()
        keyClick(Qt.Key_Up, Qt.ControlModifier)
        compare(model.calls[0], ["moveGroup", "g2", 0, "g1"], "up past the group above")
        header(0).forceActiveFocus()
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        compare(model.calls[1], ["moveGroup", "g1", 0, ""], "down past the group below (it was the last)")
        header(0).forceActiveFocus()
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        compare(model.calls[2], ["moveGroup", "g1", 1, ""], "into the next column")
        header(0).forceActiveFocus()
        keyClick(Qt.Key_Left, Qt.ControlModifier)                // first column already
        compare(model.calls.length, 3)
        header(0).forceActiveFocus()
        keyClick(Qt.Key_Down)
        compare(area.focusedTileId, "a", "Down: into the group's tiles")
    }

    function test_undoRedoKeys() {
        focusTile("b")
        keyClick(Qt.Key_Z, Qt.ControlModifier)
        compare(model.calls[0], ["undo"])
        keyClick(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier)
        compare(model.calls[1], ["redo"])
        keyClick(Qt.Key_Y, Qt.ControlModifier)
        compare(model.calls[2], ["redo"])
        compare(area.pendingFocusId, "b", "the focused tile keeps the focus after the rebuild")
        header(0).forceActiveFocus()                             // also from a group title
        keyClick(Qt.Key_Z, Qt.ControlModifier)
        compare(model.calls[3], ["undo"])
    }
    // Lock layout: nothing moves, resizes or gets dropped in by accident
    function test_lockedLayoutKeys() {
        area.locked = true
        model.manualPlacement = true
        focusTile("b")
        keyClick(Qt.Key_Down, Qt.ControlModifier)
        keyClick(Qt.Key_Right, Qt.ControlModifier | Qt.AltModifier)
        keyClick(Qt.Key_Equal, Qt.ControlModifier)
        header(0).forceActiveFocus()
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        keyClick(Qt.Key_Return)
        verify(!header(0).editing, "no renaming the group either")
        compare(model.calls.length, 0, "nothing changed")
        focusTile("b")
        keyClick(Qt.Key_Right)
        compare(area.focusedTileId, "c", "moving the focus still works")
        keyClick(Qt.Key_Z, Qt.ControlModifier)
        compare(model.calls[0], ["undo"], "undo still works")
    }
    function test_lockedLayoutNoDrag() {
        area.locked = true
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.startDrag(a.tileData, a, Qt.point(5, 5), "")
        compare(area.drag, null, "no drag starts")
        verify(named(area, "lockedHint").visible, "and it says why")
        area.finishDrag()
        compare(model.calls.length, 0)
        area.locked = false
        tryVerify(() => !named(area, "lockedHint").visible, 3000)
    }
    function test_lockedLayoutMenu() {
        area.locked = true
        openFolderWith(false)
        const a = area.tileItems().find(i => i.tileData.id === "a")
        area.tileMenu.openFor(a.tileData, a, 10, 10)
        tryVerify(() => area.tileMenu.opened)
        const m = area.tileMenu
        verify(!m.unpinItem.enabled, "no unpinning")
        verify(!m.resizeMenu.enabled, "no resizing")
        verify(!m.folderTargetMenu.enabled, "no moving into a folder")
        verify(m.colourMenu.enabled, "colours are still fine")
        m.close()
        tryVerify(() => !m.visible)
        const f = area.tileItems().find(i => i.tileData.id === "f")
        m.openFor(f.tileData, f, 10, 10)
        tryVerify(() => m.opened)
        verify(!m.arrangeMenu.enabled && !m.folderWidthMenu.enabled && !m.folderHeightMenu.enabled, "folder layout options too")
        m.close()
        tryVerify(() => !m.visible)
        area.openFolderId = ""
    }
    function test_resizeKeys() {
        focusTile("b")
        keyClick(Qt.Key_Plus, Qt.ControlModifier)
        compare(model.calls[0], ["resize", "b", "medium"])
        focusTile("a")
        keyClick(Qt.Key_Minus, Qt.ControlModifier)
        compare(model.calls[1], ["resize", "a", "small"])
        focusTile("b")
        keyClick(Qt.Key_Minus, Qt.ControlModifier)             // smallest already
        compare(model.calls.length, 2)
    }
    function test_focusFollowsMovedTile() {
        focusTile("b")
        area.pendingFocusId = "b"
        model.groups = model.groups.slice()                     // simulate the store rebuilding the model
        tryCompare(area, "focusedTileId", "b")
    }
}
