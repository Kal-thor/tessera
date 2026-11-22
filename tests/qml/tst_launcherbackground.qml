import QtQuick
import QtTest
import "../../package/contents/ui" as UI

TestCase {
    id: test
    name: "LauncherBackground"
    when: windowShown
    width: 500; height: 400
    visible: true
    Component {
        id: bgComp
        UI.LauncherBackground { width: 400; height: 300; color: "#2c3e50" }
    }
    function find(item, name) {
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        return null
    }
    function test_layers_data() {
        return [
            { tag: "solid", style: "solid", fill: true, glass: false, grain: false, satin: false },
            { tag: "glass", style: "glass", fill: true, glass: true, grain: false, satin: false },
            { tag: "matte", style: "matte", fill: true, glass: false, grain: true, satin: false },
            { tag: "satin", style: "satin", fill: true, glass: false, grain: false, satin: true },
            { tag: "clear", style: "clear", fill: false, glass: false, grain: false, satin: false },
        ]
    }
    function test_layers(d) {
        const bg = createTemporaryObject(bgComp, test, { style: d.style })
        compare(find(bg, "launcherFill").visible, d.fill)
        compare(find(bg, "launcherGlass").visible, d.glass)
        compare(find(bg, "launcherGrain").visible, d.grain)
        compare(find(bg, "launcherSatin").visible, d.satin)
        compare(find(bg, "launcherShadow").visible, d.style !== "clear", "clear: nothing but blur")
    }
    function test_shadowMargin() {
        const bg = createTemporaryObject(bgComp, test, { shadow: true, shadowSize: 16 })
        compare(bg.shape.x, 16)
        compare(bg.shape.width, 400 - 32)
        bg.shadow = false
        compare(bg.shape.x, 0)
        compare(bg.shape.width, 400)
    }
    function test_opacityAndRadius() {
        const bg = createTemporaryObject(bgComp, test, { style: "solid", opacityLevel: 0.5, radius: 20 })
        const fill = find(bg, "launcherFill")
        fuzzyCompare(fill.color.a, 0.5, 0.01)
        compare(fill.radius, 20)
    }
    function test_surfaceColourFollowsTheChoice() {
        const dark = createTemporaryObject(bgComp, test, { style: "solid", color: "#101010", opacityLevel: 1 })
        const light = createTemporaryObject(bgComp, test, { style: "solid", color: "#f0f0f0", opacityLevel: 1 })
        verify(dark.surfaceColor.r < 0.1)
        verify(light.surfaceColor.r > 0.9)
    }
}
