import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// The panel button's icon: built-in Tessera icons (a list we can add to), or the user's own
// (a theme icon or a picture file), each built-in also as a one-colour version.
TestCase {
    id: test
    name: "Icons"
    when: windowShown
    width: 600; height: 900
    visible: true
    function i18nc(c, t) { return t }
    UI.IconChoices { id: icons }
    function test_builtins() {
        const ids = icons.builtins.map(b => b.id)
        compare(ids[0], "flip", "the flipping tile comes first (the default)")
        verify(ids.indexOf("stone") >= 0)
        for (const b of icons.builtins) {
            verify(b.name.length > 0)
            for (const f of [b.colour, b.symbolic]) {
                const img = createTemporaryQmlObject("import QtQuick; Image {}", test)
                img.source = f
                tryCompare(img, "status", Image.Ready, 2000, f)
                verify(img.implicitWidth > 0)
            }
        }
    }
    function test_sources() {
        const flip = icons.builtins[0]
        compare(icons.source("stone", "", false), String(icons.builtins.find(b => b.id === "stone").colour))
        compare(icons.source("flip", "", true), String(flip.symbolic), "one-colour: the plain file")
        compare(icons.source("nonsense", "", false), icons.source("flip", "", false), "unknown: the default")
        compare(icons.source("", "", false), icons.source("flip", "", false))
        // custom: a theme icon or a picture file
        compare(icons.source("custom", "start-here-kde", false), "start-here-kde")
        compare(icons.source("custom", "/home/user/Pictures/me.png", false), "file:///home/user/Pictures/me.png")
        compare(icons.source("custom", "file:///home/user/a b.svg", false), "file:///home/user/a b.svg")
        compare(icons.source("custom", "start-here-kde", true), "start-here-kde", "custom icons are shown as they are")
        // nothing usable: the default
        for (const bad of ["", "   ", "javascript:alert(1)", "http://example.com/x.png", "../../etc/passwd", "a".repeat(300)])
            compare(icons.source("custom", bad, false), icons.source("flip", "", false), JSON.stringify(bad))
        verify(icons.isMask("flip", true) && !icons.isMask("flip", false) && !icons.isMask("custom", true))
    }

    // ---- the flipping tile's colours: presets, or your own two ----
    Image { id: probe; width: 48; height: 48; z: 100 }   // above the settings page
    function centreOf(src, x, y) {
        probe.source = src
        tryCompare(probe, "status", Image.Ready, 2000)
        let px
        tryVerify(() => { px = grabImage(probe).pixel(x, y); return px.a > 0 && String(px) !== "#efefef" && String(px) !== "#ffffff" }, 2000, "painted")
        return px
    }
    function close(a, b) { return Math.abs(a.r - b.r) < 0.06 && Math.abs(a.g - b.g) < 0.06 && Math.abs(a.b - b.b) < 0.06 }
    function test_palettes() {
        const ids = icons.palettes.map(p => p.id)
        compare(ids[0], "graphite", "Graphite & blue is the default")
        for (const want of ["breeze", "violet", "sunset"]) verify(ids.indexOf(want) >= 0, want)
        compare(icons.source("flip", "", false), icons.flipSource("graphite", ""))
        // the front tile (right half) shows the palette's front colour, the back (left) its back colour
        for (const p of icons.palettes) {
            const src = icons.flipSource(p.id, "")
            verify(src.indexOf("data:image/svg+xml") === 0)
            verify(close(centreOf(src, 27, 28), Qt.color(p.front)), p.id + " front")
            verify(close(centreOf(src, 8, 13), Qt.color(p.back)), p.id + " back")
        }
        compare(icons.flipSource("nonsense", ""), icons.flipSource("graphite", ""), "unknown preset: the default")
    }
    // "Theme colours": the front tile is the accent, the back a muted text colour; they follow
    // the global theme (colour scheme / accent) as it changes
    function test_themeColours() {
        const t = icons.palettes.find(p => p.id === "theme")
        verify(t, "a theme preset")
        icons.accent = "#e93d58"; icons.text = "#fcfcfc"; icons.base = "#202326"
        let src = icons.flipSource("theme", "")
        verify(close(centreOf(src, 27, 28), Qt.color("#e93d58")), "front: the accent")
        const back = centreOf(src, 8, 13)
        verify(back.r > 0.35 && back.r < 0.85 && Math.abs(back.r - back.g) < 0.05, "back: muted text colour " + back)
        icons.accent = "#27ae60"
        src = icons.flipSource("theme", "")
        verify(close(centreOf(src, 27, 28), Qt.color("#27ae60")), "follows an accent change")
        icons.text = "#232629"; icons.base = "#eff0f1"        // a light scheme
        verify(centreOf(icons.flipSource("theme", ""), 8, 13).r < 0.6, "darker back on a light theme")
    }
    // the flipping tile without the two white lines on the back tile
    function test_plainFlip() {
        const plain = icons.builtins.find(b => b.id === "flip-plain")
        verify(plain, "a plain variant")
        verify(icons.builtins.findIndex(b => b.id === "flip-plain") === 1, "next to the flipping tile")
        const withLines = icons.source("flip", "", false, "sunset", "")
        const noLines = icons.source("flip-plain", "", false, "sunset", "")
        verify(noLines.indexOf("data:image/svg+xml") === 0, "drawn with the chosen colours")
        // where the first line is on the normal icon (x 9–19, y 27–29.4), the plain one shows the tile
        const at = (src) => centreOf(src, 13, 28)
        verify(at(withLines).r > 0.9 && at(withLines).g > 0.85, "the normal icon has a white line there")
        verify(!(at(noLines).g > 0.85), "the plain one doesn't " + at(noLines))
        verify(close(centreOf(noLines, 27, 28), Qt.color("#da4453")), "same front colour")
        compare(icons.source("flip-plain", "", true), String(plain.symbolic), "one-colour: the same plain file")
        tryCompare(page, "status", Loader.Ready)
        page.item.cfg_buttonIconSymbolic = false
        page.item.cfg_buttonIcon = "flip-plain"
        verify(page.item.coloursApply, "its colours can be chosen too")
        page.item.cfg_buttonIcon = "flip"
    }
    function test_customColours() {
        const src = icons.flipSource("custom", "#20a040,#c03080")
        verify(close(centreOf(src, 8, 13), Qt.color("#20a040")), "back")
        verify(close(centreOf(src, 27, 28), Qt.color("#c03080")), "front")
        for (const bad of ["", "red,blue", "#20a040", "#20a040,#c03080,#000000", "#zzzzzz,#000000", "#20a040,#c03080\"/><script>"])
            compare(icons.flipSource("custom", bad), icons.flipSource("graphite", ""), JSON.stringify(bad))
        compare(icons.source("flip", "", false, "custom", "#20a040,#c03080"), src)
        compare(icons.source("stone", "", false, "violet", ""), String(icons.builtins.find(b => b.id === "stone").colour), "colours are for the flipping tile")
    }

    Loader { id: page; source: "../../package/contents/ui/ConfigGeneral.qml"; width: 600; height: 900 }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name)
        return null
    }
    function test_settings() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        p.cfg_buttonIcon = "flip"
        p.cfg_icon = ""
        p.cfg_buttonIconSymbolic = false
        const box = find(p, "buttonIconBox")
        compare(box.currentIndex, 0)
        compare(box.count, icons.builtins.length + 1, "the built-ins, then Custom")
        box.activated(1)
        compare(p.cfg_buttonIcon, icons.builtins[1].id)
        const choose = find(p, "buttonIconChoose")
        verify(!choose.visible, "Choose… only for a custom icon")
        box.activated(box.count - 1)
        compare(p.cfg_buttonIcon, "custom")
        verify(choose.visible)
        p.cfg_icon = "start-here-kde"
        compare(find(p, "buttonIconPreview").source, "start-here-kde")
        const mono = find(p, "buttonIconSymbolicBox")
        verify(!mono.enabled, "one-colour version: built-ins only")
        box.activated(0)
        verify(mono.enabled)
        mono.checked = true; mono.toggled()
        verify(p.cfg_buttonIconSymbolic)
        const colours = find(p, "buttonIconPaletteBox")
        verify(!colours.enabled, "colours don't apply to the one-colour version")
        mono.checked = false; mono.toggled()
        verify(colours.enabled)
        p.cfg_buttonIconPalette = "graphite"
        compare(colours.currentIndex, 0)
        compare(colours.count, icons.palettes.length + 1, "presets, then Custom")
        colours.activated(2)
        compare(p.cfg_buttonIconPalette, icons.palettes[2].id)
        verify(!find(p, "buttonIconBackColour").visible, "pickers only for Custom")
        colours.activated(colours.count - 1)
        compare(p.cfg_buttonIconPalette, "custom")
        verify(find(p, "buttonIconBackColour").visible && find(p, "buttonIconFrontColour").visible)
        compare(p.cfg_buttonIconColors, icons.palettes[2].back + "," + icons.palettes[2].front, "starts from the last preset's colours")
        p.setColour(1, Qt.color("#123456"))                     // what the colour dialog does
        compare(p.cfg_buttonIconColors, icons.palettes[2].back + ",#123456")
        box.activated(icons.builtins.findIndex(b => b.id === "stone"))
        verify(!colours.enabled, "the stone has its own colours")
    }
    Component { id: iconComp; UI.TesseraIcon { width: 48; height: 48 } }
    function test_generatedIconsAvoidTheIconTheme() {
        // inside plasmashell Kirigami.Icon can't load data: URLs (it showed a blank page)
        const i = createTemporaryObject(iconComp, test, { source: icons.flipSource("graphite", "") })
        verify(findChild(i, "generatedIcon").visible)
        verify(!findChild(i, "themeIcon").visible)
        tryCompare(findChild(i, "generatedIcon"), "status", Image.Ready)
        i.source = "start-here-kde"
        verify(findChild(i, "themeIcon").visible && !findChild(i, "generatedIcon").visible)
    }
}
