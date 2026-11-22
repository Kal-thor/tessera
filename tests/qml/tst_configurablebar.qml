import QtQuick
import QtTest
import "../../package/contents/ui" as UI
TestCase {
    name: "ConfigurableBar"
    when: windowShown
    width: 900; height: 700; visible: true
    function i18nc(c, t) { return t }
    // the classic button set: the later Full screen button hidden (its own tests: tst_barsettings)
    Component { id: railComponent; UI.Rail { height: 600; layoutJson: '[{"id":"fullscreen","visible":false}]' } }
    function test_modes_data() { return ["expanding", "icons", "names", "pill", "compact"].map(m => ({tag:m, mode:m})) }
    function test_modes(data) {
        const rail = createTemporaryObject(railComponent, this)
        rail.barMode = data.mode
        compare(rail.effectiveMode, data.mode)
        rail.expandFromHover()
        compare(rail.labelsShown, data.mode === "expanding" || data.mode === "names" || data.mode === "pill")
        if (data.mode === "icons" || data.mode === "compact") verify(!rail.expanded)
        if (data.mode === "names") tryCompare(rail, "width", rail.expandedWidth)
    }
    function test_editDragPersistsOrder() {
        const rail = createTemporaryObject(railComponent, this)
        rail.editMode = true
        rail.layoutEdited.connect(json => rail.layoutJson = json)
        const power = rail.buttons[6], user = rail.buttons[1]
        mousePress(power, power.width / 2, power.height / 2)
        mouseMove(power, power.width / 2, power.height / 2 - 20, 30)
        // the upper half of an item: lands before it
        const end = user.mapToItem(rail, user.width / 2, user.height / 4)
        mouseMove(rail, end.x, end.y, 50)
        mouseRelease(rail, end.x, end.y)
        tryVerify(() => rail.buttons[1].actionId === "power")
        verify(rail.layoutJson.length > 0)
    }
    function test_orderAndHiddenMenu() {
        const rail = createTemporaryObject(railComponent, this)
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"power"},{"id":"user","visible":false}]'
        compare(rail.buttons.map(b => b.actionId), ["menu", "power", "places", "documents", "pictures", "settings"])
        rail.buttons[0].forceActiveFocus()
        keyClick(Qt.Key_Down)
        compare(rail.Window.activeFocusItem.actionId, "power")
        rail.layoutJson = JSON.stringify(["user","places","documents","pictures","settings","power","fullscreen"].map(id => ({id:id,visible:false})))
        compare(rail.buttons.length, 1)
        rail.menuTogglesAppList = true
        compare(rail.buttons[0].text, "All apps")
        rail.buttons[0].forceActiveFocus(); keyClick(Qt.Key_Down)
        compare(rail.Window.activeFocusItem.actionId, "menu")
    }
    function test_splitAndHorizontalNavigation() {
        const rail = createTemporaryObject(railComponent, this)
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"power","placement":"bottom"}]'
        rail.placement = "split"
        compare(rail.buttons.map(b => b.actionId), ["menu","user","places","documents","pictures","settings"])
        rail.section = "bottom"
        compare(rail.buttons.map(b => b.actionId), ["power"])
        verify(rail.horizontal)
        rail.placement = "bottom"
        compare(rail.buttons[0].actionId, "menu")
        rail.buttons[0].forceActiveFocus(); keyClick(Qt.Key_Right)
        compare(rail.Window.activeFocusItem.actionId, "power")
    }

    function byId(rail, id) { return rail.buttons.find(b => b.actionId === id) }
    function test_placesButton() {
        const rail = createTemporaryObject(railComponent, this)
        const places = byId(rail, "places")
        verify(places && places.visible)
        compare(places.text, "Places")
        compare(places.icon.name, "compass", "Kickoff's Places icon")
        let asked = 0
        rail.placesRequested.connect(() => ++asked)
        mouseClick(places)
        compare(asked, 1)
        rail.placesOpen = true
        verify(places.checked, "shows that the panel is open")
        rail.editMode = true
        mouseClick(places)
        compare(asked, 1, "edit mode: clicks don't open it")
    }
    function test_gapAndStretchVertical() {
        const rail = createTemporaryObject(railComponent, this)
        const ext = rail.buttonExtent
        const before = byId(rail, "documents").y - byId(rail, "places").y
        compare(before, ext)
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"user"},{"id":"places"},{"id":"gap-1"},{"id":"documents"}]'
        tryCompare(byId(rail, "documents"), "y", byId(rail, "places").y + ext + rail.spacerExtent("gap"))
        // without a stretch the actions sit at the bottom (today's look); a stretch splits them
        compare(byId(rail, "power").y + ext, rail.height)
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"user"},{"id":"places"},{"id":"stretch-1"},{"id":"documents"}]'
        tryCompare(byId(rail, "user"), "y", ext, 1000, "before the stretch: right below the menu button")
        compare(byId(rail, "places").y, 2 * ext)
        compare(byId(rail, "power").y + ext, rail.height, "after it: at the far end")
    }
    function test_stretchHorizontal() {
        const rail = createTemporaryObject(railComponent, this, { section: "bottom", placement: "bottom" })
        rail.width = 800
        compare(byId(rail, "power").x + byId(rail, "power").width < 400, true, "packed at the start")
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"user"},{"id":"places"},{"id":"stretch-1"}]'
        tryVerify(() => Math.abs(byId(rail, "power").x + byId(rail, "power").width - 800) < 1, 1000, "pushed to the far end")
        compare(byId(rail, "places").x, 2 * rail.buttonWidth)
    }
    function test_spacersOnlyShowWhileEditing() {
        const rail = createTemporaryObject(railComponent, this)
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"user"},{"id":"gap-1"},{"id":"stretch-2"}]'
        const gap = findChild(rail, "spacer-gap-1")
        verify(gap)
        verify(!gap.outlined, "invisible normally")
        rail.editMode = true
        verify(gap.outlined)
        verify(findChild(rail, "spacer-stretch-2").height >= rail.spacerExtent("gap"), "a stretch can be grabbed while editing")
        verify(rail.buttons.every(b => b.actionId.indexOf("gap") < 0), "spacers aren't keyboard stops")
        rail.layoutEdited.connect(json => rail.layoutJson = json)
        rail.removeSpacer("gap-1")
        tryVerify(() => rail.layoutJson.indexOf("gap-1") < 0)
        rail.addSpacer("gap")
        tryVerify(() => rail.layoutJson.indexOf("gap-1") >= 0)
    }
    function test_dragShowsTheIconAndMakesRoom() {
        const rail = createTemporaryObject(railComponent, this)
        rail.editMode = true
        rail.layoutEdited.connect(json => rail.layoutJson = json)
        const power = byId(rail, "power"), user = byId(rail, "user"), places = byId(rail, "places")
        const userY = user.y
        mousePress(power, power.width / 2, power.height / 2)
        mouseMove(power, power.width / 2, power.height / 2 - 20, 30)
        const end = user.mapToItem(rail, user.width / 2, user.height / 4)
        mouseMove(rail, end.x, end.y, 50)
        mouseMove(rail, end.x, end.y + 1, 50)
        const ghost = findChild(rail, "dragGhost")
        verify(ghost.visible, "the icon follows the pointer")
        compare(ghost.iconSource, power.icon.name)
        verify(Math.abs(ghost.y + ghost.height / 2 - end.y) <= 2, "under the pointer: " + ghost.y)
        compare(power.opacity, 0, "the original makes way")
        tryVerify(() => user.y > userY, 1000, "the others slide apart")
        mouseRelease(rail, end.x, end.y + 1)
        tryVerify(() => rail.buttons[1].actionId === "power")
        verify(!ghost.visible)
        tryCompare(power, "opacity", 1)
    }
    function test_menuButtonIsMovable() {
        const rail = createTemporaryObject(railComponent, this)
        rail.editMode = true
        rail.layoutEdited.connect(json => rail.layoutJson = json)
        const menu = byId(rail, "menu"), power = byId(rail, "power")
        // drag the menu button below Power
        mousePress(menu, menu.width / 2, menu.height / 2)
        mouseMove(menu, menu.width / 2, menu.height / 2 + 20, 30)
        const end = power.mapToItem(rail, power.width / 2, power.height * 0.8)
        mouseMove(rail, end.x, end.y, 50)
        mouseMove(rail, end.x, end.y + 1, 50)
        verify(findChild(rail, "dragGhost").visible, "its icon follows the pointer too")
        mouseRelease(rail, end.x, end.y + 1)
        tryVerify(() => rail.buttons[rail.buttons.length - 1].actionId === "menu")
        tryCompare(menu, "y", rail.height - rail.buttonExtent, 1000, "at the far end")
        rail.editMode = false
        // not leading any more: no top group, the whole set sits at the far end (add a stretch to split it)
        tryCompare(byId(rail, "user"), "y", rail.height - 7 * rail.buttonExtent)
    }
    function test_menuOnTheBottomBar() {
        const rail = createTemporaryObject(railComponent, this, { placement: "split" })
        rail.layoutJson = '[{"id":"fullscreen","visible":false},{"id":"menu","placement":"bottom"}]'
        verify(!byId(rail, "menu"), "not on the side bar")
        rail.section = "bottom"
        compare(rail.buttons.map(b => b.actionId), ["menu"])
    }
    // more shortcuts and your own folders show as buttons once turned on / added
    function test_moreShortcutsAndFolders() {
        const rail = createTemporaryObject(railComponent, this)
        const before = rail.buttons.map(b => b.actionId)
        verify(before.indexOf("downloads") < 0, "hidden until turned on")
        rail.layoutJson = JSON.stringify([{id: "menu"}, {id: "downloads"}, {id: "filemanager"},
                                          {id: "folder-1", url: "file:///tmp", label: "Temp"}])
        const ids = rail.buttons.map(b => b.actionId)
        compare(ids.slice(0, 4), ["menu", "downloads", "filemanager", "folder-1"])
        const folder = rail.buttons[3]
        compare(folder.text, "Temp")
        verify(folder.visible && folder.height > 0)
        verify(rail.buttons[1].y > rail.buttons[0].y && folder.y > rail.buttons[2].y, "laid out in order")
        rail.buttons[0].forceActiveFocus()
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
        compare(rail.Window.activeFocusItem.actionId, "folder-1", "reachable by keyboard")
    }
}
