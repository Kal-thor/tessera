import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// The Places panel (side bar → Places): favourites, Dolphin's places, network, drives,
// recent and frequently used files. Opening is the launcher's job: the panel only asks.
TestCase {
    id: test
    name: "PlacesPanel"
    when: windowShown
    width: 600; height: 800
    visible: true
    function i18nc(c, t) { let s = t; for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i]); return s }
    function i18n(t) { return t }
    Component {
        id: panelComp
        UI.PlacesPanel {
            width: 500; height: 780
            placesData: [{ id: 0, name: "Home", iconName: "user-home", url: "file:///home/user", group: "places" },
                         { id: 1, name: "Downloads", iconName: "folder-download", url: "file:///home/user/Downloads", group: "places" }]
            networkData: [{ id: 2, name: "Network", iconName: "folder-network", url: "remote:/", group: "network" }]
            devicesData: [{ id: 3, name: "USB stick", iconName: "drive-removable-media-usb", url: "", group: "devices", setupNeeded: true, canEject: true }]
            recentData: [{ name: "notes.txt", iconName: "text-plain", url: "file:///home/user/notes.txt", isDir: false }]
            frequentData: [{ name: "Projects", iconName: "folder", url: "file:///home/user/Projects", isDir: true }]
            describe: (url) => ({ name: url.split("/").pop(), iconName: "text-plain", exists: true })
        }
    }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name)
        return null
    }
    // Kickoff-style: a category list on the left (Computer, History, Frequently used; Favorites
    // once you have some), the chosen category's entries on the right.
    function categoryNames(p) { return p.categories.map(c => c.id) }
    function test_categories() {
        const p = createTemporaryObject(panelComp, test)
        compare(categoryNames(p), ["computer", "history", "frequent"], "no favourites: no Favorites category")
        compare(p.category, "computer", "starts on Computer")
        compare(p.rows.map(r => r.entry.name), ["Home", "Downloads", "Network", "USB stick"])
        verify(find(p, "section-places").visible && find(p, "section-network").visible && find(p, "section-devices").visible)
        verify(!find(p, "section-recent").visible)
        mouseClick(find(p, "category-history"))
        compare(p.category, "history")
        compare(p.rows.map(r => r.entry.name), ["notes.txt"])
        verify(!find(p, "heading-recent").visible, "a single-section category needs no heading")
        mouseClick(find(p, "category-frequent"))
        compare(p.rows.map(r => r.entry.name), ["Projects"])
        p.favorites = ["file:///home/user/todo.md"]
        compare(categoryNames(p), ["favorites", "computer", "history", "frequent"])
        wait(0)                                         // new category: laid out on the next polish
        mouseClick(find(p, "category-favorites"))
        compare(p.rows[0].entry.name, "todo.md")
        p.favorites = []
        compare(p.category, "computer", "its category went away: back to Computer")
    }
    function test_categoriesFollowSettings() {
        const p = createTemporaryObject(panelComp, test, { sections: ["places", "devices", "frequent"] })
        p.favorites = ["file:///x"]
        compare(categoryNames(p), ["computer", "frequent"])
        compare(p.rows.map(r => r.section), ["places", "places", "devices"])
        const q = createTemporaryObject(panelComp, test, { sections: ["recent"] })
        compare(categoryNames(q), ["history"])
        compare(q.category, "history", "starts on the first one there is")
    }
    function test_emptyCategoryStillShown() {
        // History with nothing in it yet: still listed, with a short note instead of a blank page
        const p = createTemporaryObject(panelComp, test, { recentData: [] })
        compare(categoryNames(p), ["computer", "history", "frequent"])
        mouseClick(find(p, "category-history"))
        verify(find(p, "emptyNote").visible)
    }
    function test_categoryKeyboard() {
        const p = createTemporaryObject(panelComp, test)
        p.forceActiveFocus()
        tryVerify(() => p.Window.activeFocusItem && p.Window.activeFocusItem.objectName === "place-places-0")
        keyClick(Qt.Key_Left)
        compare(p.Window.activeFocusItem.objectName, "category-computer", "Left: to the categories")
        keyClick(Qt.Key_Down)
        compare(p.category, "history", "Down picks the next category")
        keyClick(Qt.Key_Right)
        tryVerify(() => p.Window.activeFocusItem.objectName === "place-recent-0", 1000, "Right: into its entries")
        keyClick(Qt.Key_Left); keyClick(Qt.Key_Up); keyClick(Qt.Key_Up)
        compare(p.category, "computer", "stops at the top")
        // categories have names for screen readers and say which one is chosen
        verify(find(p, "category-computer").Accessible.name.length > 0)
        verify(find(p, "category-computer").checked)
    }
    function test_clickAsksToOpen() {
        const p = createTemporaryObject(panelComp, test)
        const asked = []
        p.openRequested.connect(e => asked.push(e))
        waitForRendering(p)
        const row = find(p, "place-devices-0")
        tryVerify(() => row.mapToItem(p, 0, 0).x > 0, 1000, "laid out beside the categories")
        verify(row.width > p.width / 2, "the entries get most of the room: " + row.width)
        mouseClick(row)
        compare(asked.length, 1)
        compare(asked[0].group, "devices", "devices carry their id so they can be mounted first")
        compare(asked[0].id, 3)
    }
    function test_favouriteEdits() {
        const p = createTemporaryObject(panelComp, test)
        const edits = []
        p.favoritesEdited.connect(l => { edits.push(l); p.favorites = l })
        p.toggleFavorite("file:///home/user/notes.txt")
        p.toggleFavorite("file:///home/user/Projects")
        compare(p.favorites, ["file:///home/user/notes.txt", "file:///home/user/Projects"])
        verify(p.isFavorite("file:///home/user/Projects"))
        p.moveFavorite("file:///home/user/Projects", -1)
        compare(p.favorites, ["file:///home/user/Projects", "file:///home/user/notes.txt"])
        p.moveFavorite("file:///home/user/Projects", -1)
        compare(p.favorites[0], "file:///home/user/Projects", "already first")
        p.toggleFavorite("file:///home/user/Projects")
        compare(p.favorites, ["file:///home/user/notes.txt"])
        compare(edits.length, 4)
    }
    function test_menuOffersTheRightThings() {
        const p = createTemporaryObject(panelComp, test)
        p.favorites = ["file:///home/user/notes.txt"]
        const m = p.contextMenu
        m.entry = p.entriesFor("recent")[0]
        verify(m.favoriteItem.text.indexOf("Remove") === 0, "already a favourite")
        verify(m.folderItem.available, "files: open the containing folder")
        verify(!m.ejectItem.available)
        m.entry = p.entriesFor("devices")[0]
        verify(m.ejectItem.available, "drives can be safely removed")
        verify(!m.favoriteItem.available, "a drive with no address yet can't be a favourite")
        m.entry = p.entriesFor("places")[0]
        verify(m.favoriteItem.text.indexOf("Add") === 0)
        verify(m.pinItem.available, "Pin to Start")
        const pins = []
        p.pinRequested.connect(e => pins.push(e.url))
        m.pinItem.triggered()
        compare(pins, ["file:///home/user"])
    }
    function test_keyboard() {
        const p = createTemporaryObject(panelComp, test)
        const asked = []
        p.openRequested.connect(e => asked.push(e.name))
        let closed = 0
        p.closeRequested.connect(() => ++closed)
        p.forceActiveFocus()
        tryVerify(() => p.Window.activeFocusItem && p.Window.activeFocusItem.objectName === "place-places-0", 1000, "starts on the first entry")
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
        compare(p.Window.activeFocusItem.objectName, "place-network-0", "Down crosses sections")
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Return)
        compare(asked, ["Downloads"])
        keyClick(Qt.Key_Escape)
        compare(closed, 1)
        // every entry has a name for screen readers
        for (const r of p.rows) verify(find(p, "place-" + r.section + "-" + r.index).Accessible.name.length > 0)
    }
}
