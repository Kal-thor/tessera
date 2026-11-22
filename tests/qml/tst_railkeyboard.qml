import QtQuick
import QtTest
import "../../package/contents/ui" as UI

TestCase {
    id: test
    name: "RailAndListKeyboard"
    when: windowShown
    width: 800; height: 700
    visible: true
    function i18nc(context, text) { return text.replace("%1", arguments[2]) }
    function i18ncp(context, singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count) }

    Item { id: before; width: 1; height: 1; activeFocusOnTab: true }
    UI.Rail {
        layoutJson: '[{"id":"fullscreen","visible":false}]'   // the classic button set
        id: rail
        x: 10; height: 600
        KeyNavigation.tab: after
        KeyNavigation.backtab: before
    }
    Item { id: after; x: 200; width: 1; height: 1; activeFocusOnTab: true }

    function focused() { return rail.Window.activeFocusItem }
    // every test starts like a freshly opened menu: the top button is the remembered one
    function init() { rail.buttons[0].focus = true; before.forceActiveFocus() }

    function test_focusingTheRailFocusesAButton() {
        rail.forceActiveFocus()
        verify(focused() !== rail, "the rail itself must not hold focus")
        compare(focused().text, "Expand")
    }
    function test_arrowsMoveBetweenButtons() {
        rail.forceActiveFocus()
        const names = [focused().text]
        for (let i = 0; i < 6; ++i) { keyClick(Qt.Key_Down); names.push(focused().text) }
        compare(names.slice(2), ["Places", "Documents", "Pictures", "Settings", "Power"])
        keyClick(Qt.Key_Down)                       // wraps to the top
        compare(focused().text, "Expand")
        keyClick(Qt.Key_Up)                         // and back to the bottom
        compare(focused().text, "Power")
    }
    function test_railIsOneTabStop() {
        rail.forceActiveFocus()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Tab)
        compare(focused(), after, "Tab leaves the rail instead of visiting each button")
        rail.forceActiveFocus()
        keyClick(Qt.Key_Backtab)
        compare(focused(), before)
    }
    function test_reenteringRemembersButton() {
        rail.forceActiveFocus()
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
        const name = focused().text
        after.forceActiveFocus()
        rail.forceActiveFocus()
        compare(focused().text, name)
    }
}
