import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Back up / restore / start over: what gets collected, applied, and the safety copy first.
TestCase {
    id: test
    name: "BackupActions"
    function i18nc(c, t) { let s = t; for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i]); return s }
    // stands in for Plasmoid.configuration (a property map with keys())
    Component {
        id: configComp
        QtObject {
            property string tileColor: "clear"
            property int tileScale: 100
            property bool launcherFloat: false
            property real weatherLatitude: 999
            property var placesFavorites: []
            property string layoutId: "mine"
            // Plasma's configuration also lists each key's default as "<key>Default"
            property string tileColorDefault: "clear"
            property int tileScaleDefault: 100
            function keys() { return ["tileColor", "tileScale", "launcherFloat", "weatherLatitude", "placesFavorites", "layoutId",
                                      "tileColorDefault", "tileScaleDefault"] }
        }
    }
    Component {
        id: modelComp
        QtObject {
            property string json: '{"format":"tessera-layout","version":1,"groups":[]}'
            property var replaced: []
            property int resets: 0
            function layoutJson() { return json }
            function replaceLayout(j) { replaced.push(j); return true }
            function resetToStarter() { resets++; return true }
        }
    }
    Component {
        id: fileComp
        QtObject {
            property var written: []
            property var safety: []
            property var toRead: ({ ok: true, layout: "L", settings: {} })
            property string failWrite: ""
            function write(url, layout, settings) { written.push([String(url), layout, settings]); return failWrite }
            function read(url) { return toRead }
            function writeSafetyCopy(layout, settings) { safety.push([layout, settings]); return "" }
        }
    }
    Component {
        id: savedComp
        QtObject {
            property var saves: []
            property var toRead: ({ ok: true, name: "Work", layout: "W", settings: { tileScale: 120 } })
            function save(name, layout, settings) { saves.push([name, layout, settings]); return "" }
            function read(id) { return toRead }
        }
    }
    Component { id: actionsComp; UI.BackupActions {} }
    function setup() {
        const config = createTemporaryObject(configComp, test)
        const model = createTemporaryObject(modelComp, test)
        const file = createTemporaryObject(fileComp, test)
        const saved = createTemporaryObject(savedComp, test)
        const a = createTemporaryObject(actionsComp, test, { config: config, tileModel: model, file: file, saved: saved })
        return { a: a, config: config, model: model, file: file, saved: saved }
    }
    // Saved layouts: tiles only, or tiles and settings
    function test_saveNamed() {
        const s = setup()
        verify(s.a.saveNamed("Work", false))
        compare(s.saved.saves[0][0], "Work")
        compare(s.saved.saves[0][1], s.model.json)
        compare(Object.keys(s.saved.saves[0][2]).length, 0, "tiles only: no settings")
        verify(s.a.saveNamed("Full", true))
        compare(s.saved.saves[1][2].tileScale, 100, "with settings")
        verify(!("layoutId" in s.saved.saves[1][2]))
    }
    function test_loadSaved() {
        const s = setup()
        verify(s.a.loadSaved("id1"))
        compare(s.file.safety.length, 1, "a safety copy first (settings can't be undone)")
        compare(s.model.replaced, ["W"])
        compare(s.config.tileScale, 120, "its settings are applied")
        // tiles-only layout leaves the settings alone
        s.saved.toRead = { ok: true, name: "T", layout: "T", settings: {} }
        s.config.tileScale = 90
        verify(s.a.loadSaved("id2"))
        compare(s.config.tileScale, 90)
        // unreadable: nothing changes
        s.saved.toRead = { ok: false, error: "damaged" }
        verify(!s.a.loadSaved("id3"))
        compare(s.a.lastError, "damaged")
        compare(s.model.replaced.length, 2)
    }
    function test_collect() {
        const s = setup()
        s.config.placesFavorites = ["file:///home/user/Downloads"]
        const got = s.a.collectSettings()
        compare(got.tileColor, "clear")
        compare(got.tileScale, 100)
        compare(got.launcherFloat, false)
        compare(got.placesFavorites, ["file:///home/user/Downloads"])
        verify(!("layoutId" in got), "this widget's own layout id stays with the widget")
        verify(!("tileColorDefault" in got) && !("tileScaleDefault" in got), "Plasma's default values aren't settings")
        const r = s.a.applySettings({ tileColorDefault: "none" })
        compare(r.applied, 0)
        compare(s.config.tileColorDefault, "clear")
    }
    function test_export() {
        const s = setup()
        verify(s.a.exportTo("file:///tmp/b.json"))
        compare(s.file.written.length, 1)
        compare(s.file.written[0][1], s.model.json)
        compare(s.file.written[0][2].tileColor, "clear")
        s.file.failWrite = "disk full"
        verify(!s.a.exportTo("file:///tmp/b.json"))
        compare(s.a.lastError, "disk full")
    }
    function test_applyChecksTypes() {
        const s = setup()
        const r = s.a.applySettings({ tileColor: "clearmatte", tileScale: 80, launcherFloat: true, weatherLatitude: 51.5,
                                      placesFavorites: ["file:///x"], layoutId: "theirs",
                                      unknownKey: "x", tileColorTypo: 1, tileScale2: 3 })
        compare(s.config.tileColor, "clearmatte")
        compare(s.config.tileScale, 80)
        compare(s.config.launcherFloat, true)
        compare(s.config.weatherLatitude, 51.5)
        compare(s.config.placesFavorites, ["file:///x"])
        compare(s.config.layoutId, "mine", "never taken from a backup")
        compare(r.applied, 5)
        // wrong types are skipped, not coerced
        s.a.applySettings({ tileScale: "big", launcherFloat: "yes", tileColor: 7, placesFavorites: "file:///y" })
        compare(s.config.tileScale, 80)
        compare(s.config.launcherFloat, true)
        compare(s.config.tileColor, "clearmatte")
        compare(s.config.placesFavorites, ["file:///x"])
    }
    function test_restoreMakesASafetyCopyFirst() {
        const s = setup()
        s.file.toRead = { ok: true, layout: "NEW", settings: { tileColor: "none" } }
        verify(s.a.restoreFrom("file:///tmp/b.json"))
        compare(s.file.safety.length, 1, "the current state is kept")
        compare(s.file.safety[0][0], s.model.json)
        compare(s.model.replaced, ["NEW"])
        compare(s.config.tileColor, "none")
    }
    function test_badBackupChangesNothing() {
        const s = setup()
        s.file.toRead = { ok: false, error: "The file isn't a Tessera backup." }
        verify(!s.a.restoreFrom("file:///tmp/b.json"))
        compare(s.a.lastError, "The file isn't a Tessera backup.")
        compare(s.model.replaced.length, 0)
        compare(s.file.safety.length, 0)
        compare(s.config.tileColor, "clear")
    }
    function test_startOver() {
        const s = setup()
        verify(s.a.startOver())
        compare(s.file.safety.length, 1)
        compare(s.model.resets, 1)
        compare(s.config.tileColor, "clear", "settings are kept: only the tiles start over")
    }
}
