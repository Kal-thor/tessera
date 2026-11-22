import QtQuick
import QtTest
import Tessera.Native

// Changing the tile size keeps the number of tile columns: the menu resizes with the tiles.
TestCase {
    id: test
    name: "PopupSizerScale"
    when: windowShown
    width: 600; height: 300
    visible: true

    Item { id: content; width: Window.width; height: 100 }   // like the popup content: follows the window
    PopupSizer {
        id: sizer
        item: content
        chrome: 100
        unit: 50
        gap: 10
        minUnits: 2
        maxUnits: 12
        settleMs: 10
    }

    Item { id: unmeasured; width: 0 }
    PopupSizer { id: fresh; item: unmeasured; unit: 50; gap: 10; minUnits: 2; maxUnits: 12 }
    function test_noHoldBeforeMeasured() {
        // never laid out: a scale change must not resize the window to a made-up unit count
        const w = test.Window.width
        fresh.unit = 75
        fresh.scale = 1.5
        wait(30)
        compare(test.Window.width, w)
    }
    // Scale changed before the popup was first laid out (e.g. right after login): when it
    // appears with its saved width from the old scale, the units are read at the old scale.
    Item { id: late; property bool shown: false; width: shown ? Window.width : 0; height: 10 }
    PopupSizer { id: lateSizer; item: late; chrome: 100; unit: 50; gap: 10; minUnits: 2; maxUnits: 12; scale: 1 }
    // Login with the size already at 130%: the saved width belongs to 130%, nothing to convert.
    Item { id: login; property bool shown: false; width: shown ? Window.width : 0; height: 10 }
    PopupSizer { id: loginSizer; item: login; chrome: 100; unit: 65; gap: 10; minUnits: 2; maxUnits: 12; scale: 1.3 }
    function test_startsAtSavedScale() {
        sizer.enabled = false
        const w = loginSizer.widthFor(4)
        test.Window.window.width = w
        login.shown = true
        tryCompare(loginSizer, "units", 4)
        wait(30)
        compare(login.width, w, "not resized")
        login.shown = false
        sizer.enabled = true
    }
    function test_scaleBeforeFirstLayout() {
        lateSizer.scale = 1.3
        lateSizer.unit = 65
        wait(20)
        sizer.enabled = false                               // the other sizer shares the window
        test.Window.window.width = lateSizer.widthFor(4) - 65 * 4 + 50 * 4   // 4 units at the old size
        late.shown = true
        tryCompare(lateSizer, "units", 4)
        tryCompare(late, "width", lateSizer.widthFor(4))
        late.shown = false
        sizer.enabled = true
    }
    SignalSpy { id: rescaledSpy; target: sizer; signalName: "rescaled" }
    function test_scaleKeepsUnits() {
        sizer.scale = 1
        sizer.snapNow()
        tryCompare(content, "width", sizer.widthFor(sizer.units))
        const units = sizer.units
        verify(units >= 2)
        // a tile size change: unit grows; the width follows, the unit count stays
        rescaledSpy.clear()
        sizer.unit = 75
        sizer.scale = 1.5
        tryCompare(rescaledSpy, "count", 1)
        tryCompare(sizer, "units", units)
        tryCompare(content, "width", sizer.widthFor(units))
        // order of the property changes doesn't matter
        sizer.scale = 1
        sizer.unit = 50
        tryCompare(content, "width", sizer.widthFor(units))
        compare(sizer.units, units)
    }
    function test_unitChangeWithoutScaleIsNotHeld() {
        // switching snap mode (cells <-> groups) changes the unit but not the scale:
        // units are recomputed from the current width as before
        sizer.scale = 1
        const w = content.width
        sizer.unit = 25
        tryVerify(() => sizer.units === Math.max(2, Math.min(12, Math.round((w - 100 + 10) / 35))))
        compare(content.width, w, "no resize")
        sizer.unit = 50
    }
    // the app list is resized (or the category column comes and goes): the chrome changes,
    // the menu grows or shrinks by the same amount and keeps its tile columns
    // the popup clamps its content to the maximum width at once; the hold must use the window
    Item {
        id: clamped
        width: Math.min(Window.width, clampSizer.maximumWidth); height: 10
    }
    PopupSizer { id: clampSizer; item: clamped; chrome: 100; unit: 50; gap: 10; minUnits: 2; maxUnits: 8; settleMs: 10000 }
    // a setting changes the chrome while the menu is closed: shown again, it keeps its columns
    Item { id: closedItem; visible: false; width: Window.width; height: 10 }
    PopupSizer { id: closedSizer; item: closedItem; chrome: 100; unit: 50; gap: 10; minUnits: 2; maxUnits: 30; settleMs: 10000 }
    function test_chromeChangeWhileHidden() {
        sizer.enabled = false
        test.Window.window.width = closedSizer.widthFor(6)
        closedItem.visible = true
        tryCompare(closedSizer, "units", 6)
        closedItem.visible = false
        closedSizer.chrome = 400
        wait(30)
        compare(closedSizer.units, 6, "not recounted while hidden")
        closedItem.visible = true
        tryCompare(test.Window.window, "width", closedSizer.widthFor(6), 2000, "widened to keep 6 columns")
        compare(closedSizer.units, 6)
        closedItem.visible = false
        closedSizer.chrome = 100
        closedItem.visible = true
        tryCompare(test.Window.window, "width", closedSizer.widthFor(6), 2000, "and narrowed back")
        closedItem.visible = false
        sizer.enabled = true
    }
    // very wide menu: the column's room is given to the tiles, the window keeps its width
    function test_keepWidthOnNextChrome() {
        sizer.enabled = false
        test.Window.window.width = closedSizer.widthFor(10)
        closedItem.visible = true
        tryCompare(closedSizer, "units", 10)
        const before = test.Window.window.width
        closedSizer.maxUnits = 10               // the menu's most units follow the chrome (after it)
        closedSizer.keepWidthOnNextChrome()
        closedSizer.chrome = 40                 // the chrome may change in steps
        closedSizer.chrome = 100 - 120          // 120 px (two units + gaps) less chrome
        closedSizer.maxUnits = 30
        wait(50)
        compare(test.Window.window.width, before, "the window keeps its width")
        compare(closedSizer.units, 12, "the tiles get the room")
        wait(200)
        closedSizer.chrome = 100                // later changes: held as usual
        tryCompare(test.Window.window, "width", closedSizer.widthFor(12), 2000)
        compare(closedSizer.units, 12)
        closedItem.visible = false
        sizer.enabled = true
    }
    function test_chromeShrinkWithClampedContent() {
        sizer.enabled = false
        clampSizer.snapNow()
        test.Window.window.width = clampSizer.widthFor(8)          // as wide as it gets
        tryCompare(clamped, "width", clampSizer.widthFor(8))
        tryCompare(clampSizer, "units", 8)
        clampSizer.chrome = 500                                      // a wide column beside the tiles
        tryCompare(test.Window.window, "width", clampSizer.widthFor(8))
        tryCompare(clamped, "width", clampSizer.widthFor(8))
        compare(clampSizer.units, 8)
        const before = clampSizer.maximumWidth
        clampSizer.chrome = 100                                      // the column goes
        compare(clampSizer.maximumWidth, before, "no early clamp while the window follows")
        tryCompare(test.Window.window, "width", clampSizer.widthFor(8), 2000, "straight to the right width")
        compare(clampSizer.units, 8)
        tryCompare(clampSizer, "maximumWidth", clampSizer.widthFor(8), 1000, "then the new limit")
        sizer.enabled = true
    }
    function test_chromeChangeKeepsUnits() {
        sizer.scale = 1
        sizer.snapNow()
        tryCompare(content, "width", sizer.widthFor(sizer.units))
        const units = sizer.units
        const w = content.width
        sizer.chrome = 180
        tryCompare(content, "width", w + 80)
        compare(sizer.units, units)
        sizer.chrome = 100
        tryCompare(content, "width", w)
        compare(sizer.units, units)
        // several changes in a row (the list closing) resize the window once, to the end result
        const seen = []
        const record = () => seen.push(content.width)
        content.widthChanged.connect(record)
        sizer.chrome = 300
        wait(15)
        sizer.chrome = 180
        tryCompare(content, "width", w + 80)
        wait(300)
        content.widthChanged.disconnect(record)
        compare(seen, [w + 80], "one resize")
        compare(sizer.units, units)
        sizer.chrome = 100
        tryCompare(content, "width", w)
    }
}
