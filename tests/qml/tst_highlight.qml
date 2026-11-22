import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import "../../package/contents/ui" as UI

// Settings → Appearance → Highlight colour: rows, rail buttons, search results and tile
// outlines draw it themselves (Plasma's own controls can't be recoloured).
TestCase {
    id: test
    name: "Highlight"
    when: windowShown
    width: 400; height: 300
    visible: true
    function i18nc(context, text) { return text.replace("%1", arguments[2]) }
    Component {
        id: rowComp
        UI.AppRow { width: 300; storageId: "org.kde.kate.desktop"; name: "Kate"; iconName: "kate" }
    }
    function find(item, name) {
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        return null
    }
    function test_themeByDefault() {
        const row = createTemporaryObject(rowComp, test)
        const hl = find(row, "rowHighlight")
        verify(hl)
        row.highlighted = true
        verify(!hl.visible, "no override: the theme draws it")
        compare(row.background.opacity, 1)
    }
    // Settings → Appearance → Buttons and rows: "Tessera" draws hover and selection itself, and
    // the theme's frames are never made (they slow down every opening of the menu)
    function count(item) { let n = 1; for (const c of item.children) n += count(c); return n }
    function test_tesseraStyleMakesNoThemeFrame() {
        const themed = createTemporaryObject(rowComp, test)
        const flat = createTemporaryObject(rowComp, test, { flatControls: true })
        verify(themed.background !== null, "theme style: Plasma's frame")
        compare(flat.background, null, "Tessera style: none made")
        verify(count(flat) < count(themed), "fewer items")
        const hl = find(flat, "rowHighlight")
        verify(!hl.visible, "nothing when idle")
        flat.highlighted = true
        verify(hl.visible, "the selection is drawn")
        compare(Qt.rgba(hl.color.r, hl.color.g, hl.color.b, 1), Qt.color(flat.Kirigami.Theme.highlightColor), "in the theme's highlight colour")
        const custom = createTemporaryObject(rowComp, test, { flatControls: true, highlightOverride: "#e67e22" })
        custom.highlighted = true
        compare(Qt.rgba(find(custom, "rowHighlight").color.r, find(custom, "rowHighlight").color.g, find(custom, "rowHighlight").color.b, 1), Qt.color("#e67e22"), "or the chosen one")
    }
    function test_overrideDrawsTheColour() {
        const row = createTemporaryObject(rowComp, test, { highlightOverride: "#e67e22" })
        const hl = find(row, "rowHighlight")
        compare(row.background.opacity, 0, "the theme's blue is hidden")
        verify(!hl.visible, "nothing when idle")
        row.highlighted = true
        verify(hl.visible)
        compare(Qt.rgba(hl.color.r, hl.color.g, hl.color.b, 1), Qt.color("#e67e22"))
        verify(hl.color.a > 0.3, "selected is stronger")
        row.highlighted = false
        mouseMove(row, 50, row.height / 2)
        tryVerify(() => hl.visible, 1000, "hover")
        verify(hl.color.a < 0.3, "hover is softer")
        mouseMove(test, test.width - 1, test.height - 1)
    }

    // "Theme highlight": no frame per control (opens fast), but hover and selection use the
    // Plasma theme's artwork through a few shared frames that move to the control
    Item {
        id: sharedHost
        width: 400; height: 300
        property var sharedHighlights: UI.SharedHighlights { }
    }
    Component { id: btnComp; PC3.ToolButton { text: "B"; width: 80; height: 30; flat: true
        UI.HighlightOverlay { objectName: "btnHighlight"; control: parent; flat: true; parent: parent } } }
    function test_sharedStyleUsesThemeArtwork() {
        const sh = sharedHost.sharedHighlights
        const row = createTemporaryObject(rowComp, sharedHost, { flatControls: true })
        const row2 = createTemporaryObject(rowComp, sharedHost, { flatControls: true, y: 60 })
        compare(row.background, null, "no frame per control")
        const hl = find(row, "rowHighlight")
        const before = sh.frameCount()
        wait(20)
        compare(sh.frameCount(), before, "nothing made while idle")
        mouseMove(row, 50, row.height / 2)
        tryVerify(() => sh.hoverFrame && sh.hoverFrame.visible && sh.hoverFrame.parent === row, 1000, "the shared hover frame moves to the row")
        verify(!hl.visible, "Tessera's own rectangle isn't drawn")
        compare(sh.hoverFrame.imagePath, "widgets/viewitem")
        compare(String(sh.hoverFrame.prefix), "hover")
        mouseMove(row2, 50, row2.height / 2)
        tryVerify(() => sh.hoverFrame.parent === row2, 1000, "one frame, moved")
        row.highlighted = true
        const sel = sh.strongFrameFor(row)
        verify(sel && sel.visible && sel.parent === row, "selection frame on the selected row")
        compare(String(sel.prefix), "selected")
        mouseMove(row, 50, row.height / 2)
        tryVerify(() => String(sel.prefix) === "selected+hover", 1000, "selected and hovered")
        verify(!sh.hoverFrame.visible, "no second frame on top")
        row.highlighted = false
        verify(!sh.strongFrameFor(row), "released")
        mouseMove(test, test.width - 1, test.height - 1)
        tryVerify(() => !sh.hoverFrame.visible, 1000)
        verify(sh.frameCount() <= Math.max(before, 2), "a few frames at most, not one per control")
    }
    function test_sharedStyleButtons() {
        const sh = sharedHost.sharedHighlights
        const b = createTemporaryObject(btnComp, sharedHost, { y: 120 })
        mouseMove(b, 20, 15)
        tryVerify(() => sh.hoverFrame && sh.hoverFrame.parent === b && sh.hoverFrame.visible, 1000)
        compare(sh.hoverFrame.imagePath, "widgets/button")
        compare(sh.hoverFrame.prefix[0], "toolbutton-hover")
        b.checkable = true; b.checked = true
        compare(sh.strongFrameFor(b).prefix[0], "toolbutton-pressed")
        mouseMove(test, test.width - 1, test.height - 1)
    }
    function test_sharedStyleKeepsAChosenColour() {
        const sh = sharedHost.sharedHighlights
        const row = createTemporaryObject(rowComp, sharedHost, { flatControls: true, highlightOverride: "#e67e22" })
        row.highlighted = true
        verify(find(row, "rowHighlight").visible, "a chosen highlight colour is drawn by Tessera")
        verify(!sh.strongFrameFor(row), "not the theme's")
    }
    function test_destroyedControlReleasesFrames() {
        const sh = sharedHost.sharedHighlights
        const row = rowComp.createObject(sharedHost, { flatControls: true })
        row.highlighted = true
        verify(sh.strongFrameFor(row))
        row.destroy()
        wait(20)
        compare(sh.strongCount(), 0)
    }

    UI.Metrics { id: metrics }
    Component { id: tileComp; UI.Tile { metrics: metrics } }
    // Settings → Appearance → Tile keyboard focus: Theme draws the theme's focus frame, made
    // only for the focused tile
    function test_themeTileFocus() {
        metrics.themeFocus = true
        const data = { x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium", installed: true, name: "T", iconName: "kate", color: "" }
        const t = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: data })
        const t2 = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: data, x: 200 })
        verify(!find(t, "tileThemeFocus"), "not made while unfocused")
        t.forceActiveFocus()
        const f = find(t, "tileThemeFocus")
        verify(f && f.visible, "the theme's focus frame")
        compare(f.imagePath, "widgets/button")
        compare(find(t, "tileFocusFrame").border.color.a, 0, "no Tessera outline on top")
        t2.forceActiveFocus()
        tryVerify(() => !find(t, "tileThemeFocus"), 1000, "gone when focus leaves")
        metrics.themeFocus = false
        t.forceActiveFocus()
        verify(!find(t, "tileThemeFocus"))
        verify(find(t, "tileFocusFrame").border.color.a > 0.5, "Tessera outline by default")
    }
    function test_tileOutlineUsesTheOverride() {
        metrics.highlightOverride = "#e67e22"
        const t = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: { x: 0, y: 0, w: 2, h: 2, type: "app", size: "medium",
                                                         installed: true, name: "T", iconName: "kate", color: "" } })
        t.forceActiveFocus()
        const frame = find(t, "tileFocusFrame")
        compare(Qt.rgba(frame.border.color.r, frame.border.color.g, frame.border.color.b, 1), Qt.color("#e67e22"))
        metrics.highlightOverride = null
    }
}
