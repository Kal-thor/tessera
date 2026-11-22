import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Trackpad/wheel scrolling in All apps must not snap back to the top.
TestCase {
    id: test
    name: "AppListScroll"
    when: windowShown
    width: 400; height: 600
    visible: true
    function i18nc(context, text) { return text }
    function i18n(text) { return text }
    function i18ncp(context, singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count) }

    Component {
        id: listComp
        UI.AppList { width: 360; height: 560 }
    }
    function findList(item) {
        if (item.objectName === "" && item.hasOwnProperty("pinTop")) return item
        for (const c of item.children) { const f = findList(c); if (f) return f }
        if (item.contentItem && item.contentItem !== item) {
            for (const c of item.contentItem.children) { const f = findList(c); if (f) return f }
        }
        return null
    }

    function scrollsAndStays(pixelDelta) {
        const al = createTemporaryObject(listComp, test)
        al.reset()
        const list = findList(al)
        verify(list, "found the ListView")
        tryVerify(() => list.count > 30, 5000, "apps loaded")
        wait(300)   // async header settles
        const top = list.contentY
        // 40 small trackpad steps (pixelDelta), or wheel notches (angleDelta)
        for (let i = 0; i < 40; ++i) {
            if (pixelDelta) mouseWheel(al, 180, 280, 0, -36, Qt.NoButton, Qt.NoModifier, 0, -30)
            else mouseWheel(al, 180, 280, 0, -120)
            wait(16)
        }
        const scrolled = list.contentY
        verify(scrolled > top + 200, "scrolled down: " + top + " → " + scrolled)
        wait(500)   // delegates created during the scroll change originY; nothing may pull back
        verify(list.contentY > top + 200, "stays down: " + list.contentY + " (top " + top + ")")
        verify(!list.pinTop, "user scrolling ends the header pin")
    }
    function test_trackpadScrollStays() { scrollsAndStays(true) }
    function test_wheelScrollStays() { scrollsAndStays(false) }
}
