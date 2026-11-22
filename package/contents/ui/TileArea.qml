// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import "menus.js" as Menus
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import org.kde.ksvg as KSvg
import org.kde.plasma.components as PC3
import org.kde.plasma.extras as PlasmaExtras
import Tessera.Native
import "tilenav.js" as Nav

// Tile groups laid out in snapped columns, with drag and drop:
//  - auto mode: drop reorders (tiles reflow), manual mode: drop places at a cell
//  - drop onto a tile's centre and hold briefly: make / add to a folder
//  - click a folder: opens inline, pushing the tiles below down
FocusScope {
    id: area
    required property var metrics
    required property var tileModel
    // Column layout. Groups have their own widths (in cells); a column is as wide as its
    // widest group, and as many columns are shown as fit. Groups stored in a column that
    // doesn't fit are shown in the last one (their stored column is kept).
    property int maxColumns: 32
    readonly property real flickWidth: flick.width
    function cellsPx(n) { return n * step - metrics.cellGap }
    function groupCellsOf(g) { return Math.max(1, g.width || metrics.groupCells) }
    // a folder's tiles are laid out in its own width, or else the group's
    function folderCellsOf(f, g) { return Math.max(1, (f && f.folderWidth) || (g ? groupCellsOf(g) : metrics.groupCells)) }
    // the open folder (inline) in this group, widened by a tile dragged past its edge
    function openBandCells(g) {
        if (!openFolderId) return 0
        const f = g.tiles.find(t => t.id === openFolderId)
        if (!f) return 0
        const h = hover
        return folderCellsOf(f, g) + (drag && h && h.widen && h.zone === "folder" && h.folderId === f.id ? drag.w : 0)
    }
    readonly property var colLayout: {
        const groups = tileModel.groups
        // a group being widened by a drag counts with its grown width, and a group with a
        // wider folder open shows that wide
        const h = hover
        const extra = (g) => Math.max(drag && h && h.widen && h.zone === "grid" && h.groupId === g.id ? drag.w : 0,
                                      openBandCells(g) - groupCellsOf(g))
        const stored = []
        for (const g of groups) stored[g.column] = Math.max(stored[g.column] || 0, groupCellsOf(g) + extra(g))
        const avail = flick.width + metrics.cellGap   // tolerance: last column has no trailing gap
        const widths = []
        let x = 0
        for (let c = 0; c < maxColumns; ++c) {
            const w = stored[c] || metrics.groupCells
            // while dragging, keep the columns there were: a group widened by the hover may
            // overflow for a moment, but dropping a column would rebuild every tile, including
            // the one holding the drag
            if (c > 0 && x + cellsPx(w) > avail && c >= dragColumns) break
            widths.push(w)
            x += cellsPx(w) + metrics.groupGap
        }
        // groups clamped into the last column can make it wider
        const last = widths.length - 1
        for (const g of groups) if (g.column > last) widths[last] = Math.max(widths[last], groupCellsOf(g) + extra(g))
        const xs = []
        x = 0
        for (const w of widths) { xs.push(x); x += cellsPx(w) + metrics.groupGap }
        return { count: widths.length, xs: xs, widths: widths, total: x - metrics.groupGap }
    }
    readonly property int columns: colLayout.count
    property int dragColumns: 0         // column count when a drag started (kept until it ends)
    signal backgroundContextMenu(Item item, real x, real y)
    signal requestClose()

    readonly property real step: metrics.cell + metrics.cellGap
    readonly property bool manual: tileModel.manualPlacement
    property string openFolderId: ""

    // drag state
    property var drag: null            // tileData being dragged
    property string dragFromFolder: ""
    property point grabPos             // press point inside the dragged tile
    property point lastScenePos
    property var hover: null           // { zone, groupId, cx, cy, tile, after }
    property string dwellCandidate: ""
    property string mergeTargetId: ""
    property int nearestStarter: -1
    // Live reorder preview (Automatic arrangement): { tileId: { x, y } } where tiles
    // would end up if dropped now. Computed by the native core with the real reflow.
    property var preview: null
    property string previewKey: ""
    function updatePreview() {
        const h = hover
        if (manual) { updatePlacePreview(); return }
        if (!drag || openFolderId || mergeTargetId || dwellCandidate || !h || h.zone !== "grid" || h.widen || !tileModel.previewMove) {
            preview = null; previewKey = ""; return
        }
        let before = "", under = ""
        if (!h.tile && h.under) {
            under = h.under.id
        } else if (h.tile) {
            const g = tileModel.groups.find(gr => gr.id === h.groupId)
            const idx = g.tiles.findIndex(t => t.id === h.tile.id)
            before = h.after ? (idx + 1 < g.tiles.length ? g.tiles[idx + 1].id : "") : h.tile.id
            if (before === drag.id) before = idx + 2 < g.tiles.length ? g.tiles[idx + 2].id : ""
        } else {
            preview = null; previewKey = ""; return        // empty space: appends, nothing moves aside
        }
        const key = [h.groupId, before, under].join("|")
        if (key === previewKey) return                   // same target: keep the current preview
        previewKey = key
        if (external) { preview = null; return }         // not pinned yet: nothing to preview with
        const p = tileModel.previewMove(drag.id, h.groupId, before, under)
        preview = p && Object.keys(p).length ? p : null
    }

    // Keep all starter geometry stable; reveal only the closest rectangle.
    // Manual placement: tiles the drop would push move out of the way while dragging.
    // (Also while dwelling over a tile: dropping before the folder merge still pushes.)
    function updatePlacePreview() {
        const h = hover
        if (!drag || external || openFolderId || mergeTargetId || !h || h.zone !== "grid" || h.widen || !tileModel.previewPlace) {
            preview = null; previewKey = ""; return
        }
        const g = tileModel.groups.find(gr => gr.id === h.groupId)
        if (!g) { preview = null; previewKey = ""; return }
        const x = Math.max(0, Math.min(groupCellsOf(g) - drag.w, h.cx - Math.floor(grabPos.x / step)))
        const y = Math.max(0, h.cy - Math.floor(grabPos.y / step))
        const key = [h.groupId, x, y].join("|")
        if (key === previewKey) return
        previewKey = key
        const p = tileModel.previewPlace(drag.id, h.groupId, x, y)
        preview = p && Object.keys(p).length ? p : null
    }
    function selectStarter(scenePos) {
        let best = -1, distance = Infinity
        for (let c = 0; c < columnRepeater.count; ++c) {
            const box = columnRepeater.itemAt(c).starter
            const p = box.mapFromItem(null, scenePos.x, scenePos.y)
            const dx = Math.max(0, -p.x, p.x - box.width)
            const dy = Math.max(0, -p.y, p.y - box.height)
            const d = dx * dx + dy * dy
            if (d < distance) { best = c; distance = d }
        }
        nearestStarter = best
    }

    activeFocusOnTab: true
    Accessible.name: i18nc("@label accessible", "Tiles")
    Accessible.role: Accessible.Grouping

    // ---- folders: inline band or pop-up; one level or nested ----
    property bool folderPopup: false      // open top-level folders as a pop-up instead of inline
    property bool nestedFolders: false    // allow folders inside folders (subfolders open as a pop-up)
    property var popupPath: []            // folder ids, outermost first; the last one is shown
    property bool popupAsideForDrag: false // a drag left the pop-up: hide it until the drop
    readonly property bool anyFolderOpen: openFolderId !== "" || popupPath.length > 0
    readonly property var popupFolder: popupPath.length ? findTileData(popupPath[popupPath.length - 1]) : null
    function contentsOf(f) { return nestedFolders ? (f.items || f.children) : f.children }
    function findTileData(id) {
        const search = (list) => {
            for (const t of list || []) {
                if (t.id === id) return t
                const r = search(t.items) || search(t.children)
                if (r) return r
            }
            return null
        }
        for (const g of tileModel.groups) { const r = search(g.tiles); if (r) return r }
        return null
    }
    function groupOfFolder(id) {   // the group whose (top-level) folder contains this id
        const contains = (t) => t.id === id || (t.items || []).some(contains) || (t.children || []).some(contains)
        return tileModel.groups.find(g => g.tiles.some(contains))
    }
    function closeFolder() {       // one level up (Esc, Back)
        if (popupPath.length) {
            const p = popupPath.slice(0, -1)
            popupPath = p.length === 1 && p[0] === openFolderId ? [] : p
        } else {
            openFolderId = ""
        }
    }
    function closeAllFolders() { popupPath = []; openFolderId = ""; popupAsideForDrag = false }


    // Inline folder rename (right-click a folder → Rename)
    property string renamingId: ""
    function renameFolder(id) { closeMenus(); renamingId = id }
    function commitRename(id, text) {
        if (renamingId !== id) return
        renamingId = ""
        tileModel.setFolderTitle(id, text)
        Qt.callLater(() => focusTile(id))
    }

    // ---- keyboard: arrows move focus, Ctrl+arrows move the tile, Ctrl+plus/minus resize ----
    readonly property alias tileMenu: tileMenu
    property string focusedTileId: ""
    // Right-to-left: the tile canvas is mirrored as a whole (first group and first cell on the
    // right); tiles and text are flipped back so they read normally. Hit tests map through the
    // transforms, so drag maths stays in logical cells.
    readonly property bool mirrored: LayoutMirroring.enabled

    property string pendingFocusId: ""     // re-focus this tile after the model rebuilds
    // Lock layout: tiles and groups can't be moved, resized, unpinned or dropped onto (focus
    // moves, opening folders, colours, Pin to Start and Undo still work)
    property bool locked: false
    readonly property bool editable: !tileModel.readOnly && !locked
    function showLockedHint() {
        showNotice(i18nc("@info", "Layout is locked. Unlock it by right-clicking empty space."), "object-locked")
    }
    // a short note at the bottom of the tiles (locked, a layout loaded, …)
    property string noticeText: ""
    property string noticeIcon: ""
    function showNotice(text, iconName) {
        noticeText = text
        noticeIcon = iconName || "dialog-information"
        lockedHintTimer.interval = noticeIcon === "object-locked" ? 2000 : 3500
        lockedHintTimer.restart()
    }
    Timer { id: lockedHintTimer; interval: 2000 }
    readonly property var sizeOrder: ["small", "medium", "wide", "large"]
    function popupTileItems() {
        const out = []
        for (const c of popupGrid.children) if (c.isTileDelegate && c.visible) out.push(c)
        return out
    }
    function allTileItems() { return groupTileItems().concat(popupTileItems()) }
    // keyboard navigation stays inside the pop-up while it's open
    function tileItems() { return folderPopupItem.visible ? popupTileItems() : groupTileItems() }
    function groupTileItems() {
        const out = []
        for (const gi of groupItems()) {
            for (const c of gi.tilesItem.children) if (c.isTileDelegate && c.visible) out.push(c)
        }
        return out
    }
    function focusTile(id) {
        const it = tileItems().find(c => c.tileData.id === id)
        if (it) { it.forceActiveFocus(); return true }
        return false
    }
    function focusFirstTile() {
        const items = tileItems()
        if (!items.length) return
        let first = items[0], fp = first.mapToItem(area, 0, 0)
        for (const it of items) {   // reading order: top-most, then left-most
            const p = it.mapToItem(area, 0, 0)
            if (p.y < fp.y - 1 || (Math.abs(p.y - fp.y) <= 1 && p.x < fp.x)) { first = it; fp = p }
        }
        first.forceActiveFocus()
    }
    // Keyboard focus belongs on a tile, never on the area itself. Focusing a child from
    // inside our own focus-change handler gets undone by Qt, so it's deferred, and it's
    // repeated when the popup window activates and on the first arrow key.
    function focusSomeTile() {
        if (!activeFocus || Window.activeFocusItem !== area) return
        if (focusPendingHeader()) return
        if (!(pendingFocusId && focusTile(pendingFocusId)) && !(focusedTileId && focusTile(focusedTileId))) focusFirstTile()
    }
    function windowActivated() { Qt.callLater(focusSomeTile) }
    onActiveFocusChanged: if (activeFocus) Qt.callLater(focusSomeTile)
    Connections {
        target: area.Window.window
        function onActiveChanged() { if (area.Window.window.active) area.windowActivated() }
    }
    Keys.onPressed: (event) => {
        if (handleUndoKey(event)) return
        if (Window.activeFocusItem === area && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) {
            focusSomeTile()
            event.accepted = true
        }
    }
    function groupOf(id) {
        return tileModel.groups.find(g => g.tiles.some(t => t.id === id))
    }
    // Ctrl+Z, Ctrl+Shift+Z / Ctrl+Y: undo and redo layout changes. The focused tile (or title)
    // keeps the focus after the tiles are rebuilt.
    function handleUndoKey(event) {
        const undoKey = event.matches(StandardKey.Undo)
        const redoKey = event.matches(StandardKey.Redo) || (event.key === Qt.Key_Y && event.modifiers === Qt.ControlModifier)
        if (!undoKey && !redoKey) return false
        event.accepted = true
        if (tileModel.readOnly) return true
        const fi = Window.activeFocusItem
        if (fi && fi.isTileDelegate) pendingFocusId = fi.tileData.id
        else if (fi && fi.groupData) pendingHeaderFocusId = fi.groupData.id
        if (undoKey) tileModel.undo()
        else tileModel.redo()
        return true
    }
    function handleTileKey(t, item, event) {
        if (handleUndoKey(event)) return
        const dir = ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down" })[event.key]
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
        if (dir && !ctrl && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier))) {
            // Up from a group's top row: its title (rename, or Ctrl+arrows to move the group)
            if (dir === "up" && !item.inFolder && t.y === 0 && !folderPopupItem.visible) {
                const gi = groupItems().find(x => x.groupData.tiles.some(y => y.id === t.id))
                if (gi) { gi.header.forceActiveFocus(); event.accepted = true; return }
            }
            const rects = tileItems().map(c => {
                const p = c.mapToItem(area, 0, 0)
                return { id: c.tileData.id, x: p.x, y: p.y, w: c.width, h: c.height, item: c }
            })
            const me = rects.find(r => r.id === t.id)
            const target = me ? Nav.pick(me, rects, dir) : ""
            if (target) rects.find(r => r.id === target).item.forceActiveFocus()
            event.accepted = true
        } else if (dir && ctrl && !(event.modifiers & Qt.ShiftModifier)) {
            // Ctrl: swap with the tile in the way; Ctrl+Alt: push it along (manual placement)
            if (editable) moveByKey(t, item, dir, (event.modifiers & Qt.AltModifier) !== 0)
            else if (locked) showLockedHint()
            event.accepted = true
        } else if (ctrl && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal || event.key === Qt.Key_Minus)) {
            const i = sizeOrder.indexOf(t.size) + (event.key === Qt.Key_Minus ? -1 : 1)
            if (locked) showLockedHint()
            if (i >= 0 && i < sizeOrder.length && editable) {
                pendingFocusId = t.id
                tileModel.resizeTile(t.id, sizeOrder[i])
            }
            event.accepted = true
        }
    }
    function moveInFolderByKey(t, folderId, dir, push) {
        const g = groupOfFolder(folderId)
        const f = findTileData(folderId)
        if (!f || !g) return
        const kids = contentsOf(f)
        if (f.manual) {
            const nx = t.x + (dir === "left" ? -1 : dir === "right" ? 1 : 0)
            const ny = t.y + (dir === "up" ? -1 : dir === "down" ? 1 : 0)
            const bottom = Math.max(...kids.map(k => k.y + k.h))
            // at the folder's edge (or its bottom row): out of the folder (Ctrl only; Ctrl+Alt
            // stops there)
            if (nx < 0 || ny < 0 || nx + t.w > folderCellsOf(f, g) || (dir === "down" && t.y + t.h >= bottom)) {
                if (!push) leaveFolderByKey(t, folderId, dir)
                else if (dir === "down") { pendingFocusId = t.id; tileModel.nudgeTile(t.id, dir, true) }
                return
            }
            pendingFocusId = t.id
            if (!tileModel.nudgeTile(t.id, dir, push)) pendingFocusId = ""
            return
        }
        const idx = kids.findIndex(x => x.id === t.id)
        let before
        if (dir === "left" || dir === "up") {
            if (idx <= 0) { leaveFolderByKey(t, folderId, dir); return }
            before = kids[idx - 1].id
        } else {
            if (idx >= kids.length - 1) { leaveFolderByKey(t, folderId, dir); return }
            before = idx + 2 < kids.length ? kids[idx + 2].id : ""
        }
        pendingFocusId = t.id
        tileModel.moveInFolder(t.id, folderId, before)
    }
    // Ctrl+arrow past a folder's edge: the tile goes into the group, beside the folder
    function leaveFolderByKey(t, folderId, dir) {
        const g = groupOfFolder(folderId)
        if (!g) return
        const contains = (x) => x.id === folderId || (x.items || []).some(contains) || (x.children || []).some(contains)
        const f = g.tiles.find(contains)          // the group's own (top-level) folder
        if (!f) return
        const after = dir === "right" || dir === "down"
        pendingFocusId = t.id
        if (popupPath.length) popupPath = []      // keyboard focus follows it out of the pop-up
        if (manual) {
            const cells = groupCellsOf(g)
            const x = dir === "right" ? f.x + f.w : dir === "left" ? f.x - t.w : f.x
            const y = dir === "down" ? f.y + f.h : dir === "up" ? f.y - t.h : f.y
            tileModel.placeTile(t.id, g.id, Math.max(0, Math.min(cells - t.w, x)), Math.max(0, y))
            return
        }
        const idx = g.tiles.findIndex(x => x.id === f.id)
        const before = after ? (idx + 1 < g.tiles.length ? g.tiles[idx + 1].id : "") : f.id
        tileModel.moveTile(t.id, g.id, before)
    }
    // the group next to `g` on screen in that (visual) direction, if any
    function neighbourGroup(g, visualDir) {
        const rects = groupItems().map(gi => {
            const p = gi.mapToItem(area, 0, 0)
            return { id: gi.groupData.id, x: p.x, y: p.y, w: gi.width, h: gi.height }
        })
        const me = rects.find(r => r.id === g.id)
        const id = me ? Nav.pick(me, rects, visualDir) : ""
        return id ? tileModel.groups.find(x => x.id === id) || null : null
    }
    // Ctrl+arrow past a group's edge: into the neighbouring group (its start when moving
    // down/right, its end when moving up/left). Down past the last group of a column starts
    // a new group (Automatic arrangement; Manual just makes room below).
    function crossGroupByKey(t, g, visualDir) {
        const dir = logicalDir(visualDir)
        const n = neighbourGroup(g, visualDir)
        if (!n) {
            if (dir === "down" && !manual && g.tiles.length > 1) {
                pendingFocusId = t.id
                tileModel.moveTile(t.id, "", "", effectiveColumn(g))
            }
            return
        }
        pendingFocusId = t.id
        if (manual) {
            const cells = groupCellsOf(n)
            const x = dir === "right" ? 0 : dir === "left" ? cells - t.w : t.x
            const y = dir === "up" ? (n.rows || 0) : dir === "down" ? 0 : Math.min(t.y, n.rows || 0)
            tileModel.placeTile(t.id, n.id, Math.max(0, Math.min(cells - t.w, x)), Math.max(0, y))
            return
        }
        const toStart = dir === "down" || dir === "right"
        tileModel.moveTile(t.id, n.id, toStart && n.tiles.length ? n.tiles[0].id : "")
    }
    // Ctrl+arrows on a group's title move the whole group. The title gets the focus back once
    // the groups are rebuilt; the real model can rebuild them more than once, so this is kept
    // for a moment rather than used up by the first one.
    property string pendingHeaderFocusId: ""
    onPendingHeaderFocusIdChanged: if (pendingHeaderFocusId) headerFocusExpiry.restart()
    Timer { id: headerFocusExpiry; interval: 800; onTriggered: area.pendingHeaderFocusId = "" }
    function focusPendingHeader() {
        const gi = pendingHeaderFocusId ? groupItems().find(x => x.groupData.id === pendingHeaderFocusId) : null
        if (gi) gi.header.forceActiveFocus()
        return !!gi
    }
    function moveGroupByKey(g, visualDir) {
        if (locked) showLockedHint()
        if (!editable) return
        const dir = logicalDir(visualDir)
        const col = effectiveColumn(g)
        const inCol = tileModel.groups.filter(x => effectiveColumn(x) === col)
        const idx = inCol.findIndex(x => x.id === g.id)
        // set before moving: the model rebuilds the groups during the call
        pendingHeaderFocusId = g.id
        let ok = false
        if (dir === "up" && idx > 0) {
            ok = tileModel.moveGroup(g.id, col, inCol[idx - 1].id)
        } else if (dir === "down" && idx >= 0 && idx < inCol.length - 1) {
            ok = tileModel.moveGroup(g.id, col, idx + 2 < inCol.length ? inCol[idx + 2].id : "")
        } else if (dir === "left" && col > 0) {
            ok = tileModel.moveGroup(g.id, col - 1, "")
        } else if (dir === "right" && col + 1 < columns) {
            ok = tileModel.moveGroup(g.id, col + 1, "")
        }
        if (!ok) pendingHeaderFocusId = ""
    }
    function focusAbove(fromItem) {
        const p0 = fromItem.mapToItem(area, 0, 0)
        const me = { id: "__from__", x: p0.x, y: p0.y, w: fromItem.width, h: fromItem.height }
        const rects = tileItems().map(c => {
            const p = c.mapToItem(area, 0, 0)
            return { id: c.tileData.id, x: p.x, y: p.y, w: c.width, h: c.height, item: c }
        })
        const target = Nav.pick(me, rects, "up")
        if (target) rects.find(r => r.id === target).item.forceActiveFocus()
    }
    function focusGroupTiles(g) {
        const gi = groupItems().find(x => x.groupData.id === g.id)
        if (!gi) return
        let first = null, fp = null
        for (const c of gi.tilesItem.children) {
            if (!c.isTileDelegate || !c.visible || c.inFolder) continue
            const p = c.mapToItem(area, 0, 0)
            if (!first || p.y < fp.y - 1 || (Math.abs(p.y - fp.y) <= 1 && p.x < fp.x)) { first = c; fp = p }
        }
        if (first) first.forceActiveFocus()
    }
    // every folder a tile could be moved into (not itself, not the one it's in)
    function folderTargetsFor(t) {
        const out = []
        const visit = (list, parentId) => {
            for (const x of list || []) {
                if (x.type !== "folder") continue
                if (x.id !== t.id && !(x.children || []).some(c => c.id === t.id) && !(x.items || []).some(c => c.id === t.id))
                    out.push({ id: x.id, name: x.name || "" })
                if (nestedFolders) visit(x.items, x.id)
            }
        }
        for (const g of tileModel.groups) visit(g.tiles, "")
        return out
    }
    function logicalDir(dir) {
        if (!mirrored) return dir
        return dir === "left" ? "right" : dir === "right" ? "left" : dir
    }
    function moveByKey(t, item, visualDir, push) {
        const dir = logicalDir(visualDir)
        if (item.inFolder) { moveInFolderByKey(t, item.inFolder, dir, push); return }
        const g = groupOf(t.id)
        if (!g) return
        if (manual) {
            const nx = t.x + (dir === "left" ? -1 : dir === "right" ? 1 : 0)
            const ny = t.y + (dir === "up" ? -1 : dir === "down" ? 1 : 0)
            // past the edge (or down from the bottom row with a group below): the next group
            // (Ctrl only; Ctrl+Alt stops at the edge)
            if (nx < 0 || ny < 0 || nx + t.w > groupCellsOf(g)
                || (dir === "down" && t.y + t.h >= (g.rows || 0) && neighbourGroup(g, visualDir))) {
                if (!push) crossGroupByKey(t, g, visualDir)
                else if (dir === "down" && ny >= 0) { pendingFocusId = t.id; tileModel.nudgeTile(t.id, dir, true) }
                return
            }
            // inside the group: swap with the tile in the way (Ctrl) or push it (Ctrl+Alt)
            pendingFocusId = t.id
            if (!tileModel.nudgeTile(t.id, dir, push)) pendingFocusId = ""
            return
        }
        const idx = g.tiles.findIndex(x => x.id === t.id)
        let before
        if (dir === "left" || dir === "up") {
            if (idx <= 0) { crossGroupByKey(t, g, visualDir); return }
            before = g.tiles[idx - 1].id
        } else {
            if (idx >= g.tiles.length - 1) { crossGroupByKey(t, g, visualDir); return }
            before = idx + 2 < g.tiles.length ? g.tiles[idx + 2].id : ""
        }
        pendingFocusId = t.id
        tileModel.moveTile(t.id, g.id, before)
    }

    property var launcher: Launcher      // replaceable in tests
    // the media tile's player: its window comes forward; not running (or no task model): start it
    property var windowActivator: activatorLoader.item
    Loader { id: activatorLoader; source: "WindowActivator.qml" }
    function showPlayer(appId, storageId) {
        if (windowActivator && windowActivator.activate(appId)) return
        launcher.launchApp(storageId)
    }
    function activate(t) {
        if (t.type === "folder") {
            const topLevel = tileModel.groups.some(g => g.tiles.some(x => x.id === t.id))
            if (!topLevel) {                           // a subfolder (nested mode): pop-up on top
                popupPath = (popupPath.length ? popupPath : [openFolderId]).concat([t.id])
            } else if (folderPopup) {
                popupPath = popupPath.length === 1 && popupPath[0] === t.id ? [] : [t.id]
            } else {
                popupPath = []
                openFolderId = openFolderId === t.id ? "" : t.id
            }
            return
        }
        if (!t.installed) return
        if (t.type === "app") {
            if (area.launcher.launchApp(t.key)) area.requestClose()
        } else if (t.type === "url") {
            area.launcher.openUrl(t.url)
            area.requestClose()
        } else if (t.type === "live") {
            if (area.launcher.openLiveTile(t.feed, (appId, storageId) => area.showPlayer(appId, storageId))) area.requestClose()
        }
    }

    // ---- inline folder band geometry (per group) ----
    function bandFor(group) {
        if (!openFolderId) return null
        const f = group.tiles.find(t => t.id === openFolderId)
        if (!f) return null
        let top = f.y, bottom = f.y + f.h, grew = true
        while (grew) {   // never cut through a tall neighbour
            grew = false
            for (const t of group.tiles) {
                if (t.y < bottom && t.y + t.h > top && t.y + t.h > bottom) { bottom = t.y + t.h; grew = true }
            }
        }
        let rows = 0
        for (const c of contentsOf(f)) rows = Math.max(rows, c.y + c.h)
        // while a tile is dragged over the open folder, it grows so the tile fits below its last row
        // a folder with its own height keeps that many rows (empty ones to place tiles in).
        // No spare row below, so a full folder looks full: it grows only while a tile is pulled
        // down to its bottom edge (the row below counts as the folder while dragging)
        const own = !!f.ownHeight
        const base = own ? Math.max(rows, f.folderHeight) : rows
        const pulled = drag && hover && hover.zone === "folder" && !hover.inPopup && hover.folderId === f.id && hover.cy >= base
        return { folder: f, y: bottom, rows: base + (pulled ? Math.max(1, drag.h) : 0), base: base, own: own,
                 cells: folderCellsOf(f, group) }
    }

    // ---- drag handling ----
    function startDrag(t, item, grab, fromFolder) {
        closeMenus()
        if (!editable) { if (locked) showLockedHint(); return }
        dragColumns = colLayout.count
        drag = t
        dragFromFolder = fromFolder
        grabPos = grab
        ghost.width = item.width
        ghost.height = item.height
        ghost.tileData = t
    }
    function closeMenus() { tileMenu.close() }

    // All group delegates, column by column.
    function groupItems() {
        const out = []
        for (let c = 0; c < columnRepeater.count; ++c) {
            const col = columnRepeater.itemAt(c)
            if (!col) continue
            for (let i = 0; i < col.groupsRepeater.count; ++i) {
                const gi = col.groupsRepeater.itemAt(i)
                if (gi) out.push(gi)
            }
        }
        return out
    }
    function effectiveColumn(g) { return Math.max(0, Math.min(g.column, area.columns - 1)) }

    function hitTest(scenePos) {
        // the folder pop-up sits on top of everything
        if (popupFolder && !popupAsideForDrag) {
            const pp = folderPopupItem.mapFromItem(null, scenePos.x, scenePos.y)
            // (while dragging, a little past the right edge counts too: that widens the folder)
            const reach = drag ? area.step / 2 : 0
            if (pp.x >= 0 && pp.y >= 0 && pp.x <= folderPopupItem.width + reach && pp.y <= folderPopupItem.height + reach) {
                const p = popupGrid.mapFromItem(null, scenePos.x, scenePos.y)
                const g = groupOfFolder(popupFolder.id)
                const gw = folderCellsOf(popupFolder, g)
                const cy = Math.max(0, Math.floor(p.y / area.step))
                // past the right edge: widen the folder (like a group)
                if (drag && p.x > gw * area.step - area.metrics.cellGap / 2 && gw + drag.w <= 24) {
                    return { zone: "folder", widen: true, groupId: g ? g.id : "", folderId: popupFolder.id,
                             folderManual: !!popupFolder.manual, inPopup: true, cells: gw,
                             cx: Math.max(gw, Math.floor(p.x / area.step)), cy: cy, tile: null,
                             fx: p.x / area.step, fy: p.y / area.step }
                }
                const cx = Math.max(0, Math.min(gw - 1, Math.floor(p.x / area.step)))
                if (drag && popupFolder.ownHeight && cy >= folderPopupItem.baseRows) {
                    return { zone: "folder", grow: true, groupId: g ? g.id : "", folderId: popupFolder.id,
                             folderManual: !!popupFolder.manual, inPopup: true, cells: gw, base: folderPopupItem.baseRows,
                             cx: cx, cy: cy, tile: null, fx: p.x / area.step, fy: p.y / area.step }
                }
                const child = contentsOf(popupFolder).find(c => c.id !== drag.id && cx >= c.x && cx < c.x + c.w && cy >= c.y && cy < c.y + c.h)
                return { zone: "folder", groupId: g ? g.id : "", folderId: popupFolder.id, folderManual: !!popupFolder.manual,
                         inPopup: true, cx: cx, cy: cy, tile: child || null, fx: p.x / area.step, fy: p.y / area.step }
            }
            if (drag) popupAsideForDrag = true      // dragged out: get out of the way
        }
        // "new group" starters first: they sit below each column's last group
        for (let c = 0; c < columnRepeater.count; ++c) {
            const col = columnRepeater.itemAt(c)
            if (!col || !col.starter.visible || c !== nearestStarter) continue
            const sp = col.starter.mapFromItem(null, scenePos.x, scenePos.y)
            if (sp.x >= -area.metrics.groupGap / 2 && sp.x <= col.starter.width + area.metrics.groupGap / 2
                && sp.y >= -Kirigami.Units.smallSpacing && sp.y <= col.starter.height + area.step * 2) {
                return { zone: "newgroup", column: c }
            }
        }
        for (const gi of groupItems()) {
            const p = gi.tilesItem.mapFromItem(null, scenePos.x, scenePos.y)
            // (an open folder at the bottom can be pulled down into the row below the group)
            const extraBelow = area.metrics.cellGap + (gi.band && drag ? area.step : 0)
            if (p.x < -area.metrics.groupGap / 2 || p.x > gi.width + area.metrics.groupGap / 2
                || p.y < -gi.headerHeight || p.y > gi.tilesItem.height + extraBelow) continue
            // past the right edge: widen the group (it grows by the dragged tile's width)
            const gw = groupCellsOf(gi.groupData)
            const pastEdge = p.x > gw * area.step - area.metrics.cellGap / 2
            const canWiden = drag && !gi.band && drag.id !== "__group__" && gw + drag.w <= 24
            if (pastEdge && canWiden) {
                const cxw = Math.max(gw, Math.min(gi.displayCells - 1, Math.floor(p.x / area.step)))
                return { zone: "grid", groupId: gi.groupData.id, widen: true, cx: cxw,
                         cy: Math.max(0, Math.floor(p.y / area.step)), tile: null, under: null,
                         fx: p.x / area.step, fy: p.y / area.step }
            }
            const cy = Math.max(0, Math.floor(p.y / area.step))
            const band = gi.band
            // (no spare row: while dragging, the first row below the folder counts too,
            // then the folder grows under the pointer)
            const bandReach = band ? band.rows + (drag && band.rows === band.base ? 1 : 0) : 0
            if (band && cy >= band.y && cy < band.y + bandReach) {
                // past the open folder's right edge: widen the folder
                if (drag && drag.id !== "__group__" && p.x > band.cells * area.step - area.metrics.cellGap / 2
                    && band.cells + drag.w <= 24) {
                    return { zone: "folder", widen: true, groupId: gi.groupData.id, folderId: band.folder.id,
                             folderManual: !!band.folder.manual, cells: band.cells,
                             cx: Math.max(band.cells, Math.floor(p.x / area.step)), cy: cy - band.y, tile: null,
                             fx: p.x / area.step, fy: p.y / area.step - band.y }
                }
                const cx = Math.max(0, Math.min(band.cells - 1, Math.floor(p.x / area.step)))
                // below the bottom edge of a folder with its own height: it grows
                if (drag && band.own && cy - band.y >= band.base) {
                    return { zone: "folder", grow: true, groupId: gi.groupData.id, folderId: band.folder.id,
                             folderManual: !!band.folder.manual, cells: band.cells, base: band.base,
                             cx: cx, cy: cy - band.y, tile: null, fx: p.x / area.step, fy: p.y / area.step - band.y }
                }
                const child = contentsOf(band.folder).find(c => cx >= c.x && cx < c.x + c.w && cy - band.y >= c.y && cy - band.y < c.y + c.h)
                return { zone: "folder", groupId: gi.groupData.id, folderId: band.folder.id, folderManual: !!band.folder.manual,
                         cx: cx, cy: cy - band.y,
                         tile: child && child.id !== drag.id ? child : null, fx: p.x / area.step, fy: p.y / area.step - band.y }
            }
            const cx = Math.max(0, Math.min(gw - 1, Math.floor(p.x / area.step)))
            let target = null
            for (const t of gi.groupData.tiles) {
                const dy = band && t.y >= band.y ? band.rows : 0
                if (t.id !== drag.id && cx >= t.x && cx < t.x + t.w && cy >= t.y + dy && cy < t.y + dy + t.h) {
                    target = Object.assign({}, t, { y: t.y + dy, origY: t.y })
                    break
                }
            }
            // empty cell with a tile above it (auto mode): stack the dragged tile below that tile
            let under = null
            if (!target && !band && !manual) {
                for (const t of gi.groupData.tiles) {
                    if (t.id === drag.id || cx < t.x || cx >= t.x + t.w || t.y + t.h > cy) continue
                    if (!under || t.y + t.h > under.y + under.h) under = t
                }
            }
            return { zone: "grid", groupId: gi.groupData.id, cx: cx, cy: band && cy >= band.y + band.rows ? cy - band.rows : cy,
                     tile: target, under: under, fx: p.x / area.step, fy: p.y / area.step }
        }
        return { zone: "none" }
    }

    function updateDrag(scenePos) {
        if (!drag) return
        lastScenePos = scenePos
        const p = area.mapFromItem(null, scenePos.x, scenePos.y)
        ghost.x = p.x - grabPos.x
        ghost.y = p.y - grabPos.y
        selectStarter(scenePos)
        const h = hitTest(scenePos)
        // centre region of a tile (inner 50 %) + dwell = folder merge
        let centre = false
        if (h.tile) {
            const lx = h.fx - h.tile.x, ly = h.fy - h.tile.y
            centre = lx > h.tile.w * 0.25 && lx < h.tile.w * 0.75 && ly > h.tile.h * 0.25 && ly < h.tile.h * 0.75
            h.after = lx > h.tile.w / 2
        }
        // inside a folder, dropping onto a tile only makes a subfolder when nesting is on
        const canMerge = h.tile && centre && drag.type !== "folder"
            && (h.zone === "grid" || nestedFolders)
        if (canMerge) {
            if (dwellCandidate !== h.tile.id) { dwellCandidate = h.tile.id; mergeTargetId = ""; dwell.restart() }
        } else {
            dwellCandidate = ""; mergeTargetId = ""; dwell.stop()
        }
        hover = h
        updatePreview()
        autoScroll.direction = p.y < flick.y + Kirigami.Units.gridUnit * 2 ? -1
            : p.y > flick.y + flick.height - Kirigami.Units.gridUnit * 2 ? 1 : 0
    }

    // ---- drops from outside the tile grid (app list, search, Dolphin, desktop, task manager) ----
    readonly property var placeholder: ({ id: "__external__", type: "app", w: 2, h: 2, x: 0, y: 0, size: "medium",
                                          installed: true, name: "", iconName: "", color: "", preview: [], count: 0 })
    property bool external: false
    function hasFormat(ev, mime) { return ev.formats && ev.formats.indexOf(mime) >= 0 }
    function extEnter(scenePos) {
        external = true
        drag = placeholder
        dragFromFolder = ""
        grabPos = Qt.point(area.step * 0.5, area.step * 0.5)
        updateDrag(scenePos)
    }
    function extLeave() {
        if (!external) return
        external = false
        drag = null; hover = null; dwellCandidate = ""; mergeTargetId = ""; dwell.stop(); autoScroll.direction = 0
        preview = null; previewKey = ""; popupAsideForDrag = false
    }
    function extDrop(scenePos, ev) {
        const storageIds = []
        if (area.hasFormat(ev, "application/x-tessera-app")) {
            storageIds.push(ev.getDataAsString("application/x-tessera-app"))
        }
        let urls = ev.hasUrls ? ev.urls.slice(0, 50) : []
        const task = area.hasFormat(ev, "text/x-orgkdeplasmataskmanager_taskurl") ? ev.getDataAsString("text/x-orgkdeplasmataskmanager_taskurl") : ""
        if (task) urls = [task]
        if (storageIds.length) urls = []   // our own drags carry both; the id is exact
        updateDrag(scenePos)
        const ids = tileModel.pinDropped(storageIds, urls, task !== "")
        if (ids.length === 0) { extLeave(); return false }
        external = false
        finishDrag(ids[0])
        return true
    }

    function finishDrag(pinnedId) {
        if (!drag) return
        updateDrag(lastScenePos)
        const h = hover
        const id = pinnedId || drag.id
        let ok = false
        if (mergeTargetId) {
            ok = tileModel.mergeTiles(id, mergeTargetId)
        } else if (h && h.zone === "folder" && h.grow) {
            // dropped below the bottom of a folder with its own height: it grows to fit the tile
            if (h.folderManual) {
                const gx = Math.floor(grabPos.x / step), gy = Math.floor(grabPos.y / step)
                const x = Math.max(0, Math.min(h.cells - drag.w, h.cx - gx))
                const y = Math.max(0, h.cy - gy)
                ok = tileModel.growFolderAndDrop(id, h.folderId, Math.max(h.base, y + drag.h), x, y, "")
            } else {
                ok = tileModel.growFolderAndDrop(id, h.folderId, h.base + drag.h, 0, 0, "")
            }
        } else if (h && h.zone === "folder" && h.widen) {
            // dropped past the folder's right edge: it grows by the tile's width
            const gx = h.folderManual ? Math.floor(grabPos.x / step) : 0
            const x = Math.max(h.cells, h.cx - gx)
            const width = h.folderManual ? x + drag.w : h.cells + drag.w
            ok = tileModel.widenFolderAndDrop(id, h.folderId, width, h.folderManual ? x : 0,
                                              h.folderManual ? Math.max(0, h.cy - Math.floor(grabPos.y / step)) : 0, "")
        } else if (h && h.zone === "folder") {
            // inside a folder, tiles are arranged like in a group: placed at a cell
            // (manual folder) or put before/after the tile under the pointer (automatic)
            if (h.folderManual) {
                const gx = Math.floor(grabPos.x / step), gy = Math.floor(grabPos.y / step)
                ok = tileModel.placeInFolder(id, h.folderId, Math.max(0, h.cx - gx), Math.max(0, h.cy - gy))
            } else {
                ok = tileModel.moveInFolder(id, h.folderId, folderBefore(h))
            }
        } else if (h && h.zone === "grid" && h.widen) {
            const g = tileModel.groups.find(gr => gr.id === h.groupId)
            const gx = manual ? Math.floor(grabPos.x / step) : 0
            const x = Math.max(groupCellsOf(g), h.cx - gx)
            const width = manual ? x + drag.w : groupCellsOf(g) + drag.w
            ok = tileModel.widenGroupAndDrop(id, h.groupId, width, manual ? x : 0, manual ? Math.max(0, h.cy - Math.floor(grabPos.y / step)) : 0)
        } else if (h && h.zone === "grid" && h.under && !h.tile && !manual) {
            ok = tileModel.moveTileUnder(id, h.under.id)
        } else if (h && h.zone === "grid") {
            if (manual) {
                const gx = Math.floor(grabPos.x / step), gy = Math.floor(grabPos.y / step)
                ok = tileModel.placeTile(id, h.groupId, h.cx - gx, Math.max(0, h.cy - gy))
            } else {
                const g = tileModel.groups.find(gr => gr.id === h.groupId)
                let before = ""
                if (h.tile) {
                    const idx = g.tiles.findIndex(t => t.id === h.tile.id)
                    before = h.after ? (idx + 1 < g.tiles.length ? g.tiles[idx + 1].id : "") : h.tile.id
                    if (before === id) before = idx + 2 < g.tiles.length ? g.tiles[idx + 2].id : ""
                }
                ok = tileModel.moveTile(id, h.groupId, before)
            }
        } else if (h && h.zone === "newgroup") {
            ok = manual ? tileModel.placeTile(id, "", 0, 0, h.column) : tileModel.moveTile(id, "", "", h.column)
        }
        if (openFolderId && !tileModel.groups.some(g => g.tiles.some(t => t.id === openFolderId))) {
            openFolderId = ""  // folder dissolved
        }
        if (mergeTargetId) openFolderId = ""
        drag = null; dragFromFolder = ""; hover = null; dwellCandidate = ""; mergeTargetId = ""
        preview = null; previewKey = ""
        if (popupAsideForDrag) { popupPath = []; popupAsideForDrag = false }   // dropped outside: folder closes
        if (popupPath.length && !popupFolder) popupPath = []                   // folder dissolved
        dwell.stop(); autoScroll.direction = 0
        dragColumns = 0
    }
    // The dragged tile went away mid-drag (the layout changed underneath): its pointer grab is
    // gone, so the drag can never finish. Cancel it rather than leave the menu hanging.
    function cancelDrag() {
        if (!drag || external) return
        drag = null; dragFromFolder = ""; hover = null; dwellCandidate = ""; mergeTargetId = ""
        preview = null; previewKey = ""; popupAsideForDrag = false
        dwell.stop(); autoScroll.direction = 0
        dragColumns = 0
    }

    // automatic folder: the child to insert before (after the hovered tile's middle → its next one)
    function folderBefore(h) {
        const f = findTileData(h.folderId)
        if (!f || !h.tile) return ""
        const kids = contentsOf(f)
        const idx = kids.findIndex(t => t.id === h.tile.id)
        let before = h.after ? (idx + 1 < kids.length ? kids[idx + 1].id : "") : h.tile.id
        if (before === drag.id) before = idx + 2 < kids.length ? kids[idx + 2].id : ""
        return before
    }

    // ---- group drag (by its header) ----
    property var groupDrag: null      // group data being moved
    property var groupHover: null     // { column, beforeId, lineY }
    property point groupGrab
    function startGroupDrag(g, headerItem, grab) {
        closeMenus()
        if (!editable) { if (locked) showLockedHint(); return }
        groupDrag = g
        groupGrab = grab
        groupGhost.width = headerItem.width
        groupGhost.title = g.title
    }
    function updateGroupDrag(scenePos) {
        if (!groupDrag) return
        lastScenePos = scenePos
        const p = area.mapFromItem(null, scenePos.x, scenePos.y)
        groupGhost.x = p.x - groupGrab.x
        groupGhost.y = p.y - groupGrab.y
        // nearest column by x
        let best = 0, bestDist = Infinity
        for (let c = 0; c < columnRepeater.count; ++c) {
            const col = columnRepeater.itemAt(c)
            const cp = col.mapFromItem(null, scenePos.x, scenePos.y)
            const d = cp.x < 0 ? -cp.x : cp.x > col.width ? cp.x - col.width : 0
            if (d < bestDist) { bestDist = d; best = c }
        }
        const col = columnRepeater.itemAt(best)
        const cp = col.mapFromItem(null, scenePos.x, scenePos.y)
        let beforeId = "", lineY = -1
        for (let i = 0; i < col.groupsRepeater.count; ++i) {
            const gi = col.groupsRepeater.itemAt(i)
            if (!gi || gi.groupData.id === groupDrag.id) continue
            if (cp.y < gi.y + gi.height / 2) { beforeId = gi.groupData.id; lineY = gi.y - Kirigami.Units.smallSpacing; break }
        }
        if (lineY < 0) {
            let bottom = 0
            for (let i = 0; i < col.groupsRepeater.count; ++i) {
                const gi = col.groupsRepeater.itemAt(i)
                if (gi && gi.groupData.id !== groupDrag.id) bottom = Math.max(bottom, gi.y + gi.height)
            }
            lineY = bottom + Kirigami.Units.smallSpacing
        }
        groupHover = { column: best, beforeId: beforeId, lineY: lineY }
        autoScroll.direction = p.y < flick.y + Kirigami.Units.gridUnit * 2 ? -1
            : p.y > flick.y + flick.height - Kirigami.Units.gridUnit * 2 ? 1 : 0
    }
    function finishGroupDrag() {
        if (!groupDrag) return
        updateGroupDrag(lastScenePos)
        if (groupHover) tileModel.moveGroup(groupDrag.id, groupHover.column, groupHover.beforeId)
        groupDrag = null; groupHover = null; autoScroll.direction = 0
    }

    Timer { id: dwell; interval: 300; onTriggered: { area.mergeTargetId = area.dwellCandidate; area.preview = null; area.previewKey = "" } }
    Timer {
        id: autoScroll
        property int direction: 0
        interval: 16; repeat: true; running: direction !== 0 && (area.drag !== null || area.groupDrag !== null)
        onTriggered: {
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + direction * 8))
            if (area.drag) area.updateDrag(area.lastScenePos)
            else area.updateGroupDrag(area.lastScenePos)
        }
    }

    DropArea {
        anchors.fill: parent
        keys: []   // accept anything; extDrop() decides what can be pinned
        onEntered: (ev) => {
            const ok = area.hasFormat(ev, "application/x-tessera-app") || ev.hasUrls
                       || area.hasFormat(ev, "text/x-orgkdeplasmataskmanager_taskurl")
            if (ok && area.locked) area.showLockedHint()
            if (!ok || !area.editable) { ev.accepted = false; return }
            ev.accept(Qt.CopyAction)
            area.extEnter(mapToItem(null, ev.x, ev.y))
        }
        onPositionChanged: (ev) => area.updateDrag(mapToItem(null, ev.x, ev.y))
        onExited: area.extLeave()
        onDropped: (ev) => {
            if (area.extDrop(mapToItem(null, ev.x, ev.y), ev)) ev.accept(Qt.CopyAction)
        }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (eventPoint) => area.backgroundContextMenu(area, eventPoint.position.x, eventPoint.position.y)
    }

    WheelHandler {
        target: null
        onWheel: (event) => {
            flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY - event.angleDelta.y))
        }
    }

    TileContextMenu {
        id: tileMenu
        tileModel: area.tileModel
        recentLimit: area.metrics.recentFilesCount
        locked: area.locked
        folderTargetsFor: (t) => area.folderTargetsFor(t)
        metrics: area.metrics
        onDone: area.requestClose()
        onCustomColorRequested: (t) => {
            colorDialog.tileId = t.id
            colorDialog.selectedColor = /^#[0-9a-fA-F]{6}$/.test(t.color || "") ? t.color : Kirigami.Theme.highlightColor
            colorDialog.open()
        }
        onImageRequested: (t) => { imageDialog.tileId = t.id; imageDialog.open() }
        onRenameRequested: (t) => area.renameFolder(t.id)
    }
    ColorDialog {
        id: colorDialog
        property string tileId
        title: i18nc("@title:window", "Tile Colour")
        onAccepted: {
            const c = selectedColor
            const hex = (v) => ("0" + Math.round(v * 255).toString(16)).slice(-2)
            area.tileModel.setTileColor(tileId, "#" + hex(c.r) + hex(c.g) + hex(c.b))
        }
    }
    FileDialog {
        id: imageDialog
        property string tileId
        title: i18nc("@title:window", "Choose a Tile Background")
        nameFilters: [i18nc("@item:inlistbox", "Images (*.png *.jpg *.jpeg *.webp *.svg *.bmp *.gif)")]
        currentFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        onAccepted: area.tileModel.setTileImage(tileId, selectedFile)
    }

    component TileDelegate: Tile {
        id: td
        readonly property bool isTileDelegate: true
        transform: Scale { origin.x: td.width / 2; xScale: area.mirrored ? -1 : 1 }
        renaming: area.renamingId === tileData.id
        onRenameAccepted: (text) => area.commitRename(tileData.id, text)
        onRenameCancelled: { area.renamingId = ""; td.forceActiveFocus() }
        property string inFolder: ""
        onNavigationKey: (event) => area.handleTileKey(tileData, td, event)
        onActiveFocusChanged: if (activeFocus) area.focusedTileId = tileData.id
        Component.onCompleted: if (area.pendingFocusId === tileData.id) Qt.callLater(() => {
            if (area.pendingFocusId === td.tileData.id) { area.pendingFocusId = ""; td.forceActiveFocus() }
        })
        metrics: area.metrics
        isDragSource: area.drag !== null && area.drag.id === tileData.id
        isDropTarget: area.mergeTargetId === tileData.id
        folderOpen: area.openFolderId === tileData.id
        onActivated: (t) => area.activate(t)
        onContextMenuRequested: (t, item, x, y) => tileMenu.openFor(t, item, x, y)
        onDragStarted: (t, item, grab) => area.startDrag(t, item, grab, td.inFolder)
        onDragMoved: (pos) => area.updateDrag(pos)
        onDragFinished: Qt.callLater(area.finishDrag)   // not while the handler is mid-signal
        onDragLost: Qt.callLater(area.cancelDrag)
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: area.metrics.tilePadding
        anchors.rightMargin: 0
        clip: true
        interactive: false            // mouse drags belong to tiles; the wheel still scrolls
        contentWidth: width
        contentHeight: flow.height + area.step * 3
        boundsBehavior: Flickable.StopAtBounds
        PC3.ScrollBar.vertical: PC3.ScrollBar {}

        // Columns are placed explicitly: a Row would skip empty (zero-height)
        // columns and stack them at x = 0.
        Item {
            id: flow
            width: area.colLayout.total
            height: childrenRect.height
            x: area.mirrored ? Math.max(0, flick.width - width) : 0
            transform: Scale { origin.x: flow.width / 2; xScale: area.mirrored ? -1 : 1 }

            Repeater {
                id: columnRepeater
                model: area.columns
                Column {
                    id: col
                    required property int index
                    readonly property var colGroups: area.tileModel.groups.filter(g => area.effectiveColumn(g) === index)
                    readonly property alias groupsRepeater: groupRepeater
                    readonly property alias starter: starterBox
                    x: area.colLayout.xs[index] || 0
                    width: area.cellsPx(area.colLayout.widths[index] || area.metrics.groupCells)
                    spacing: Kirigami.Units.gridUnit

                    Repeater {
                        id: groupRepeater
                        model: col.colGroups
                        GroupDelegate {}
                    }

                    // "New group" starter: looks like an empty group (a header, and the dragged
                    // tile's spot under it); a tile dropped here starts a new group in this spot.
                    Item {
                        id: starterBox
                        objectName: "newGroupStarter"
                        readonly property bool targeted: area.hover !== null && area.hover.zone === "newgroup" && area.hover.column === col.index
                        visible: area.drag !== null
                        opacity: area.nearestStarter === col.index ? 1 : 0
                        width: area.cellsPx(area.colLayout.widths[col.index] || area.metrics.groupCells)
                        height: Kirigami.Units.gridUnit * 1.5 + Kirigami.Units.smallSpacing + area.step * 2
                        PC3.Label {
                            id: starterLabel
                            objectName: "newGroupHeader"
                            width: Math.min(implicitWidth, parent.width)   // sized to the text: sits at the left like a title
                            height: Kirigami.Units.gridUnit * 1.5
                            transform: Scale { origin.x: starterLabel.width / 2; xScale: area.mirrored ? -1 : 1 }
                            text: i18nc("@info:placeholder", "Name group")
                            opacity: starterBox.targeted ? 0.8 : 0.5
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignLeft
                        }
                        Rectangle { // where the tile would go
                            objectName: "newGroupSpot"
                            visible: starterBox.targeted && area.drag !== null
                            y: starterLabel.height + Kirigami.Units.smallSpacing
                            x: area.mirrored ? parent.width - width : 0
                            width: area.drag ? area.drag.w * area.step - area.metrics.cellGap : 0
                            height: area.drag ? area.drag.h * area.step - area.metrics.cellGap : 0
                            color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                            border.width: 2
                            border.color: Kirigami.Theme.highlightColor
                        }
                    }
                }
            }
        }

        Rectangle { // group-move insertion line (columns sit at y = 0, so column y == content y)
            readonly property Item col: area.groupHover ? columnRepeater.itemAt(area.groupHover.column) : null
            visible: col !== null
            x: !col ? 0 : area.mirrored ? flow.x + flow.width - col.x - col.width : flow.x + col.x
            width: col ? col.width : 0
            height: 3
            y: area.groupHover ? area.groupHover.lineY - 1 : 0
            color: Kirigami.Theme.highlightColor
        }
    }

    component GroupDelegate: Column {
        id: groupItem
        required property var modelData
        readonly property var groupData: modelData
        readonly property var band: area.bandFor(modelData)
        readonly property alias tilesItem: tilesBox
        readonly property real headerHeight: header.height + spacing
        readonly property alias header: header
        // grows by the dragged tile's width while a tile hovers past its right edge
        readonly property int dragCols: area.drag && area.hover && area.hover.widen && area.hover.zone === "grid" && area.hover.groupId === modelData.id ? area.drag.w : 0
        // an open folder can be wider than its group (and grows while a tile is dragged past its edge)
        readonly property int displayCells: Math.max(area.groupCellsOf(modelData) + dragCols, area.openBandCells(modelData))
        width: area.cellsPx(displayCells)
        spacing: Kirigami.Units.smallSpacing
        opacity: area.groupDrag && area.groupDrag.id === modelData.id ? 0.35 : 1

        GroupHeader {
            id: header
            width: parent.width
            transform: Scale { origin.x: header.width / 2; xScale: area.mirrored ? -1 : 1 }
            groupData: groupItem.modelData
        }
        Item {
            id: tilesBox
            width: parent.width
            // sized by the tiles inside (rows), plus an open folder's band
            // While a tile is dragged over this group, it grows by the tile's height so
            // there is room to drop below the bottom row.
            readonly property int dragRows: area.drag && area.hover && area.hover.groupId === groupItem.modelData.id ? area.drag.h : 0
            height: Math.max(area.step, (groupItem.modelData.rows + (groupItem.band ? groupItem.band.rows : 0) + dragRows) * area.step - area.metrics.cellGap)

            // inline folder band
            Rectangle {
                visible: groupItem.band !== null
                x: -area.metrics.cellGap * 2
                width: parent.width + area.metrics.cellGap * 4
                y: groupItem.band ? groupItem.band.y * area.step - area.metrics.cellGap : 0
                height: groupItem.band ? groupItem.band.rows * area.step : 0
                color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
                border.width: area.hover && area.hover.zone === "folder" && !area.hover.tile ? 2 : 0
                border.color: Kirigami.Theme.highlightColor
            }
            Rectangle { // automatic folder: insertion bar before/after the hovered tile
                objectName: "folderInsertIndicator"
                readonly property var h: area.hover
                visible: area.drag !== null && h !== null && h.zone === "folder" && !h.folderManual && !!h.tile
                         && !area.mergeTargetId && h.groupId === groupItem.modelData.id && groupItem.band !== null
                z: 5
                width: 3
                x: visible ? (h.tile.x + (h.after ? h.tile.w : 0)) * area.step - area.metrics.cellGap / 2 - 1 : 0
                y: visible ? (groupItem.band.y + h.tile.y) * area.step : 0
                height: visible ? h.tile.h * area.step - area.metrics.cellGap : 0
                color: Kirigami.Theme.highlightColor
            }
            Rectangle { // manual folder: target cell outline
                objectName: "folderPlaceIndicator"
                readonly property var h: area.hover
                visible: area.drag !== null && h !== null && h.zone === "folder" && !!h.folderManual && !h.widen
                         && !area.mergeTargetId && h.groupId === groupItem.modelData.id && groupItem.band !== null
                z: 5
                x: visible ? Math.max(0, Math.min(area.openBandCells(groupItem.modelData) - area.drag.w, h.cx - Math.floor(area.grabPos.x / area.step))) * area.step : 0
                y: visible ? (groupItem.band.y + Math.max(0, h.cy - Math.floor(area.grabPos.y / area.step))) * area.step : 0
                width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
            Repeater {
                model: groupItem.band ? area.contentsOf(groupItem.band.folder) : []
                TileDelegate {
                    required property var modelData
                    tileData: modelData
                    inFolder: groupItem.band.folder.id
                    displayY: modelData.y + groupItem.band.y
                }
            }

            Repeater {
                model: groupItem.modelData.tiles
                TileDelegate {
                    required property var modelData
                    tileData: modelData
                    displayY: modelData.y + (groupItem.band && modelData.y >= groupItem.band.y ? groupItem.band.rows : 0)
                    // only tiles staying in this group slide; tiles leaving it stay put
                    previewPos: area.preview && area.preview[modelData.id] && groupItem.modelData.tiles.some(t => t.id === modelData.id)
                                ? area.preview[modelData.id] : null
                }
            }

            // drop indicators
            Rectangle { // manual mode: target cell outline
                readonly property var h: area.hover
                visible: area.drag !== null && area.manual && !area.mergeTargetId && h !== null && !h.widen
                         && h.zone === "grid" && h.groupId === groupItem.modelData.id
                x: visible ? Math.max(0, Math.min(area.groupCellsOf(groupItem.modelData) - area.drag.w, h.cx - Math.floor(area.grabPos.x / area.step))) * area.step : 0
                y: visible ? Math.max(0, h.cy - Math.floor(area.grabPos.y / area.step)) * area.step : 0
                width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
            Rectangle { // past the right edge: the new column(s) the group grows into
                objectName: "widenIndicator"
                readonly property var h: area.hover
                readonly property int gw: area.groupCellsOf(groupItem.modelData)
                visible: area.drag !== null && h !== null && !!h.widen && h.zone === "grid" && h.groupId === groupItem.modelData.id
                x: visible ? (area.manual ? Math.max(gw, h.cx - Math.floor(area.grabPos.x / area.step)) : gw) * area.step : 0
                y: visible && area.manual ? Math.max(0, h.cy - Math.floor(area.grabPos.y / area.step)) * area.step : 0
                width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
            Rectangle { // past an open folder's right edge: where the tile lands as the folder grows
                objectName: "folderWidenIndicator"
                readonly property var h: area.hover
                visible: area.drag !== null && h !== null && !!h.widen && h.zone === "folder" && !h.inPopup
                         && h.groupId === groupItem.modelData.id && groupItem.band !== null
                x: visible ? (h.folderManual ? Math.max(h.cells, h.cx - Math.floor(area.grabPos.x / area.step)) : h.cells) * area.step : 0
                y: visible ? (groupItem.band.y + (h.folderManual ? Math.max(0, h.cy - Math.floor(area.grabPos.y / area.step)) : 0)) * area.step : 0
                width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
            Rectangle { // below a (automatic) folder's bottom edge: the rows it grows by
                objectName: "folderGrowIndicator"
                readonly property var h: area.hover
                visible: area.drag !== null && h !== null && !!h.grow && !h.folderManual && !h.inPopup
                         && h.groupId === groupItem.modelData.id && groupItem.band !== null
                x: 0
                y: visible ? (groupItem.band.y + h.base) * area.step : 0
                width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
            Rectangle { // auto mode: outline where the tile lands when stacked below another
                objectName: "underIndicator"
                readonly property var h: area.hover
                visible: area.drag !== null && !area.manual && !area.mergeTargetId && h !== null && h.zone === "grid"
                         && !h.tile && !!h.under && h.groupId === groupItem.modelData.id
                x: visible ? Math.max(0, Math.min(area.groupCellsOf(groupItem.modelData) - area.drag.w, h.under.x)) * area.step : 0
                y: visible ? (h.under.y + h.under.h) * area.step : 0
                width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
            }
            Rectangle { // auto mode: insertion bar before/after the target tile
                readonly property var h: area.hover
                visible: area.drag !== null && !area.manual && !area.mergeTargetId && h !== null
                         && h.zone === "grid" && h.tile !== null && h.groupId === groupItem.modelData.id
                width: 3
                x: visible ? (h.tile.x + (h.after ? h.tile.w : 0)) * area.step - area.metrics.cellGap / 2 - 1 : 0
                y: visible ? h.tile.y * area.step : 0
                height: visible ? h.tile.h * area.step - area.metrics.cellGap : 0
                color: Kirigami.Theme.highlightColor
            }
        }
    }

    // Group title: click to rename, drag to move the whole group.
    component GroupHeader: Item {
        id: hdr
        required property var groupData
        property bool editing: false
        height: Kirigami.Units.gridUnit * 1.5
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: groupData.title ? i18nc("@info accessible", "Group %1, press to rename", groupData.title)
                                         : i18nc("@info accessible", "Unnamed group, press to name it")
        Keys.onReturnPressed: if (area.editable) startEdit(); else area.showLockedHint()
        Keys.onEnterPressed: if (area.editable) startEdit(); else area.showLockedHint()
        Keys.onSpacePressed: if (area.editable) startEdit(); else area.showLockedHint()
        // Ctrl+arrows move the group; Down goes to its tiles
        Keys.onPressed: (event) => {
            const dir = ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down" })[event.key]
            if (hdr.editing) return
            if (area.handleUndoKey(event)) return
            if (!dir) return
            if (event.modifiers & Qt.ControlModifier) {
                area.moveGroupByKey(hdr.groupData, dir)
                event.accepted = true
            } else if (dir === "down" && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier))) {
                area.focusGroupTiles(hdr.groupData)
                event.accepted = true
            } else if (dir === "up" && !(event.modifiers & (Qt.AltModifier | Qt.ShiftModifier))) {
                area.focusAbove(hdr)            // the tiles of the group above
                event.accepted = true
            }
        }
        Component.onCompleted: if (area.pendingHeaderFocusId === groupData.id) Qt.callLater(() => {
            if (area.pendingHeaderFocusId === hdr.groupData.id) hdr.forceActiveFocus()
        })
        function startEdit() { editing = true; field.text = groupData.title; field.forceActiveFocus(); field.selectAll() }
        function commit() {
            if (!editing) return
            editing = false
            area.tileModel.setGroupTitle(groupData.id, field.text)
            hdr.forceActiveFocus()
        }

        // keyboard focus: the same look as a focused tile (Tessera outline or the theme's frame)
        Rectangle {
            objectName: "groupFocusFrame"
            anchors.fill: parent
            visible: hdr.activeFocus && !hdr.editing && !area.metrics.themeFocus
            radius: Kirigami.Units.cornerRadius
            color: "transparent"
            border.width: 2
            border.color: Qt.alpha(area.metrics.highlightOverride ? area.metrics.highlightOverride : Kirigami.Theme.highlightColor, 0.9)
        }
        Loader {
            anchors.fill: parent
            active: hdr.activeFocus && !hdr.editing && area.metrics.themeFocus
            sourceComponent: KSvg.FrameSvgItem {
                objectName: "groupFocusFrame"
                imagePath: "widgets/button"
                prefix: ["toolbutton-focus", "focus"]
                anchors {
                    fill: parent
                    leftMargin: -margins.left; topMargin: -margins.top
                    rightMargin: -margins.right; bottomMargin: -margins.bottom
                }
            }
        }
        PC3.Label {
            anchors.fill: parent
            anchors.rightMargin: grip.width
            visible: !hdr.editing
            text: hdr.groupData.title || ((headerHover.hovered || hdr.activeFocus) ? i18nc("@info:placeholder", "Name group") : "")
            opacity: hdr.groupData.title ? 1 : 0.6
            elide: Text.ElideRight
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
        }
        Kirigami.Icon {
            id: grip
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: Kirigami.Units.iconSizes.small; height: width
            source: "drag-handle-symbolic"
            visible: !hdr.editing && !area.locked && (headerHover.hovered || groupMove.active)
            opacity: 0.6
        }
        PC3.TextField {
            id: field
            anchors.fill: parent
            visible: hdr.editing
            placeholderText: i18nc("@info:placeholder", "Name group")
            maximumLength: 120
            onAccepted: hdr.commit()
            onActiveFocusChanged: if (!activeFocus && hdr.editing) hdr.commit()
            Keys.onEscapePressed: (event) => { hdr.editing = false; hdr.forceActiveFocus(); event.accepted = true }
        }

        MouseArea { // right-click: group options
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            enabled: !hdr.editing
            onClicked: (mouse) => groupMenu.popup(hdr, mouse.x, mouse.y)
        }
        PC3.Menu {
            // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
            onVisibleChanged: Menus.track(this)
            id: groupMenu
            readonly property int widest: Math.max(1, ...hdr.groupData.tiles.map(t => t.w))
            PC3.MenuItem {
                text: i18nc("@action:inmenu", "Rename group…")
                icon.name: "edit-rename"
                onTriggered: hdr.startEdit()
            }
            PC3.Menu {
                // while open, Tessera takes clicks over its whole window (the menu may go past what it draws)
                onVisibleChanged: Menus.track(this)
                title: i18nc("@title:menu", "Group width")
                icon.name: "distribute-horizontal-x"
                enabled: !area.locked
                Repeater {
                    // groups fit their tiles, so in manual placement a wider width would just be
                    // trimmed again: offer up to the current width (narrower rearranges the tiles)
                    model: (area.manual ? Math.min(12, area.groupCellsOf(hdr.groupData)) : 12) - Math.min(12, groupMenu.widest) + 1
                    PC3.MenuItem {
                        required property int index
                        readonly property int cells: groupMenu.widest + index
                        text: cells === area.metrics.groupCells
                              ? i18ncp("@action:inmenu group width", "%1 tile (default)", "%1 tiles (default)", cells)
                              : i18ncp("@action:inmenu group width", "%1 tile", "%1 tiles", cells)
                        checkable: true
                        checked: area.groupCellsOf(hdr.groupData) === cells
                        onTriggered: area.tileModel.setGroupWidth(hdr.groupData.id, cells)
                    }
                }
            }
            onClosed: hdr.forceActiveFocus()
        }
        HoverHandler { id: headerHover; cursorShape: groupMove.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor; enabled: !hdr.editing }
        TapHandler {
            enabled: !hdr.editing
            onTapped: if (area.editable) hdr.startEdit(); else area.showLockedHint()
        }
        DragHandler {
            id: groupMove
            target: null
            enabled: !hdr.editing
            dragThreshold: Kirigami.Units.gridUnit / 2
            onActiveChanged: {
                if (active) area.startGroupDrag(hdr.groupData, hdr, centroid.pressPosition)
                else Qt.callLater(area.finishGroupDrag)
            }
            onCentroidChanged: if (active) area.updateGroupDrag(centroid.scenePosition)
        }
    }

    // ---- folder pop-up ----
    MouseArea { // click outside the pop-up closes it
        anchors.fill: parent
        visible: folderPopupItem.visible
        z: 49
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: area.popupPath = []
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.25) }
    }
    Rectangle {
        id: folderPopupItem
        objectName: "folderPopup"
        readonly property var folderData: area.popupFolder
        readonly property var group: folderData ? area.groupOfFolder(folderData.id) : null
        readonly property int cells: area.folderCellsOf(folderData, group)
                                     + (area.drag && area.hover && area.hover.widen && area.hover.inPopup ? area.drag.w : 0)
        readonly property var contents: folderData ? area.contentsOf(folderData) : []
        readonly property int baseRows: {
            let r = 1
            for (const c of contents) r = Math.max(r, c.y + c.h)
            return folderData && folderData.ownHeight ? Math.max(r, folderData.folderHeight) : r
        }
        // grows downwards while a tile is dragged over it (position stays put, see y)
        // grows only while a tile is pulled down past its last row (no spare row otherwise)
        readonly property int rows: baseRows + (area.drag && area.hover && area.hover.inPopup && area.hover.cy >= baseRows ? area.drag.h : 0)
        readonly property real baseHeight: popupHeader.height + area.cellsPx(baseRows) + 3 * Kirigami.Units.largeSpacing
        visible: folderData !== null && !area.popupAsideForDrag
        z: 50
        width: area.cellsPx(cells) + 2 * Kirigami.Units.largeSpacing
        height: Math.min(area.height - 2 * Kirigami.Units.gridUnit,
                         popupHeader.height + area.cellsPx(rows) + 3 * Kirigami.Units.largeSpacing)
        // based on the width without drag growth, so it grows to the right under the pointer
        x: Math.max(0, (area.width - area.cellsPx(area.folderCellsOf(folderData, group)) - 2 * Kirigami.Units.largeSpacing) / 2)
        // based on the size without drag growth, so the pop-up never moves under the pointer
        y: Math.max(Kirigami.Units.gridUnit, (area.height - baseHeight) / 3)
        radius: area.metrics.tileRadius
        color: Kirigami.Theme.backgroundColor
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.2)
        Accessible.role: Accessible.Grouping
        Accessible.name: folderData ? (folderData.name || i18nc("@label accessible", "Folder")) : ""
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }   // clicks inside don't close it

        RowLayout {
            id: popupHeader
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Kirigami.Units.largeSpacing }
            PC3.ToolButton {
                objectName: "folderPopupBack"
                visible: area.popupPath.length > 1
                icon.name: LayoutMirroring.enabled ? "go-next" : "go-previous"
                text: i18nc("@action:button", "Back")
                display: PC3.AbstractButton.IconOnly
                PC3.ToolTip.text: text
                PC3.ToolTip.visible: hovered
                onClicked: area.closeFolder()
            }
            PlasmaExtras.Heading {
                Layout.fillWidth: true
                level: 4
                elide: Text.ElideRight
                text: folderPopupItem.folderData
                      ? (folderPopupItem.folderData.name || i18nc("@title folder without a name", "Folder")) : ""
            }
            PC3.ToolButton {
                icon.name: "window-close"
                text: i18nc("@action:button", "Close folder")
                display: PC3.AbstractButton.IconOnly
                PC3.ToolTip.text: text
                PC3.ToolTip.visible: hovered
                onClicked: area.popupPath = []
            }
        }
        Flickable {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: popupHeader.bottom
                      margins: Kirigami.Units.largeSpacing }
            clip: true
            contentHeight: popupGrid.height
            interactive: false
            Item {
                id: popupGrid
                objectName: "folderPopupGrid"
                transform: Scale { origin.x: popupGrid.width / 2; xScale: area.mirrored ? -1 : 1 }
                width: area.cellsPx(folderPopupItem.cells)
                height: area.cellsPx(folderPopupItem.rows)
                Repeater {
                    model: folderPopupItem.contents
                    TileDelegate {
                        required property var modelData
                        tileData: modelData
                        inFolder: folderPopupItem.folderData ? folderPopupItem.folderData.id : ""
                        displayY: modelData.y
                    }
                }
                Rectangle { // manual folder: target cell
                    readonly property var h: area.hover
                    visible: area.drag !== null && h !== null && !!h.inPopup && !!h.folderManual && !h.widen && !area.mergeTargetId
                    z: 5
                    x: visible ? Math.max(0, Math.min(folderPopupItem.cells - area.drag.w, h.cx - Math.floor(area.grabPos.x / area.step))) * area.step : 0
                    y: visible ? Math.max(0, h.cy - Math.floor(area.grabPos.y / area.step)) * area.step : 0
                    width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                    height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                    color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                    border.width: 2
                    border.color: Kirigami.Theme.highlightColor
                }
                Rectangle { // past the right edge: where the tile lands as the folder grows
                    objectName: "popupWidenIndicator"
                    readonly property var h: area.hover
                    visible: area.drag !== null && h !== null && !!h.inPopup && !!h.widen
                    z: 5
                    x: visible ? (h.folderManual ? Math.max(h.cells, h.cx - Math.floor(area.grabPos.x / area.step)) : h.cells) * area.step : 0
                    y: visible && h.folderManual ? Math.max(0, h.cy - Math.floor(area.grabPos.y / area.step)) * area.step : 0
                    width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                    height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                    color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                    border.width: 2
                    border.color: Kirigami.Theme.highlightColor
                }
                Rectangle { // below the bottom edge (automatic folder): the rows it grows by
                    readonly property var h: area.hover
                    visible: area.drag !== null && h !== null && !!h.inPopup && !!h.grow && !h.folderManual
                    z: 5
                    y: visible ? h.base * area.step : 0
                    width: visible ? area.drag.w * area.step - area.metrics.cellGap : 0
                    height: visible ? area.drag.h * area.step - area.metrics.cellGap : 0
                    color: Qt.alpha(Kirigami.Theme.highlightColor, 0.25)
                    border.width: 2
                    border.color: Kirigami.Theme.highlightColor
                }
                Rectangle { // automatic folder: insertion bar
                    readonly property var h: area.hover
                    visible: area.drag !== null && h !== null && !!h.inPopup && !h.folderManual && !!h.tile && !area.mergeTargetId
                    z: 5
                    width: 3
                    x: visible ? (h.tile.x + (h.after ? h.tile.w : 0)) * area.step - area.metrics.cellGap / 2 - 1 : 0
                    y: visible ? h.tile.y * area.step : 0
                    height: visible ? h.tile.h * area.step - area.metrics.cellGap : 0
                    color: Kirigami.Theme.highlightColor
                }
            }
        }
    }

    Rectangle { // group drag ghost
        id: groupGhost
        property string title
        visible: area.groupDrag !== null
        height: Kirigami.Units.gridUnit * 1.5
        z: 100
        color: Qt.alpha(Kirigami.Theme.highlightColor, 0.35)
        border.width: 1
        border.color: Kirigami.Theme.highlightColor
        PC3.Label {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.smallSpacing
            text: groupGhost.title || i18nc("@info", "Unnamed group")
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }

    Tile { // drag ghost, follows the pointer
        id: ghost
        visible: area.drag !== null && !area.external && area.drag.id !== "__external__"
        tileData: area.drag || ({ x: 0, y: 0, w: 1, h: 1, type: "app", installed: true, name: "", iconName: "", size: "small", color: "", preview: [], count: 0 })
        metrics: area.metrics
        draggable: false
        opacity: 0.85
        z: 100
        enabled: false
        displayY: 0
    }

    PlasmaExtras.PlaceholderMessage {
        anchors.centerIn: parent
        visible: area.tileModel.ready && area.tileModel.tileCount === 0
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 20)
        iconName: "view-app-grid-symbolic"
        text: i18nc("@info", "No tiles yet")
        explanation: i18nc("@info", "Right-click an app or a search result and choose \"Pin to Start\".")
    }
    Rectangle {   // "Layout is locked", shown for a moment when something would have changed it
        objectName: "lockedHint"
        visible: lockedHintTimer.running && area.noticeText !== ""
        z: 200
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; margins: Kirigami.Units.largeSpacing }
        width: hintRow.implicitWidth + 2 * Kirigami.Units.largeSpacing
        height: hintRow.implicitHeight + Kirigami.Units.largeSpacing
        radius: height / 2
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.95)
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.2)
        RowLayout {
            id: hintRow
            anchors.centerIn: parent
            Kirigami.Icon { source: area.noticeIcon; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
            PC3.Label { text: area.noticeText }
        }
    }
    PC3.Label {
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; margins: Kirigami.Units.smallSpacing }
        visible: area.tileModel.readOnly
        text: i18nc("@info", "This layout was saved by a newer version of Tessera and is read-only.")
        wrapMode: Text.Wrap
    }
}
