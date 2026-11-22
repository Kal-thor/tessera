import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import "../../package/contents/ui" as UI

// Backup / restore / start over live in Settings → Backup, not in the tile right-click menu.
TestCase {
    id: test
    name: "ConfigBackup"
    when: windowShown
    width: 800; height: 600
    Component {
        id: configComp
        QtObject {
            property string layoutId: ""   // no id: the page never opens a real layout file in tests
            property string tileColor: "clear"
            function keys() { return ["layoutId", "tileColor"] }
        }
    }
    Component { id: pageComp; UI.ConfigBackup {} }
    Component { id: menuComp; UI.BackgroundContextMenu {} }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        const kids = (item.contentItem && item.contentItem !== item ? [item.contentItem] : []).concat(item.children || [])
        for (const c of kids) { const f = find(c, name); if (f) return f }
        return null
    }
    function test_pageHasTheActions() {
        const page = createTemporaryObject(pageComp, test, { config: createTemporaryObject(configComp, test) })
        verify(page)
        for (const n of ["backUpButton", "restoreButton", "startOverButton"]) {
            const b = find(page, n)
            verify(b, n)
            verify(b.enabled, n + " enabled")
        }
        verify(!find(page, "backupStatus").visible, "no message until something happened")
        for (const k of page.config.keys()) verify(!(("cfg_" + k) in page), "no cfg_ values: Apply can't undo a restore")
    }
    function test_notInTheRightClickMenu() {
        const menu = createTemporaryObject(menuComp, test)
        for (let i = 0; i < menu.count; ++i) {
            const it = menu.itemAt(i)
            verify(!it || ["backUpAction", "restoreAction", "startOverAction"].indexOf(it.objectName) < 0, it ? it.objectName : "")
        }
    }
}
