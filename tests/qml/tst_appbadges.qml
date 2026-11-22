import QtQuick
import QtTest
import Tessera.Native
import "../../package/contents/ui" as UI

// Launcher badges (counts and progress apps publish) on tiles and app rows, and an app's
// recent files in its right-click menus.
TestCase {
    id: test
    name: "AppBadgesAndRecent"
    when: windowShown
    width: 800; height: 600
    visible: true
    function i18nc(context, text) {
        let s = text
        for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i])
        return s
    }
    function i18ncp(context, singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count) }

    UI.Metrics { id: metrics }
    function tileData(size, extra) {
        const w = size === "small" ? 1 : size === "medium" ? 2 : 4
        const h = size === "large" ? 4 : size === "small" ? 1 : 2
        return Object.assign({ id: "t", type: "app", key: "no.such.app.desktop", name: "Mail", iconName: "mail-message",
                               size: size, x: 0, y: 0, w: w, h: h, color: "", image: "", installed: true,
                               feed: "", liveEnabled: true, children: [], preview: [], count: 0 }, extra || {})
    }
    Component { id: tileComp; UI.Tile {} }
    Component { id: rowComp; UI.AppRow {} }
    Component { id: appMenuComp; UI.AppContextMenu {} }
    Component { id: tileMenuComp; UI.TileContextMenu {} }
    Component { id: spyComp; SignalSpy { signalName: "recentChosen" } }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        return null
    }
    function count(item) { let n = 1; for (const c of item.children) n += count(c); return n }

    // ---- badges ----
    function test_tileCountAndProgress() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("medium") })
        verify(!find(tile, "liveBadge").visible, "no badge by default")
        compare(find(tile, "launcherProgress"), null, "no progress bar made until there's progress")
        tile.launcherBadge = { count: 4, countVisible: true, progress: 0, progressVisible: false, urgent: false }
        verify(find(tile, "liveBadge").visible)
        compare(find(tile, "liveBadgeText").text, "4")
        tile.launcherBadge = { count: 250, countVisible: true, progress: 0.4, progressVisible: true, urgent: false }
        compare(find(tile, "liveBadgeText").text, "99+")
        tryVerify(() => find(tile, "launcherProgress") !== null)
        const bar = find(tile, "launcherProgressFill")
        fuzzyCompare(bar.width / find(tile, "launcherProgress").width, 0.4, 0.02)
        tile.launcherBadge = ({})
        verify(!find(tile, "liveBadge").visible)
        tryVerify(() => find(tile, "launcherProgress") === null)
        verify(count(tile) < 40, "still a lean tile (" + count(tile) + ")")
    }
    function test_badgesSwitchedOff() {
        const m = createTemporaryObject(Qt.createComponent("../../package/contents/ui/Metrics.qml"), test, { showBadges: false })
        const tile = createTemporaryObject(tileComp, test, { metrics: m, tileData: tileData("small") })
        compare(JSON.stringify(tile.launcherBadge), "{}", "nothing read when badges are off")
    }
    function test_rowCount() {
        const row = createTemporaryObject(rowComp, test, { metrics: metrics, storageId: "no.such.app.desktop", name: "Mail" })
        verify(!find(row, "appBadge").visible)
        row.launcherBadge = { count: 12, countVisible: true, progress: 0, progressVisible: false, urgent: false }
        verify(find(row, "appBadge").visible)
        compare(find(row, "appBadge").text, "12")
        verify(row.Accessible.name.indexOf("12") >= 0, "screen readers hear it too")
    }

    // ---- recent files ----
    function menuItems(menu) {
        const out = []
        for (let i = 0; i < menu.count; ++i) if (menu.itemAt(i)) out.push(menu.itemAt(i))
        return out
    }
    function checkRecent(menu, openIt) {
        const files = [{ url: "file:///tmp/a.png", name: "a.png", iconName: "image-png", isDir: false },
                       { url: "file:///tmp/b.png", name: "b.png", iconName: "image-png", isDir: false }]
        menu.recentItems = files
        menu.popup(test, 10, 10)
        tryVerify(() => menu.opened)
        const items = menuItems(menu)
        const header = items.find(i => i.objectName === "recentFilesHeader")
        verify(header && header.visible && !header.enabled, "a heading")
        const rows = items.filter(i => i.recentUrl !== undefined && i.recentUrl !== "")
        compare(rows.map(r => r.text), ["a.png", "b.png"])
        verify(items.indexOf(rows[0]) > items.indexOf(header))
        const forget = items.find(i => i.objectName === "forgetRecentFiles")
        verify(forget && forget.visible)
        const spy = createTemporaryObject(spyComp, test, { target: menu })
        rows[1].triggered()
        compare(spy.count, 1)
        compare(String(spy.signalArguments[0][0]), "file:///tmp/b.png")
        menu.recentItems = []
        verify(!header.visible && !forget.visible, "nothing to show: no heading")
        menu.close()
        tryVerify(() => !menu.visible)
    }
    function test_appMenuRecent() {
        const menu = createTemporaryObject(appMenuComp, test)
        menu.storageId = "no.such.app.desktop"
        checkRecent(menu)
    }
    function test_tileMenuRecent() {
        const menu = createTemporaryObject(tileMenuComp, test, { tileModel: null })
        menu.tileData = tileData("medium")
        checkRecent(menu)
        menu.tileData = tileData("medium", { type: "folder" })
        compare(menu.recentStorageId, "", "folders have no recent files")
    }
    function test_recentCountSetting() {
        const menu = createTemporaryObject(appMenuComp, test, { recentLimit: 0 })
        compare(menu.recentSourceLimit, 0, "0 = off")
    }
}
