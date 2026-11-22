import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Right-click on empty space: Undo / Redo for mouse users
TestCase {
    id: test
    name: "BackgroundMenuUndo"
    when: windowShown
    width: 300; height: 300
    visible: true
    function i18nc(c, t) { return t }
    function i18n(t) { return t }
    QtObject {
        id: model
        property bool canUndo: false
        property bool canRedo: false
        property var calls: []
        function undo() { calls.push("undo"); return true }
        function redo() { calls.push("redo"); return true }
        function pinLive() {}
    }
    UI.BackgroundContextMenu { id: menu; tileModel: model }
    SignalSpy { id: lockSpy; target: menu; signalName: "lockToggled" }
    SignalSpy { id: loadSpy; target: menu; signalName: "loadLayout" }
    SignalSpy { id: saveSpy; target: menu; signalName: "saveLayoutRequested" }
    SignalSpy { id: manageSpy; target: menu; signalName: "manageLayoutsRequested" }
    SignalSpy { id: kickoffSpy; target: menu; signalName: "importKickoffRequested" }
    function item(name) {
        for (let i = 0; i < menu.count; ++i) {
            const it = menu.itemAt(i)
            if (!it) continue
            if (it.objectName === name) return it
            if (it.subMenu && it.subMenu.objectName === name) return it.subMenu
        }
        return null
    }
    function test_undoRedoItems() {
        const u = item("undoLayout"), r = item("redoLayout")
        verify(u && r)
        verify(!u.enabled && !r.enabled, "nothing to undo yet")
        model.canUndo = true
        verify(u.enabled)
        u.triggered()
        compare(model.calls, ["undo"])
        model.canRedo = true
        r.triggered()
        compare(model.calls, ["undo", "redo"])
    }
    function test_lockItem() {
        const l = item("lockLayout")
        verify(l, "Lock layout item")
        verify(l.checkable)
        menu.locked = false
        verify(!l.checked)
        l.triggered()
        compare(lockSpy.count, 1)
        compare(lockSpy.signalArguments[0][0], true, "asks to lock")
        menu.locked = true
        verify(l.checked)
    }
    // Layouts ▸ saved ones (click to load), Save current layout as…, Manage layouts…
    function test_layoutsSubmenu() {
        menu.savedLayouts = [{ id: "w", name: "Work" }, { id: "p", name: "Play" }]
        const sub = item("layoutsMenu")
        verify(sub, "Layouts submenu")
        const names = []
        let work = null, save = null, manage = null, kickoff = null
        for (let i = 0; i < sub.count; ++i) {
            const it = sub.itemAt(i)
            if (!it) continue
            if (it.layoutId) names.push(it.text)
            if (it.layoutId === "w") work = it
            if (it.objectName === "saveLayoutAs") save = it
            if (it.objectName === "manageLayouts") manage = it
            if (it.objectName === "importKickoffFavorites") kickoff = it
        }
        compare(names, ["Work", "Play"])
        work.triggered()
        compare(loadSpy.count, 1)
        compare(loadSpy.signalArguments[0][0], "w")
        save.triggered()
        compare(saveSpy.count, 1)
        manage.triggered()
        compare(manageSpy.count, 1)
        verify(kickoff, "Import Kickoff Favourites")
        kickoff.triggered()
        compare(kickoffSpy.count, 1)
        menu.savedLayouts = []
        let none = null
        for (let i = 0; i < sub.count; ++i) if (sub.itemAt(i) && sub.itemAt(i).objectName === "noSavedLayouts") none = sub.itemAt(i)
        verify(none && !none.enabled, "says there are none yet")
    }
}
