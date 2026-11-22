import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import "../../package/contents/ui" as UI

// Settings → Saved layouts: save, load, rename, export, delete, import
TestCase {
    id: test
    name: "ConfigSavedLayouts"
    when: windowShown
    width: 900; height: 700
    visible: true
    function i18nc(c, t) { let s = t; for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i]); return s }
    Component {
        id: configComp
        QtObject {
            property string layoutId: ""
            property int tileScale: 100
            function keys() { return ["layoutId", "tileScale"] }
        }
    }
    Component {
        id: savedComp
        QtObject {
            property int revision: 0
            property var items: [{ id: "w", name: "Work", hasSettings: true }, { id: "p", name: "Play", hasSettings: false }]
            property var calls: []
            function list() { return items }
            function exists(n) { return items.some(i => i.name.toLowerCase() === n.toLowerCase()) }
            function save(n, l, s) { calls.push(["save", n]); items = items.concat([{ id: "n", name: n, hasSettings: false }]); revision++; return "" }
            function read(id) { calls.push(["read", id]); return { ok: true, name: "Work", layout: "{}", settings: {} } }
            function rename(id, n) { calls.push(["rename", id, n]); revision++; return "" }
            function remove(id) { calls.push(["remove", id]); items = items.filter(i => i.id !== id); revision++; return true }
            function exportTo(id, url) { calls.push(["export", id]); return "" }
            function importFrom(url) { calls.push(["import"]); return { ok: true, name: "X" } }
        }
    }
    Component {
        id: modelComp
        QtObject {
            property bool readOnly: false
            property var replaced: []
            function layoutJson() { return "{}" }
            function replaceLayout(j) { replaced.push(j); return true }
        }
    }
    Component { id: pageComp; UI.ConfigSavedLayouts {} }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        const kids = (item.contentItem && item.contentItem !== item ? [item.contentItem] : []).concat(item.children || [])
        for (const c of kids) { const f = find(c, name); if (f) return f }
        return null
    }
    // an item's contentItem is often also one of its children: visit each item once
    function findAll(item, name, out, seen) {
        out = out || []
        seen = seen || new Set()
        if (!item || seen.has(item)) return out
        seen.add(item)
        if (item.objectName === name && item.visible !== false) out.push(item)
        const kids = (item.contentItem && item.contentItem !== item ? [item.contentItem] : []).concat(item.children || [])
        for (const c of kids) findAll(c, name, out, seen)
        return out
    }
    function setup() {
        const saved = createTemporaryObject(savedComp, test)
        const model = createTemporaryObject(modelComp, test)
        const page = createTemporaryObject(pageComp, test, { config: createTemporaryObject(configComp, test), saved: saved, tileModel: model, file: { writeSafetyCopy: () => "" } })
        return { page: page, saved: saved, model: model }
    }
    function test_listAndActions() {
        const s = setup()
        tryVerify(() => findAll(s.page, "savedLayoutRow").length === 2)
        const rows = findAll(s.page, "savedLayoutRow")
        compare(rows.map(r => r.layoutName), ["Work", "Play"])
        // load
        find(rows[0], "loadSavedButton").clicked()
        compare(s.model.replaced.length, 1)
        verify(find(s.page, "savedStatus").visible)
        // rename (inline field)
        find(rows[1], "renameSavedButton").clicked()
        const field = find(rows[1], "renameSavedField")
        verify(field.visible)
        field.text = "Games"
        field.accepted()
        compare(s.saved.calls.filter(c => c[0] === "rename")[0], ["rename", "p", "Games"])
        // delete asks first
        find(rows[1], "deleteSavedButton").clicked()
        compare(s.saved.calls.filter(c => c[0] === "remove").length, 0, "not before confirming")
        s.page.confirmDelete()
        compare(s.saved.calls.filter(c => c[0] === "remove")[0], ["remove", "p"])
        tryVerify(() => findAll(s.page, "savedLayoutRow").length === 1)
    }
    function test_saveFromThePage() {
        const s = setup()
        const field = find(s.page, "newLayoutName")
        const button = find(s.page, "saveNewLayoutButton")
        verify(!button.enabled, "needs a name")
        field.text = "Evening"
        verify(button.enabled)
        button.clicked()
        compare(s.saved.calls.filter(c => c[0] === "save")[0], ["save", "Evening"])
        tryVerify(() => findAll(s.page, "savedLayoutRow").length === 3)
        compare(field.text, "", "cleared after saving")
        field.text = "work"
        compare(button.text, "Replace")
    }
    function test_kickoffButton() {
        const s = setup()
        const b = find(s.page, "importKickoffButton")
        verify(b && b.enabled, "Import Kickoff Favourites on the page")
        s.page.kickoffReader = { read: () => ({ items: [], notInstalled: 0 }) }
        b.clicked()
        verify(find(s.page, "savedStatus").visible)
        verify(s.page.failed)
    }
    function test_emptyState() {
        const s = setup()
        s.saved.items = []
        s.saved.revision++
        tryVerify(() => findAll(s.page, "savedLayoutRow").length === 0)
        verify(find(s.page, "noSavedLayoutsLabel").visible)
    }
}
