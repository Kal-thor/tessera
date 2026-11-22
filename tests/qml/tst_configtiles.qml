import QtQuick
import QtTest
import Tessera.Native

// The Tiles settings page inside a stand-in for Plasma's settings dialog, which handles
// Return with Keys.onReturnPressed on a parent item (AppletConfiguration.qml: OK).
TestCase {
    id: test
    name: "ConfigTilesPage"
    when: windowShown
    width: 800; height: 900
    visible: true
    function i18nc(context, text) {
        let s = text
        for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i])
        return s
    }

    Item {
        id: dialog
        anchors.fill: parent
        property int okPressed: 0
        Keys.onReturnPressed: okPressed++
        Keys.onEnterPressed: okPressed++
        Loader {
            id: page
            anchors.fill: parent
            source: "../../package/contents/ui/ConfigTiles.qml"
        }
    }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        if (item.contentItem && item.contentItem !== item) return find(item.contentItem, name)
        return null
    }

    function test_enterInCitySearchDoesNotCloseTheDialog() {
        tryCompare(page, "status", Loader.Ready)
        const field = find(page.item, "weatherSearch")
        verify(field, "search field")
        field.forceActiveFocus()
        tryVerify(() => field.activeFocus)
        keyClick(Qt.Key_B)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Enter)
        compare(dialog.okPressed, 0, "Return/Enter stay in the search field")
    }
    function test_defaultColour() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        p.cfg_tileColor = "clear"
        const box = find(p, "tileColorBox")
        verify(box)
        compare(box.currentValue, "clear", "Clear is the default")
        box.activated(box.indexOfValue("clearmatte"))
        compare(p.cfg_tileColor, "clearmatte")
        box.activated(box.indexOfValue("accent"))
        compare(p.cfg_tileColor, "accent")
        verify(box.indexOfValue("none") >= 0)
        p.cfg_tileColor = "#27ae60"
        compare(box.currentValue, "custom", "an own colour shows as Custom")
        verify(find(p, "tileColorSwatch").visible)
    }
    function test_dragGhostOption() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        const box = find(p, "dragGhostBox")
        verify(box)
        p.cfg_dragGhost = true
        verify(box.checked)
        box.toggle()
        compare(p.cfg_dragGhost, false)
    }
    function test_tileStyleControls() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        const box = find(p, "tileStyleBox")
        verify(box)
        p.cfg_tileStyle = "solid"
        compare(box.currentIndex, 0)
        box.activated(2)
        compare(p.cfg_tileStyle, "matte")
        const clarity = find(p, "glassClaritySlider")
        verify(clarity)
        p.cfg_glassClarity = 30
        compare(clarity.value, 30)
        clarity.value = 80
        clarity.moved()
        compare(p.cfg_glassClarity, 80)
        verify(find(p, "glassClarityRow").enabled, "usable even when only some tiles are glass")
    }
    function test_pinLabelChoice() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        const box = find(p, "pinLabelBox")
        verify(box)
        p.cfg_pinLabel = "start"
        compare(box.currentIndex, 0)
        compare(box.currentText, "Pin to Start")
        box.activated(1)
        compare(p.cfg_pinLabel, "tessera")
    }
    function test_calendarSources() {
        tryCompare(page, "status", Loader.Ready)
        const p = page.item
        p.cfg_calendarSources = []
        const field = find(p, "calendarSourceField")
        const add = find(p, "calendarSourceAdd")
        verify(field && add)
        // a private link: added, shown by host only
        field.text = "webcal://calendar.google.com/calendar/ical/x%40group/private-SECRET/basic.ics"
        add.clicked()
        compare(p.cfg_calendarSources.length, 1)
        compare(field.text, "", "field cleared")
        const rows = []
        const walk = (it) => { if (it.objectName === "calendarSourceRow" && it.visible) rows.push(it); for (const c of it.children) walk(c) }
        walk(p)
        compare(rows.length, 1)
        compare(rows[0].text, "calendar.google.com")
        verify(rows[0].text.indexOf("SECRET") < 0, "the private part isn't shown")
        // invalid: not added, and says why
        field.text = "ftp://example.com/cal.ics"
        add.clicked()
        compare(p.cfg_calendarSources.length, 1)
        verify(find(p, "calendarSourceError").visible)
        // Enter adds, and doesn't reach the dialog's OK
        field.text = "/home/user/Work.ics"
        field.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(p.cfg_calendarSources.length, 2)
        compare(dialog.okPressed, 0)
        // remove
        const rows2 = []
        const walk2 = (it) => { if (it.objectName === "calendarSourceRemove" && it.visible) rows2.push(it); for (const c of it.children) walk2(c) }
        walk2(p)
        rows2[0].clicked()
        compare(p.cfg_calendarSources, ["/home/user/Work.ics"])
    }
    function test_akonadiChoice() {
        tryCompare(page, "status", Loader.Ready)
        const ak = find(page.item, "calendarAkonadi")
        verify(ak)
        compare(ak.enabled, LiveTiles.akonadiAvailable, "offered, usable only when built with Akonadi")
        if (!LiveTiles.akonadiAvailable) verify(find(page.item, "akonadiNote").visible, "explains what's missing")
    }
    function test_weatherPlaceLabelSitsOnTheCurrentPlace() {
        tryCompare(page, "status", Loader.Ready)
        const label = find(page.item, "weatherPlaceLabel")
        verify(label)
        // the form label belongs to the row showing the place (not to the search field)
        verify(label.parent.toString().indexOf("ColumnLayout") < 0, "place label is a form row of its own")
    }
}
