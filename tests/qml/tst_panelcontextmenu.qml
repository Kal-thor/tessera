import QtQuick
import QtTest
import Tessera.Native
import "../../package/contents/ui" as UI

TestCase {
    id: test
    name: "PanelContextMenu"
    when: windowShown
    visible: true
    width: 640; height: 480
    function i18nc(context, text) { return text }

    function test_nativeUnavailableTool() {
        compare(typeof Launcher.canLaunchTool, "function")
        compare(Launcher.canLaunchTool("not-a-tool"), false)
        compare(Launcher.launchTool("not-a-tool"), false)
    }
}
