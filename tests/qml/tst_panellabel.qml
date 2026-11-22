import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Settings → General → Panel button label: optional text beside the icon, horizontal panels only.
TestCase {
    id: test
    name: "PanelLabel"
    when: windowShown
    width: 400; height: 100; visible: true
    Component { id: comp; UI.PanelLabel { height: 32 } }
    function test_noLabelByDefault() {
        const l = createTemporaryObject(comp, test, { text: "", horizontal: true })
        verify(!l.shown)
        compare(l.wantedWidth, 32, "just the icon: square")
    }
    function test_labelWidensTheButton() {
        const l = createTemporaryObject(comp, test, { text: "Start", horizontal: true })
        verify(l.shown)
        compare(l.shownText, "Start")
        verify(l.wantedWidth > 32 + 10, "icon plus text")
        const label = findChild(l, "panelLabelText")
        verify(label && label.visible && label.x >= 32, "beside the icon")
    }
    function test_verticalPanelsShowNoLabel() {
        const l = createTemporaryObject(comp, test, { text: "Start", horizontal: false, width: 32 })
        verify(!l.shown, "a vertical panel has no room")
        compare(l.wantedWidth, 32)
    }
    function test_textIsCleaned() {
        const l = createTemporaryObject(comp, test, { text: "  A\u0007B\nC" + "x".repeat(100), horizontal: true })
        compare(l.shownText.indexOf("\u0007"), -1, "control characters dropped")
        compare(l.shownText.indexOf("\n"), -1)
        compare(l.shownText.length, 30, "at most 30 characters")
        compare(findChild(l, "panelLabelText").textFormat, Text.PlainText)
        const blank = createTemporaryObject(comp, test, { text: "   ", horizontal: true })
        verify(!blank.shown, "spaces only: no label")
    }
}
