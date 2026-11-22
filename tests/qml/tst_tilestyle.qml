import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../../package/contents/ui" as UI

// Tile names that can be hidden, and the solid/glass/matte/satin styles.
TestCase {
    id: test
    name: "TileStyle"
    when: windowShown
    width: 900; height: 600
    visible: true
    function i18nc(context, text) { let s = text; for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i]); return s }
    function i18ncp(context, singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count) }

    UI.Metrics { id: metrics }
    Component {
        id: tileComp
        UI.Tile { metrics: metrics }
    }
    function tileData(size, extra) {
        const w = { small: 1, medium: 2, wide: 4, large: 4 }[size]
        const h = { small: 1, medium: 2, wide: 2, large: 4 }[size]
        const d = { x: 0, y: 0, w: w, h: h, type: "app", size: size, installed: true, name: "Terminal",
                    iconName: "utilities-terminal", color: "", feed: "", liveEnabled: true }
        for (const k in extra) d[k] = extra[k]
        return d
    }
    function make(size, extra) {
        const t = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData(size, extra || {}) })
        waitForRendering(t)
        return t
    }
    function find(item, name) {
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        return null
    }
    function lum(c) {
        const f = (v) => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
    }
    function contrast(a, b) { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }

    QtObject {
        id: mockModel
        property var calls: []
        function setTileNameHidden(id, hidden) { calls.push(["name", id, hidden]); return true }
        function setTileStyle(id, style) { calls.push(["style", id, style]); return true }
        function setTileColor(id, color) { calls.push(["color", id, color]); return true }
    }
    Component {
        id: menuComp
        UI.TileContextMenu { tileModel: mockModel }
    }
    function menuItem(menu, name) {
        for (let i = 0; i < menu.count; ++i) {
            const it = menu.itemAt(i)
            if (it && it.objectName === name) return it
        }
        return null
    }
    function test_menuHideName_data() {
        return [
            { tag: "app", type: "app", size: "medium", hidden: false, text: "Hide name", visible: true },
            { tag: "hidden app", type: "app", size: "wide", hidden: true, text: "Show name", visible: true },
            { tag: "folder", type: "folder", size: "medium", hidden: false, text: "Hide name", visible: true },
            { tag: "live", type: "live", size: "large", hidden: false, text: "Hide name", visible: true },
            { tag: "small", type: "app", size: "small", hidden: false, text: "Hide name", visible: false },
        ]
    }
    function test_menuHideName(d) {
        mockModel.calls = []
        const menu = createTemporaryObject(menuComp, test)
        menu.tileData = { id: "t1", type: d.type, size: d.size, hideName: d.hidden, installed: true }
        const item = menuItem(menu, "nameToggle")
        verify(item)
        compare(item.available, d.visible, "small tiles have no name to hide")
        if (!d.visible) return
        compare(item.text, d.text)
        item.triggered()
        compare(mockModel.calls, [["name", "t1", !d.hidden]])
    }
    function test_menuStyle() {
        mockModel.calls = []
        const menu = createTemporaryObject(menuComp, test)
        menu.tileData = { id: "t1", type: "app", size: "medium", style: "", installed: true }
        const sub = menu.styleMenu
        verify(sub)
        const items = []
        for (let i = 0; i < sub.count; ++i) items.push(sub.itemAt(i))
        compare(items.map(i => i.text), ["Same as the rest of the menu", "Solid", "Glass", "Matte", "Satin"])
        verify(items[0].checked, "follows the menu by default")
        items[2].triggered()
        compare(mockModel.calls, [["style", "t1", "glass"]])
        menu.tileData = { id: "t1", type: "app", size: "medium", style: "satin", installed: true }
        verify(items[4].checked && !items[0].checked)
    }

    // ---- "none": no background at all ----
    function test_noneTile_data() {
        return ["solid", "glass", "matte", "satin"].map(s => ({ tag: s, style: s }))
    }
    function test_noneTile(d) {
        const t = make("medium", { color: "none", style: d.style })
        verify(t.bare)
        compare(find(t, "tileBackground").visible, false, "no background")
        for (const n of ["glassFrost", "glassSheen", "glassEdge", "matteGrain", "satinSheen", "clearGlass"])
            verify(!find(t, n).visible, n + " hidden")
        compare(t.fg, Kirigami.Theme.textColor, "name in the theme's text colour")
        verify(find(t, "tileFocusFrame").border.color.a === 0, "no outline until hovered")
        mouseMove(t, t.width / 2, t.height / 2)
        tryVerify(() => find(t, "tileFocusFrame").border.color.a > 0, 1000, "outline on hover")
        verify(find(t, "bareHover").visible, "soft highlight on hover")
        mouseMove(test, test.width - 1, test.height - 1)
    }
    // ---- "clear": colourless glass, the tile still visible ----
    function test_clearGlassTile_data() {
        return ["solid", "glass", "matte", "satin"].map(s => ({ tag: s, style: s }))
    }
    function test_clearGlassTile(d) {
        const t = make("medium", { color: "clear", style: d.style })
        verify(!t.bare)
        const glass = find(t, "clearGlass")
        verify(glass.visible, "a faint pane shows the tile")
        verify(glass.color.a > 0.03 && glass.color.a < 0.2, "see-through: " + glass.color.a)
        verify(find(t, "clearGlassEdge").visible && find(t, "clearGlassEdge").border.color.a >= 0.15, "edge always visible")
        verify(find(t, "clearGlassSheen").visible, "a light top sheen")
        compare(find(t, "tileBackground").visible, false, "no tile colour")
        for (const n of ["glassFrost", "matteGrain", "satinSheen"]) verify(!find(t, n).visible, n + " hidden")
        compare(t.fg, Kirigami.Theme.textColor)
    }
    function test_clearAndNoneInMenu() {
        mockModel.calls = []
        const menu = createTemporaryObject(menuComp, test)
        menu.tileData = { id: "t1", type: "app", size: "medium", color: "clear", installed: true }
        verify(menu.clearColorItem.checked && !menu.noneColorItem.checked)
        menu.tileData = { id: "t1", type: "app", size: "medium", color: "none", installed: true }
        verify(!menu.clearColorItem.checked && menu.noneColorItem.checked)
        menu.clearColorItem.triggered()
        menu.noneColorItem.triggered()
        compare(mockModel.calls, [["color", "t1", "clear"], ["color", "t1", "none"]])
        compare(menu.clearColorItem.text, "Clear")
        compare(menu.noneColorItem.text, "None (no background)")
    }

    function init() {
        metrics.tileStyle = "solid"
        metrics.glassClarity = 0.3
    }

    // ---- hide name ----
    // ---- the dragged tile's faded copy in its original spot ----
    function test_dragGhostSetting() {
        const t = make("medium", {})
        t.isDragSource = true
        compare(t.opacity, 0.3, "default: a faded copy marks where it came from")
        metrics.dragGhost = false
        compare(t.opacity, 0, "off: the spot is left empty")
        verify(t.visible, "still there (the drag handler lives on it)")
        t.isDragSource = false
        compare(t.opacity, 1)
        metrics.dragGhost = true
    }

    // ---- the default colour (Settings → Tiles), and "clear matte" ----
    function test_defaultColourFollowsTheSetting() {
        metrics.defaultTileColor = "clear"
        const t = make("medium", { color: "" })
        verify(t.clear, "no colour of its own: the default (clear)")
        compare(t.colourValue, "clear")
        metrics.defaultTileColor = "none"
        verify(t.bare)
        metrics.defaultTileColor = "#27ae60"
        compare(t.baseColor, Qt.color("#27ae60"))
        verify(find(t, "tileBackground").visible)
        metrics.defaultTileColor = "accent"
        compare(t.baseColor, metrics.accentColor || Kirigami.Theme.highlightColor)
        metrics.defaultTileColor = "bogus"
        compare(t.baseColor, metrics.accentColor || Kirigami.Theme.highlightColor, "unknown: accent")
        // a tile's own colour wins, and "accent" can be chosen explicitly
        metrics.defaultTileColor = "clear"
        const own = make("medium", { color: "#c0392b" })
        compare(own.baseColor, Qt.color("#c0392b"))
        const acc = make("medium", { color: "accent" })
        verify(!acc.colourless)
        compare(acc.baseColor, metrics.accentColor || Kirigami.Theme.highlightColor)
        metrics.defaultTileColor = ""
    }
    function test_clearMatteTile_data() {
        return ["solid", "glass", "matte", "satin"].map(s => ({ tag: s, style: s }))
    }
    function test_clearMatteTile(d) {
        const t = make("medium", { color: "clearmatte", style: d.style })
        verify(t.clearMatte && t.colourless && !t.bare)
        verify(find(t, "clearGlass").visible, "the clear pane")
        verify(find(t, "clearGlassEdge").visible)
        verify(!find(t, "clearGlassSheen").visible, "matte: no shine")
        verify(find(t, "clearMatteGrain").visible, "fine grain")
        verify(find(t, "clearMatteGrainImage").opacity <= 0.15, "only a faint grain on a see-through pane")
        verify(find(find(t, "clearGlass"), "clearGlass").color.a > find(make("medium", { color: "clear" }), "clearGlass").color.a,
               "a touch more frosted than clear")
        for (const n of ["tileBackground", "glassFrost", "satinSheen", "matteGrain"]) verify(!find(t, n).visible, n + " hidden")
        compare(t.fg, Kirigami.Theme.textColor)
    }
    function test_colourMenuDefaults() {
        mockModel.calls = []
        metrics.defaultTileColor = "clear"
        const menu = createTemporaryObject(menuComp, test, { metrics: metrics })
        menu.tileData = { id: "t1", type: "app", size: "medium", color: "", installed: true }
        verify(menu.defaultColorItem.checked)
        compare(menu.defaultColorItem.text, "Default (Clear)")
        verify(!menu.clearColorItem.checked, "following the default isn't the same as choosing Clear")
        menu.tileData = { id: "t1", type: "app", size: "medium", color: "clearmatte", installed: true }
        verify(menu.clearMatteColorItem.checked)
        menu.accentColorItem.triggered()
        menu.clearMatteColorItem.triggered()
        menu.defaultColorItem.triggered()
        compare(mockModel.calls, [["color", "t1", "accent"], ["color", "t1", "clearmatte"], ["color", "t1", ""]])
        metrics.defaultTileColor = ""
    }

    function test_hiddenNameForEveryKindOfTile_data() {
        return [
            { tag: "app medium", size: "medium", extra: {} },
            { tag: "app wide", size: "wide", extra: {} },
            { tag: "app large", size: "large", extra: {} },
            { tag: "folder", size: "medium", extra: { type: "folder", name: "Tools", count: 2, preview: ["a", "b"] } },
            { tag: "live", size: "wide", extra: { type: "live", feed: "tessera.clock", name: "Clock" } },
        ]
    }
    function test_hiddenNameForEveryKindOfTile(d) {
        const shown = make(d.size, d.extra)
        verify(find(shown, "tileLabel").visible, "name shown by default")
        const extra = Object.assign({ hideName: true }, d.extra)
        const hidden = make(d.size, extra)
        verify(!find(hidden, "tileLabel").visible, "name hidden")
        compare(hidden.Accessible.name, shown.Accessible.name, "screen readers still get the name")
    }
    function test_hiddenNameCentresTheIcon() {
        const t = make("medium", { hideName: true })
        const icon = find(t, "tileIcon")
        const mid = icon.mapToItem(t, 0, icon.height / 2).y
        fuzzyCompare(mid, t.height / 2, 1, "icon centred when there's no name")
        const shown = make("medium")
        verify(find(t, "tileIcon").width >= find(shown, "tileIcon").width, "icon not smaller")
    }
    function test_liveTileUsesTheFreedSpace() {
        const shown = make("wide", { type: "live", feed: "tessera.clock", name: "Clock" })
        const hidden = make("wide", { type: "live", feed: "tessera.clock", name: "Clock", hideName: true })
        verify(find(shown, "liveFace").bottomReserve > 0)
        compare(find(hidden, "liveFace").bottomReserve, 0)
    }
    function test_labelBandHiddenToo() {
        metrics.labelOverlay = true
        const t = make("medium", { hideName: true })
        verify(!find(t, "tileLabelBacking").visible)
        metrics.labelOverlay = false
    }

    // ---- styles ----
    function test_styleFollowsTheMenuUnlessOverridden() {
        metrics.tileStyle = "glass"
        compare(make("medium").effectiveStyle, "glass")
        compare(make("medium", { style: "satin" }).effectiveStyle, "satin")
        metrics.tileStyle = "bogus"
        compare(make("medium").effectiveStyle, "solid", "unknown → solid")
        compare(make("medium", { style: "bogus" }).effectiveStyle, "solid")
    }
    function test_layersPerStyle_data() {
        return [
            { tag: "solid", style: "solid", glass: false, grain: false, sheen: false },
            { tag: "glass", style: "glass", glass: true, grain: false, sheen: false },
            { tag: "matte", style: "matte", glass: false, grain: true, sheen: false },
            { tag: "satin", style: "satin", glass: false, grain: false, sheen: true },
        ]
    }
    function test_layersPerStyle(d) {
        const t = make("medium", { style: d.style })
        compare(find(t, "glassEdge").visible, d.glass, "glass edge")
        compare(find(t, "glassSheen").visible, d.glass, "glass top sheen")
        compare(find(t, "matteGrain").visible, d.grain, "matte grain")
        compare(find(t, "satinSheen").visible, d.sheen, "satin sheen")
    }
    function test_glassClarity() {
        // clear: mostly see-through; frosted: milky and more opaque
        const t = make("medium", { style: "glass" })
        const bg = find(t, "tileBackground")
        metrics.glassClarity = 0
        const clear = bg.color.a * bg.opacity
        const milkClear = find(t, "glassFrost").opacity
        metrics.glassClarity = 1
        const frosted = bg.color.a * bg.opacity
        verify(clear < 0.4, "clear glass is see-through: " + clear)
        verify(frosted > clear, "frosted is more opaque")
        verify(find(t, "glassFrost").opacity > milkClear, "frosted is milkier")
        const solid = make("medium", { style: "solid" })
        compare(find(solid, "tileBackground").color.a, 1, "solid tiles unaffected")
    }
    function test_glassIgnoresTileTransparencySlider() {
        // the transparency slider is for solid colours; glass has its own clarity
        metrics.tileOpacity = 0.5
        const t = make("medium", { style: "glass" })
        metrics.glassClarity = 1
        verify(find(t, "tileBackground").opacity > 0.9)
        metrics.tileOpacity = 1
    }
    function test_satinHoverHighlight() {
        const t = make("medium", { style: "satin" })
        const sheen = find(t, "satinSheen")
        const before = sheen.opacity
        mouseMove(t, t.width / 2, t.height / 2)
        tryVerify(() => sheen.opacity > before, 1000, "a gentle highlight on hover")
        mouseMove(test, test.width - 1, test.height - 1)
    }
    function test_matteHasNoShine() {
        const t = make("medium", { style: "matte" })
        mouseMove(t, t.width / 2, t.height / 2)
        wait(50)
        verify(!find(t, "hoverSheen").visible, "matte: no shiny gradient on hover")
        verify(find(t, "tileFocusFrame").border.color.a > 0, "but still a hover outline")
        mouseMove(test, test.width - 1, test.height - 1)
    }
    function test_glassNameReadable_data() {
        const rows = []
        for (const color of ["", "#2c3e50", "#b7950b", "#ffffff"])
            for (const clarity of [0, 0.5, 1])
                rows.push({ tag: (color || "accent") + " " + clarity, color: color, clarity: clarity })
        return rows
    }
    function test_glassNameReadable(d) {
        metrics.glassClarity = d.clarity
        const t = make("medium", { style: "glass", color: d.color })
        const c = contrast(t.fg, t.surfaceColor)
        verify(c >= 3, "name contrast " + c.toFixed(2) + " on " + t.surfaceColor + " with " + t.fg)
    }
    function test_monochromeIconsFollowTheTile() {
        // a light launcher background makes the launcher's text dark; a dark tile keeps white icons
        const t = make("medium", { color: "#2c3e50" })
        compare(find(t, "tileIcon").Kirigami.Theme.textColor, t.fg)
        for (const c of ["clear", "none"]) {
            const ct = make("medium", { color: c })
            compare(find(ct, "tileIcon").Kirigami.Theme.textColor, ct.fg)
        }
    }
    function test_otherStylesKeepTheTextColour() {
        for (const color of ["", "#2c3e50", "#b7950b"]) {
            const solid = make("medium", { style: "solid", color: color }).fg
            for (const style of ["matte", "satin"])
                compare(make("medium", { style: style, color: color }).fg, solid, style + " " + color)
        }
    }
}
