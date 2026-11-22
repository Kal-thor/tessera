import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Import Kickoff favourites: what's read, what's added, and what the user is told.
TestCase {
    id: test
    name: "KickoffImport"
    when: windowShown
    width: 400; height: 300
    visible: true
    function i18nc(c, t) { let s = t; for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i]); return s }
    function i18ncp(c, one, many, n) { let s = (n === 1 ? one : many).replace("%1", n); for (let i = 4; i < arguments.length; ++i) s = s.replace("%" + (i - 2), arguments[i]); return s }

    QtObject {
        id: reader
        property var result: ({ items: [{ app: "a.desktop" }, { url: "file:///home/user/Projects" }, { app: "b.desktop" }], notInstalled: 1 })
        function read() { return result }
    }
    QtObject {
        id: model
        property bool readOnly: false
        property var calls: []
        property var result: ({ added: 2, alreadyPinned: 1, groupId: "g" })
        function addFavoritesGroup(title, items) { calls.push([title, items.length]); return result }
    }
    UI.KickoffImport { id: importer; reader: reader; tileModel: model }

    function init() { model.calls = []; model.readOnly = false }
    function test_imports() {
        const r = importer.run()
        verify(r.ok)
        compare(model.calls, [["Favourites", 3]])
        compare(r.text, "Added 2 Kickoff favourites in a new group, “Favourites”. 1 was already pinned. 1 isn't installed any more. Ctrl+Z undoes it.")
    }
    function test_nothingNew() {
        model.result = { added: 0, alreadyPinned: 3, groupId: "" }
        const r = importer.run()
        verify(r.ok)
        compare(r.text, "Your Kickoff favourites are all pinned already.")
        model.result = { added: 2, alreadyPinned: 1, groupId: "g" }
    }
    function test_noFavourites() {
        reader.result = { items: [], notInstalled: 0 }
        const r = importer.run()
        verify(!r.ok)
        compare(model.calls.length, 0)
        compare(r.text, "Kickoff has no favourites to import.")
        reader.result = { items: [{ app: "a.desktop" }], notInstalled: 0 }
    }
    function test_readOnly() {
        model.readOnly = true
        const r = importer.run()
        verify(!r.ok)
        compare(model.calls.length, 0)
    }
}
