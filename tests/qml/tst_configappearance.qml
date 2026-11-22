import QtQuick
import QtTest

// Settings → Appearance (the launcher's own look)
TestCase {
    id: test
    name: "ConfigAppearancePage"
    when: windowShown
    width: 800; height: 1000
    visible: true
    function i18nc(context, text) {
        let s = text
        for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i])
        return s
    }
    Loader {
        id: page
        anchors.fill: parent
        source: "../../package/contents/ui/ConfigAppearance.qml"
    }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name)
        return null
    }
    function init() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        p.cfg_launcherBackground = "theme"
        p.cfg_launcherStyle = "solid"
        p.cfg_launcherColor = ""
        p.cfg_launcherRadius = 12
        p.cfg_searchRadius = -1
        p.cfg_highlightColor = ""
        p.cfg_controlStyle = "theme"
    }
    function test_controlStyle() {
        const p = page.item
        const box = find(p, "controlStyleBox")
        verify(box)
        compare(box.currentValue, "theme", "the theme's buttons by default")
        box.currentIndex = 1
        box.activated(1)
        compare(p.cfg_controlStyle, "tessera")
        compare(box.count, 3)
        box.currentIndex = 2
        box.activated(2)
        compare(p.cfg_controlStyle, "shared", "theme highlight")
        box.currentIndex = 0
        box.activated(0)
        compare(p.cfg_controlStyle, "theme")
    }

    function test_tileFocusStyle() {
        const p = page.item
        const box = find(p, "tileFocusBox")
        verify(box)
        compare(box.currentValue, "tessera", "Tessera's outline by default")
        box.currentIndex = 1
        box.activated(1)
        compare(p.cfg_tileFocusStyle, "theme")
        box.currentIndex = 0
        box.activated(0)
    }

    function test_customIsOptIn() {
        const p = page.item
        const custom = find(p, "launcherCustom")
        verify(custom)
        verify(!custom.checked, "Plasma's frame by default")
        verify(!find(p, "launcherStyleBox").enabled, "the custom options wait until Custom is chosen")
        custom.toggled()
        custom.checked = true
        custom.toggled()
        compare(p.cfg_launcherBackground, "custom")
        verify(find(p, "launcherStyleBox").enabled)
    }
    function test_styleChoices() {
        const p = page.item
        p.cfg_launcherBackground = "custom"
        const box = find(p, "launcherStyleBox")
        compare(box.count, 5)
        box.activated(4)
        compare(p.cfg_launcherStyle, "clear")
        box.activated(1)
        compare(p.cfg_launcherStyle, "glass")
    }
    function test_colourRows() {
        const p = page.item
        for (const key of ["launcherColor", "railColor", "listColor", "searchColor", "highlightColor"]) {
            const row = find(p, key + "Row")
            verify(row, key)
            row.picked("#336699")
            compare(p["cfg_" + key], "#336699", key + " set")
            row.reset()
            compare(p["cfg_" + key], "", key + " back to the theme")
        }
    }
    function test_searchRadiusThemeOrCustom() {
        const p = page.item
        const own = find(p, "searchRadiusOwn")
        const spin = find(p, "searchRadiusSpin")
        verify(own && spin)
        verify(!own.checked)
        verify(!spin.enabled)
        own.checked = true
        own.toggled()
        verify(p.cfg_searchRadius >= 0)
        spin.value = 20
        spin.valueModified()
        compare(p.cfg_searchRadius, 20)
        own.checked = false
        own.toggled()
        compare(p.cfg_searchRadius, -1)
    }
    function test_blurAndShadowSwitches() {
        const p = page.item
        verify(find(p, "launcherBlurBox"))
        verify(find(p, "launcherShadowBox"))
        verify(find(p, "launcherRadiusSpin"))
        verify(find(p, "launcherOpacitySlider"))
        verify(find(p, "launcherImageField"))
    }
    function test_floatAbovePanel() {
        // works with either background: it's about where the popup sits
        const p = page.item
        p.cfg_launcherFloat = false
        p.cfg_launcherFloatGap = 8
        const box = find(p, "launcherFloatBox")
        verify(box && !box.checked, "off by default: attached to the panel")
        const gap = find(p, "launcherFloatGapSpin")
        verify(!gap.enabled, "the gap only matters when floating")
        box.checked = true; box.toggled()
        verify(p.cfg_launcherFloat)
        verify(gap.enabled)
        compare(gap.from, 0); compare(gap.to, 48)
        gap.value = 16; gap.valueModified()
        compare(p.cfg_launcherFloatGap, 16)
        verify(box.enabled, "also with the Plasma theme background")
    }
}
