import QtQuick
import QtTest
import Tessera.Native
import "../../package/contents/ui" as UI

// Menus tell the popup when they're open, so it takes clicks over its whole window: a menu that
// reached past what Tessera draws couldn't be clicked there.
TestCase {
    id: test
    name: "MenuInput"
    when: windowShown
    width: 600; height: 400; visible: true
    function i18nc(c, t) { return t }
    function i18n(t) { return t }
    function i18ncp(c, s, p, n) { return (n === 1 ? s : p).replace("%1", n) }
    Item { id: host; anchors.fill: parent }
    PopupFrame { id: frame; item: host }
    function test_menusReportOpen_data() {
        return ["AppContextMenu", "BackgroundContextMenu", "SearchResultMenu", "TileContextMenu"].map(n => ({ tag: n, file: n }))
    }
    function test_menusReportOpen(d) {
        const c = Qt.createComponent("../../package/contents/ui/" + d.file + ".qml")
        verify(c.status === Component.Ready, c.errorString())
        const m = createTemporaryObject(c, test, { parent: host })
        verify(m)
        compare(PopupInput.openMenus(host), 0)
        m.popup(host, 10, 10)
        tryVerify(() => PopupInput.openMenus(host) === 1, 1000, d.file + " reports open")
        m.close()
        tryVerify(() => PopupInput.openMenus(host) === 0, 1000, "and closed")
    }
}
