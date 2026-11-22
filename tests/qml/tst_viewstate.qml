import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// What the launcher shows: tiles, the app list, or the Places panel, and how the side bar's
// All apps (menu) and Places buttons switch between them.
TestCase {
    name: "ViewState"
    Component { id: comp; UI.ViewState {} }
    function test_allAppsLeavesPlaces_data() {
        return [{ tag: "app list starts hidden", hidden: true }, { tag: "app list beside the tiles", hidden: false }]
    }
    function test_allAppsLeavesPlaces(d) {
        // the bug: in Places, All apps did nothing (the list changed underneath the panel)
        const v = createTemporaryObject(comp, this, { listHiddenMode: d.hidden })
        v.togglePlaces()
        verify(v.placesShown)
        verify(!v.appListShown, "the menu button isn't shown as active while in Places")
        v.toggleAppList()
        verify(!v.placesShown, "Places closes")
        verify(v.listVisible, "and the app list shows")
        verify(v.appListShown)
    }
    function test_allAppsLeavesPlacesEvenIfTheListWasOpen() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true })
        v.toggleAppList()
        verify(v.listVisible)
        v.togglePlaces()
        v.toggleAppList()
        verify(!v.placesShown)
        verify(v.listVisible, "shows the list rather than toggling it off")
    }
    function test_normalToggles() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true })
        verify(!v.listVisible)
        v.toggleAppList(); verify(v.listVisible)
        v.toggleAppList(); verify(!v.listVisible)
        const w = createTemporaryObject(comp, this, { listHiddenMode: false })
        verify(w.listVisible)
        w.toggleAppList(); verify(!w.listVisible, "collapses")
        w.toggleAppList(); verify(w.listVisible)
        w.togglePlaces(); verify(w.placesShown)
        w.togglePlaces(); verify(!w.placesShown)
    }
    // live: All apps, then Places, then Places again went back to All apps; closing Places
    // should leave you on the tiles
    function test_placesClosesToTheTiles_data() {
        return [{ tag: "hidden list", share: false }, { tag: "hidden list beside the tiles", share: true }]
    }
    function test_placesClosesToTheTiles(d) {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true, listShares: d.share, placesShares: d.share })
        v.toggleAppList()
        verify(v.listVisible)
        v.togglePlaces()
        verify(v.placesShown)
        v.togglePlaces()
        verify(!v.placesShown, "Places closes")
        verify(!v.listVisible, "to the tiles, not All apps")
        verify(!v.tilesHidden)
    }
    function test_alwaysShownListStaysAfterPlaces() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: false })
        v.togglePlaces(); v.togglePlaces()
        verify(v.listVisible, "an always-shown list is still there")
    }
    function test_reset() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true })
        v.toggleAppList(); v.togglePlaces()
        v.reset()
        verify(!v.placesShown && !v.listVisible)
    }
    // ---- sharing the tile space: the list (when it starts hidden) and Places can open in a
    // column beside the tiles instead of over them ----
    function test_defaultsCover() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true })
        v.toggleAppList()
        compare(v.column, "", "no side column")
        verify(v.listCovers, "the list covers the tiles, as before")
        verify(!v.tilesHidden === false)
        v.togglePlaces()
        verify(v.placesCovers)
        verify(v.tilesHidden)
    }
    function test_hiddenListShares() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true, listShares: true })
        compare(v.column, "", "starts with just the tiles")
        verify(!v.columnTakesRoom)
        v.toggleAppList()
        compare(v.column, "list", "beside the tiles")
        verify(!v.listCovers && !v.tilesHidden)
        verify(v.columnTakesRoom, "the menu widens for it")
        v.toggleAppList()
        compare(v.column, "")
        verify(!v.columnTakesRoom, "and narrows again")
        // typing with the list closed: results cover everything, the menu doesn't widen
        v.searching = true
        compare(v.column, "")
        verify(v.listCovers)
        verify(!v.columnTakesRoom)
    }
    function test_placesShare_data() {
        return [{ tag: "list always shown", hidden: false }, { tag: "list starts hidden", hidden: true }]
    }
    function test_placesShare(d) {
        const v = createTemporaryObject(comp, this, { listHiddenMode: d.hidden, placesShares: true })
        v.togglePlaces()
        compare(v.column, "places", "Places takes the column")
        verify(!v.placesCovers && !v.tilesHidden, "the tiles stay")
        verify(v.columnTakesRoom)
        v.togglePlaces()
        compare(v.column, d.hidden ? "" : "list")
        compare(v.columnTakesRoom, !d.hidden)
    }
    function test_alwaysShownListIsUnchanged() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: false, listShares: true })
        compare(v.column, "list")
        verify(v.columnTakesRoom)
        v.togglePlaces()
        verify(v.placesCovers, "Places still covers unless it shares too")
        verify(v.columnTakesRoom, "the menu keeps its width")
    }
    // live bug: while the list opened beside the tiles, the tiles hid for a frame (a binding
    // read another's old value). Every change must be seen consistently by everything.
    function test_noInBetweenStates() {
        const v = createTemporaryObject(comp, this, { listHiddenMode: true, listShares: true, placesShares: true })
        const seen = []
        v.tilesHiddenChanged.connect(() => seen.push(v.tilesHidden))
        v.listCoversChanged.connect(() => seen.push("covers " + v.listCovers))
        for (const step of [() => v.toggleAppList(), () => v.togglePlaces(), () => v.toggleAppList(), () => v.togglePlaces(), () => v.togglePlaces()])
            step()
        compare(seen, [], "the tiles never hide when everything shares")
    }
}
