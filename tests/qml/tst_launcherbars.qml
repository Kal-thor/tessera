import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../../package/contents/ui" as UI
TestCase {
    name: "LauncherBarsLayout"
    when: windowShown
    width: 1000; height: 700; visible: true
    function i18nc(c,t) { return t }
    function test_placementAndReservations() {
        const c = Qt.createComponent("../../package/contents/ui/LauncherBars.qml")
        verify(c.status === Component.Ready, c.errorString())
        const bar = createTemporaryObject(c, this, {width: 800, height: 600})
        verify(bar.sideInset > 0); compare(bar.bottomInset, 0)
        bar.placement = "bottom"
        compare(bar.sideInset, 0); verify(bar.bottomInset > 0)
        compare(bar.primaryRail.section, "bottom")
        bar.placement = "split"
        bar.layoutJson = '[{"id":"power","placement":"bottom"}]'
        verify(bar.sideInset > 0); verify(bar.bottomInset > 0)
        bar.barMode = "names"
        verify(bar.sideInset >= bar.metrics.railExpandedWidth)
        bar.barMode = "pill"
        verify(bar.primaryRail.x > 0)
        // the pill must stand out from the popup behind it, without an own colour set
        const bg = findChild(bar.primaryRail, "railBackground")
        verify(bg.visible)
        verify(bg.border.width >= 1 && bg.border.color.a > 0.1, "outlined")
        verify(Math.abs(bg.color.r - bar.primaryRail.Kirigami.Theme.backgroundColor.r) > 0.02
               || Math.abs(bg.color.g - bar.primaryRail.Kirigami.Theme.backgroundColor.g) > 0.02, "tinted, not the popup colour")
        bar.barMode = "compact"
        compare(bar.sideInset, 0)
        compare(bar.primaryRail.section, "bottom")
    }
    function test_symbolicPlaceIcons() {
        // full-colour folder icons appear once the bar icons are made bigger
        const c = Qt.createComponent("../../package/contents/ui/LauncherBars.qml")
        const bar = createTemporaryObject(c, this, {width: 800, height: 600})
        const names = bar.primaryRail.buttons.map(b => b.icon.name)
        verify(names.indexOf("folder-documents-symbolic") >= 0, names)
        verify(names.indexOf("folder-pictures-symbolic") >= 0, names)
    }
    function test_splitDropIntoEmptyBottom() {
        const c = Qt.createComponent("../../package/contents/ui/LauncherBars.qml")
        verify(c.status === Component.Ready, c.errorString())
        const bar = createTemporaryObject(c, this, {width:800, height:600, placement:"split", editMode:true})
        bar.layoutEdited.connect(json => bar.layoutJson = json)
        verify(bar.bottomInset > 0)
        const btn = bar.primaryRail.buttons[5]
        mousePress(btn, btn.width/2, btn.height/2)
        mouseMove(btn, btn.width/2, btn.height/2 - 20, 30)
        mouseMove(bar, 300, 590, 50)
        mouseRelease(bar, 300, 590)
        tryVerify(() => bar.layoutJson.indexOf('"placement":"bottom"') >= 0)
    }
    function test_cornerSquare() {
        const c = Qt.createComponent("../../package/contents/ui/LauncherBars.qml")
        const bar = createTemporaryObject(c, this, {width: 800, height: 600, placement: "split",
                                                    layoutJson: '[{"id":"power","placement":"bottom"}]'})
        const corner = findChild(bar, "cornerBar")
        verify(corner)
        verify(corner.visible, "both bars: the corner is its own square")
        compare(corner.x, 0)
        compare(corner.width, bar.sideInset)
        compare(corner.height, bar.bottomInset)
        compare(corner.y, bar.height - bar.bottomInset)
        compare(corner.buttons.length, 0, "empty by default")
        bar.layoutJson = '[{"id":"power","placement":"bottom"},{"id":"user","placement":"corner"}]'
        compare(corner.buttons.length, 1)
        compare(corner.buttons[0].actionId, "user")
        verify(findChild(bar, "sideBar").buttons.every(b => b.actionId !== "user"))
        verify(findChild(bar, "bottomBar").buttons.every(b => b.actionId !== "user"))
        // an item in the corner keeps the bottom strip even if nothing else is on it
        bar.layoutJson = '[{"id":"user","placement":"corner"}]'
        verify(bar.bottomInset > 0)
        verify(corner.visible)
        // one bar only: no corner; its item shows in that bar
        bar.placement = "left"
        verify(!corner.visible)
        verify(findChild(bar, "sideBar").buttons.some(b => b.actionId === "user"))
        bar.placement = "bottom"
        verify(!corner.visible)
        verify(findChild(bar, "bottomBar").buttons.some(b => b.actionId === "user"))
    }
}
