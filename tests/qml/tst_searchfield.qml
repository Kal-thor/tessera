import QtQuick
import QtTest
import "../../package/contents/ui" as UI

TestCase {
    name: "SearchFieldAnnouncesTopResult"
    when: windowShown
    width: 400; height: 100
    visible: true
    function i18nc(context, text) {
        let s = text
        for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i])
        return s
    }
    UI.SearchField { id: field; width: 300 }
    SignalSpy { id: undoSpy; target: field; signalName: "undoOutside" }
    SignalSpy { id: redoSpy; target: field; signalName: "redoOutside" }

    // Ctrl+Z in the search box: its own text first; with nothing to undo there, the layout
    // (the box often has the focus right after a tile was dragged)
    function test_undoGoesToTheLayoutWhenTheBoxHasNothing() {
        field.clear()
        undoSpy.clear(); redoSpy.clear()
        field.forceActiveFocus()
        verify(!field.canUndo)
        keyClick(Qt.Key_Z, Qt.ControlModifier)
        compare(undoSpy.count, 1, "nothing typed: the layout's undo")
        keyClick(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier)
        compare(redoSpy.count, 1)
        keyClick(Qt.Key_Y, Qt.ControlModifier)
        compare(redoSpy.count, 2, "Ctrl+Y too")
        keyClick(Qt.Key_K)
        keyClick(Qt.Key_A)
        compare(field.text, "ka")
        keyClick(Qt.Key_Z, Qt.ControlModifier)
        compare(undoSpy.count, 1, "typed text: the box undoes it")
        verify(field.text !== "ka")
        field.clear()
    }

    function test_descriptionNamesTheSelectedResult() {
        field.topResult = ""
        compare(field.Accessible.description, "")
        field.topResult = "Kate, Advanced Text Editor"
        compare(field.Accessible.description, "Top result: Kate, Advanced Text Editor. Press Enter to open, Down for more")
    }
}
