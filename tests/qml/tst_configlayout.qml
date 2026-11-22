import QtQuick
import QtTest
TestCase {
    name: "LayoutSettingsPage"
    when: windowShown
    visible: true; width: 1000; height: 1400
    function i18nc(c,t) { return t.replace("%1", arguments[2]) }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const child of item.children || []) { const result = find(child, name); if (result) return result }
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name)
        return null
    }
    function page() {
        const c = Qt.createComponent("../../package/contents/ui/ConfigLayout.qml")
        verify(c.status === Component.Ready, c.errorString())
        return createTemporaryObject(c, this, {width: 900, height: 1400})
    }
    function test_typesAndSliders() {
        const p = page()
        const modes = find(p,"barModeBox")
        compare(modes.count, 5)
        modes.activated(4); compare(p.cfg_barMode, "compact")
        const placements = find(p,"barPlacementBox")
        placements.activated(2); compare(p.cfg_barPlacement, "split")
        for (const key of ["railIconSize","appIconSize","searchIconSize","railWidth","railGap","launcherFontSize"]) {
            const s = find(p,key + "Slider")
            verify(s, key)
            const value = key === "railWidth" ? 48 : 24
            s.value = value; s.moved()
            compare(p["cfg_"+key], value)
        }
        // a picker of installed families (generic aliases like "Serif" don't resolve in Plasma)
        const family = find(p,"launcherFontFamilyBox")
        verify(family, "font picker")
        compare(family.currentIndex, 0, "theme font by default")
        verify(family.count > 1, "installed families listed")
        const real = Qt.fontFamilies()[0]
        family.activated(family.find(real))
        compare(p.cfg_launcherFontFamily, real)
        family.activated(0)
        compare(p.cfg_launcherFontFamily, "")
        p.cfg_launcherFontFamily = real
        compare(family.currentIndex, family.find(real), "shows the saved family")
    }
    function test_listEditsAndRestoration() {
        const p = page()
        find(p,"power-up").clicked()
        tryVerify(() => p.cfg_barLayout.length > 0)
        compare(JSON.parse(p.cfg_barLayout)[5].id, "power")
        const visible = find(p,"user-visible")
        visible.checked = false; visible.toggled()
        verify(!JSON.parse(p.cfg_barLayout).find(r => r.id === "user").visible)
        find(p,"documents-placement").activated(1)
        compare(JSON.parse(p.cfg_barLayout).find(r => r.id === "documents").placement, "bottom")
        const saved = p.cfg_barLayout
        const other = page(); other.cfg_barLayout = saved
        compare(find(other,"user-visible").checked, false)
        compare(find(other,"documents-placement").currentIndex, 1)
        // the corner square: one item; choosing it for another moves the first to the bottom
        find(p, "power-placement").activated(2)
        compare(JSON.parse(p.cfg_barLayout).find(r => r.id === "power").placement, "corner")
        find(p, "user-placement").activated(2)
        compare(JSON.parse(p.cfg_barLayout).find(r => r.id === "user").placement, "corner")
        compare(JSON.parse(p.cfg_barLayout).find(r => r.id === "power").placement, "bottom")
        compare(find(p, "user-placement").currentIndex, 2)
    }
    function test_spacersInTheList() {
        const p = page()
        find(p, "addGapButton").clicked()
        tryVerify(() => p.cfg_barLayout.indexOf("gap-1") >= 0)
        find(p, "addStretchButton").clicked()
        tryVerify(() => p.cfg_barLayout.indexOf("stretch-1") >= 0)
        tryVerify(() => find(p, "gap-1-label") !== null)
        compare(find(p, "gap-1-label").text, "Gap")
        compare(find(p, "stretch-1-label").text, "Stretchy spacer")
        verify(find(p, "gap-1-up").enabled, "spacers move like actions")
        find(p, "gap-1-remove").clicked()
        tryVerify(() => p.cfg_barLayout.indexOf("gap-1") < 0)
        verify(!find(p, "places-remove"), "actions are hidden, not removed")
        compare(find(p, "places-visible").text, "Places")
    }
    function test_placesShare() {
        const p = page()
        const box = find(p, "placesShareBox")
        verify(box && !box.checked, "Places covers the tiles by default")
        box.toggle(); box.toggled()
        verify(p.cfg_placesShare)
    }
    function test_placesSections() {
        const p = page()
        compare(p.cfg_placesSections, "favorites,places,network,devices,recent,frequent")
        const recent = find(p, "placesSection-recent")
        verify(recent.checked)
        recent.checked = false; recent.toggled()
        compare(p.cfg_placesSections, "favorites,places,network,devices,frequent")
        recent.checked = true; recent.toggled()
        compare(p.cfg_placesSections, "favorites,places,network,devices,frequent,recent".split(",").sort((a, b) =>
            ["favorites","places","network","devices","recent","frequent"].indexOf(a) - ["favorites","places","network","devices","recent","frequent"].indexOf(b)).join(","))
    }
    function test_menuRowCantBeHidden() {
        const p = page()
        const menu = find(p, "menu-visible")
        verify(menu, "listed like the others")
        compare(menu.text, "All apps / menu")
        verify(menu.checked && !menu.enabled, "always shown")
        verify(find(p, "menu-down").enabled, "but movable")
    }
    function test_moreShortcutsAndFoldersInTheList() {
        const p = page()
        p.cfg_barLayout = ""
        const dl = find(p, "downloads-visible")
        verify(dl, "Downloads is offered")
        verify(!dl.checked, "off by default")
        dl.checked = true; dl.toggled()
        verify(p.cfg_barLayout.indexOf('"downloads"') >= 0)
        p.addFolder("file:///home/user/Projects")
        const folder = JSON.parse(p.cfg_barLayout).find(r => /^folder-/.test(r.id))
        verify(folder, "folder added")
        compare(folder.label, "Projects")
        tryVerify(() => find(p, folder.id + "-remove") !== null, 1000, "your folders can be removed")
        find(p, folder.id + "-remove").clicked()
        tryVerify(() => p.cfg_barLayout.indexOf(folder.id) < 0)
        verify(find(p, "addFolderButton"))
    }
}
