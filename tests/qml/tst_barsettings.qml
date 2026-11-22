import QtQuick
import QtTest
TestCase {
    name: "BarSettings"
    function settings(json) {
        const c = Qt.createComponent("../../package/contents/ui/BarSettings.qml")
        verify(c.status === Component.Ready, c.errorString())
        return createTemporaryObject(c, this, {layoutJson: json || ""})
    }
    function test_orderVisibilityPlacementRoundTrip() {
        const s = settings()
        compare(s.rows.filter(r => r.visible).map(r => r.id), ["menu", "user", "places", "documents", "pictures", "settings", "power", "fullscreen"])
        s.layoutJson = s.moved("power", "menu", "bottom")
        compare(s.rows[0].id, "power")
        compare(s.rows[0].placement, "bottom")
        s.layoutJson = s.updated("documents", "visible", false)
        verify(!s.rows.find(r => r.id === "documents").visible)
        const copy = settings(s.layoutJson)
        compare(copy.rows, s.rows)
        s.layoutJson = '[{"id":"power","placement":"bad"},{"id":"power"},{"id":"evil"}]'
        compare(s.rows.length, 14)
        compare(s.rows[1].placement, "side")
        s.layoutJson = 'broken'
        compare(s.rows[0].id, "menu")
    }
    function test_savedLayoutsGainPlaces() {
        // a layout saved before Places existed: it's added (after the others), not lost
        const s = settings('[{"id":"power"},{"id":"user"},{"id":"documents"},{"id":"pictures"},{"id":"settings"}]')
        compare(s.rows.filter(r => r.visible).map(r => r.id), ["menu", "power", "user", "documents", "pictures", "settings", "places", "fullscreen"])
    }
    // the full-screen switch (asked for on the bar): saved bars get it, shown, at the end
    function test_savedBarsGainFullScreen() {
        const s = settings('[{"id":"menu"},{"id":"places"},{"id":"home","visible":true},{"id":"power"}]')
        const ids = s.rows.filter(r => r.visible).map(r => r.id)
        compare(ids[ids.length - 1], "fullscreen")
        const own = settings('[{"id":"fullscreen","visible":false},{"id":"power"}]')
        verify(!own.rows.find(r => r.id === "fullscreen").visible, "hidden stays hidden")
    }
    function test_spacers() {
        const s = settings()
        s.layoutJson = s.withSpacer("gap", "side", "documents")
        s.layoutJson = s.withSpacer("stretch", "side", "")
        const kinds = s.rows.map(r => r.kind)
        compare(kinds.filter(k => k === "gap").length, 1)
        compare(kinds.filter(k => k === "stretch").length, 1)
        const gap = s.rows.find(r => r.kind === "gap")
        compare(s.rows[s.rows.indexOf(gap) + 1].id, "documents", "inserted before documents")
        compare(s.rows[s.rows.length - 1].kind, "stretch", "appended")
        verify(/^gap-\d+$/.test(gap.id))
        // spacers move like actions and survive a round trip
        s.layoutJson = s.moved(gap.id, "user", "bottom")
        compare(s.rows[1].id, gap.id); compare(s.rows[1].placement, "bottom")
        compare(settings(s.layoutJson).rows, s.rows)
        // each spacer has its own id
        s.layoutJson = s.withSpacer("gap", "side", "")
        const ids = s.rows.filter(r => r.kind !== "action").map(r => r.id)
        compare(new Set(ids).size, ids.length)
        // removal: spacers only
        s.layoutJson = s.removed(gap.id)
        verify(!s.rows.find(r => r.id === gap.id))
        compare(s.removed("power"), JSON.stringify(s.rows), "actions can't be removed, only hidden")
    }
    function test_spacerInputIsBounded() {
        const rows = []
        for (let i = 0; i < 200; ++i) rows.push({id: "gap-" + i})
        rows.push({id: "stretch-1"}, {id: "gap-x"}, {id: "gap-99999999"}, {id: "stretch-1"})
        const s = settings(JSON.stringify(rows))
        const spacers = s.rows.filter(r => r.kind !== "action")
        compare(spacers.length, 20, "at most 20 spacers")
        verify(!s.rows.find(r => r.id === "gap-x") && !s.rows.find(r => r.id === "gap-99999999"))
        compare(s.withSpacer("gap", "side", ""), JSON.stringify(s.rows), "full: nothing added")
        compare(s.rows.filter(r => r.kind === "action").length, 14)
    }
    // more shortcuts: Downloads, Music, Videos, Home, Network, File manager — offered, hidden
    // until turned on, so nobody's bar changes by itself
    function test_moreShortcutsStartHidden() {
        const extra = ["downloads", "music", "videos", "home", "network", "filemanager"]
        for (const json of ["", '[{"id":"power"},{"id":"user"}]']) {
            const s = settings(json)
            for (const id of extra) {
                const row = s.rows.find(r => r.id === id)
                verify(row, id + " offered")
                verify(!row.visible, id + " hidden by default")
                compare(row.kind, "action")
            }
        }
        const s = settings()
        s.layoutJson = s.updated("downloads", "visible", true)
        verify(settings(s.layoutJson).rows.find(r => r.id === "downloads").visible, "turned on: kept")
    }
    // your own folders: a name and an address, added and removed in Settings
    function test_folders() {
        const s = settings()
        s.layoutJson = s.withFolder("file:///home/user/Projects", "Projects", "side", "settings")
        const f = s.rows.find(r => r.kind === "action" && s.isFolder(r.id))
        verify(f)
        verify(/^folder-\d+$/.test(f.id))
        compare(f.url, "file:///home/user/Projects")
        compare(f.label, "Projects")
        verify(f.visible)
        compare(s.rows[s.rows.indexOf(f) + 1].id, "settings", "placed before Settings")
        compare(settings(s.layoutJson).rows, s.rows, "round trip")
        s.layoutJson = s.withFolder("sftp://server/srv", "", "bottom", "")
        const g = s.rows[s.rows.length - 1]
        compare(g.label, "srv", "no name: the folder's own")
        compare(g.placement, "bottom")
        verify(g.id !== f.id)
        s.layoutJson = s.removed(f.id)
        verify(!s.rows.find(r => r.id === f.id), "folders can be removed")
    }
    function test_folderInputIsValidated() {
        const long = "x".repeat(500)
        const rows = [{id: "folder-1", url: "file:///ok", label: long},
                      {id: "folder-2", url: "javascript:alert(1)", label: "bad"},
                      {id: "folder-3", url: "", label: "empty"},
                      {id: "folder-4", url: "not a url", label: "bad"},
                      {id: "folder-5", url: "file:///" + "a".repeat(5000), label: "huge"},
                      {id: "folder-x", url: "file:///ok", label: "bad id"}]
        for (let i = 10; i < 60; ++i) rows.push({id: "folder-" + i, url: "file:///f" + i, label: "f"})
        const s = settings(JSON.stringify(rows))
        const folders = s.rows.filter(r => s.isFolder(r.id))
        compare(folders[0].label.length, 60, "names are cut to 60 characters")
        for (const bad of ["folder-2", "folder-3", "folder-4", "folder-5", "folder-x"])
            verify(!s.rows.find(r => r.id === bad), bad + " dropped")
        compare(folders.length, 20, "at most 20 folders")
        compare(s.withFolder("file:///more", "more", "side", ""), JSON.stringify(s.rows), "full: nothing added")
        compare(s.withFolder("javascript:x", "x", "side", ""), JSON.stringify(s.rows), "bad address: nothing added")
    }
    function test_menuButtonMovesButStays() {
        // the All apps / menu button: movable like the rest, never hidden
        const s = settings('[{"id":"user"},{"id":"menu","visible":false}]')
        verify(s.rows.find(r => r.id === "menu").visible, "can't be hidden")
        compare(s.rows[1].id, "menu", "its saved place is kept")
        s.layoutJson = s.updated("menu", "visible", false)
        verify(s.rows.find(r => r.id === "menu").visible)
        s.layoutJson = s.moved("menu", "", "bottom")
        compare(s.rows[s.rows.length - 1].id, "menu")
        compare(s.rows[s.rows.length - 1].placement, "bottom", "can go to the bottom bar")
        // layouts saved before it was movable: it goes first, where it always was
        compare(settings('[{"id":"power"},{"id":"user"}]').rows[0].id, "menu")
    }
    // with a side and a bottom bar, the corner where they meet holds one item
    function test_cornerHoldsOneItem() {
        const s = Qt.createQmlObject('import "../../package/contents/ui" as UI; UI.BarSettings {}', this)
        s.layoutJson = '[{"id":"power","placement":"corner"},{"id":"user","placement":"corner"},{"id":"gap-1","placement":"corner"}]'
        const corner = s.rows.filter(r => r.placement === "corner")
        compare(corner.map(r => r.id), ["power"], "one item; the rest go to the bottom bar")
        compare(s.rows.find(r => r.id === "user").placement, "bottom")
        compare(s.rows.find(r => r.id === "gap-1").placement, "bottom", "no spacers in the corner")
        // moving another item in: the one there moves out to the bottom bar
        s.layoutJson = s.moved("menu", "", "corner")
        compare(s.rows.filter(r => r.placement === "corner").map(r => r.id), ["menu"])
        compare(s.rows.find(r => r.id === "power").placement, "bottom")
        // spacers can't go there
        s.layoutJson = s.moved("gap-1", "", "corner")
        compare(s.rows.find(r => r.id === "gap-1").placement, "bottom")
        compare(s.rows.filter(r => r.placement === "corner").map(r => r.id), ["menu"])
        compare(JSON.parse(s.updated("menu", "placement", "corner")).find(r => r.id === "menu").placement, "corner")
        s.destroy()
    }
}
