import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// The small "Save current layout as" prompt inside the menu
TestCase {
    id: test
    name: "SaveLayoutPrompt"
    when: windowShown
    width: 500; height: 400
    visible: true
    function i18nc(c, t) { return t }
    Item { id: host; anchors.fill: parent }
    UI.SaveLayoutPrompt {
        id: prompt
        parent: host
        existsCheck: (n) => n.toLowerCase() === "work"
    }
    SignalSpy { id: spy; target: prompt; signalName: "saveRequested" }
    function named(root, n) {
        if (!root) return null
        if (root.objectName === n) return root
        const kids = root.contentItem ? [root.contentItem] : []
        for (const c of (root.children || []).concat(kids)) { const r = named(c, n); if (r) return r }
        return null
    }
    function test_prompt() {
        prompt.openPrompt()
        tryVerify(() => prompt.opened)
        const field = named(prompt.contentItem, "layoutNameField")
        const button = named(prompt.contentItem, "saveLayoutButton")
        const box = named(prompt.contentItem, "withSettingsBox")
        verify(field && button && box)
        verify(field.activeFocus, "ready to type")
        verify(!button.enabled, "no name yet")
        keyClick(Qt.Key_G); keyClick(Qt.Key_A)
        compare(field.text, "ga")
        verify(button.enabled)
        compare(button.text, "Save")
        field.text = "work"
        compare(button.text, "Replace", "the name is taken: says it replaces")
        box.checked = true
        keyClick(Qt.Key_Return)
        compare(spy.count, 1)
        compare(Array.from(spy.signalArguments[0]), ["work", true])
        tryVerify(() => !prompt.visible)
        prompt.openPrompt()
        tryVerify(() => prompt.opened)
        compare(named(prompt.contentItem, "layoutNameField").text, "", "starts empty again")
        prompt.close()
    }
}
