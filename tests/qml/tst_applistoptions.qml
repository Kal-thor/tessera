import QtQuick
import QtTest
import Tessera.Native
import "../../package/contents/ui" as UI

// All apps options: descriptions under names, letter headings (Start / Kickoff / none),
// and Kickoff-style categories. Uses the real app list of this system.
TestCase {
    id: test
    name: "AppListOptions"
    when: windowShown
    width: 700; height: 600
    visible: true
    function i18nc(context, text) { return text }
    function i18n(text) { return text }
    function i18ncp(context, singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count) }

    UI.Metrics { id: testMetrics }
    Component {
        id: listComp
        UI.AppList { width: 600; height: 560; metrics: testMetrics }
    }
    function all(item, pred, out) {
        out = out || []
        if (pred(item)) out.push(item)
        for (const c of item.children) all(c, pred, out)
        if (item.contentItem && item.contentItem !== item && item.contentItem.children)
            for (const c of item.contentItem.children) all(c, pred, out)
        return out
    }
    function named(item, name) { return all(item, i => i.objectName === name) }
    function loaded() {
        const al = createTemporaryObject(listComp, test)
        tryVerify(() => AppsModel.count > 10 && !AppsModel.loading, 5000)
        wait(100)
        return al
    }
    function init() { testMetrics.appDescriptions = false; testMetrics.appSections = "start"; testMetrics.appCategories = false }

    function test_descriptions() {
        let al = loaded()
        verify(named(al, "appDescription").filter(d => d.visible).length === 0, "off by default")
        testMetrics.appDescriptions = true
        wait(50)
        const shown = named(al, "appDescription").filter(d => d.visible && d.text !== "")
        verify(shown.length > 3, "descriptions under the names")
        // the comment, else the generic name (like Kickoff)
        const row = shown[0].parent.parent.parent
        verify(shown[0].text === (row.comment || row.subtitle))
        verify(shown[0].opacity < 1, "quieter than the name")
    }
    function test_letterHeadings_data() {
        return [{ tag: "start", style: "start" }, { tag: "kickoff", style: "kickoff" }, { tag: "none", style: "none" }]
    }
    function test_letterHeadings(d) {
        testMetrics.appSections = d.style
        const al = loaded()
        const list = all(al, i => i.hasOwnProperty("pinTop"))[0]
        verify(list)
        const sep = named(al, "listStartSeparator")[0]
        verify(sep)
        if (d.style === "none") {
            compare(list.section.property, "", "no letter headings")
            if (list.headerItem.firstItem) {
                verify(sep.visible, "a line between Most used and the list")
                verify(sep.height >= 1)
                verify(list.headerItem.height >= sep.y + sep.height + 4, "with some room under it")
            }
            return
        }
        verify(!sep.visible, "the letter headings already mark the start")
        compare(list.section.property, "section")
        const kick = named(al, "kickoffSection")
        const start = named(al, "startSection")
        if (d.style === "kickoff") {
            verify(kick.length > 0 && start.length === 0)
            verify(named(kick[0], "sectionLine").length >= 1, "a line after the letter")
            mouseClick(kick[0])
        } else {
            verify(start.length > 0 && kick.length === 0)
            mouseClick(start[0])
        }
        verify(al.alphabetShown, "either way, a letter opens the alphabet")
    }
    function test_categories() {
        const narrow = testMetrics.listWidth
        testMetrics.appCategories = true
        verify(testMetrics.listWidth > narrow, "the list widens for the category column")
        const al = loaded()
        verify(AppsModel.categories.length > 1, "this system has menu categories")
        const column = named(al, "categoryColumn")[0]
        verify(column && column.visible)
        verify(named(al, "categorySeparator")[0].visible, "a line under All applications")
        const items = [...new Set(named(al, "categoryItem"))]
        const names = AppsModel.categories.map(c => c.name)
        compare(names.length, new Set(names).size, "no category twice")
        compare(items.length, AppsModel.categories.length + 1, "All applications + each category")
        compare(items[0].categoryId, "")
        verify(items[0].checked, "starts on All applications")
        const cat = AppsModel.categories[0]
        items[1].clicked()
        compare(al.category, cat.id)
        const appsView = named(al, "categoryApps")[0]
        compare(appsView.count, AppsModel.appsIn(cat.id).length)
        tryVerify(() => named(al, "categoryAppRow").some(r => r.index === 0))
        const rows = [...new Set(named(al, "categoryAppRow"))]
        compare(rows.find(r => r.index === 0).storageId, AppsModel.appsIn(cat.id)[0].storageId)
        items[0].clicked()
        compare(al.category, "")
        al.reset()
        compare(al.category, "", "opening the menu starts on All applications")
        testMetrics.appCategories = false
        wait(20)
        verify(!column.visible)
    }
    // Settings → General
    Component {
        id: generalPage
        UI.ConfigGeneral {}
    }
    function test_settings() {
        const p = createTemporaryObject(generalPage, test)
        verify(p)
        const d = all(p, i => i.objectName === "appDescriptionsBox")[0]
        verify(d && !d.checked)
        d.toggle()
        verify(p.cfg_appDescriptions)
        const sec = all(p, i => i.objectName === "appSectionsBox")[0]
        compare(sec.currentValue, "start")
        sec.activated(1)
        compare(p.cfg_appSections, "kickoff")
        sec.activated(2)
        compare(p.cfg_appSections, "none")
        const view = all(p, i => i.objectName === "appListViewBox")[0]
        compare(view.currentValue, "list")
        view.activated(1)
        compare(p.cfg_appListView, "categories")
        // "share the tile space" belongs to "start hidden"
        const share = all(p, i => i.objectName === "appListShareBox")[0]
        p.cfg_appListHidden = false
        verify(!share.enabled)
        p.cfg_appListHidden = true
        verify(share.enabled)
        share.toggle()
        verify(p.cfg_appListShare)
    }
    // live bug: clicking an app in All apps did nothing
    SignalSpy { id: launchSpy; signalName: "launch" }
    function test_clickLaunches_data() {
        return [
            { tag: "defaults", desc: false, sections: "start", cats: false },
            { tag: "descriptions", desc: true, sections: "start", cats: false },
            { tag: "kickoff headings", desc: false, sections: "kickoff", cats: false },
            { tag: "categories", desc: false, sections: "start", cats: true },
            { tag: "all on", desc: true, sections: "kickoff", cats: true },
        ]
    }
    function test_clickLaunches(d) {
        testMetrics.appDescriptions = d.desc; testMetrics.appSections = d.sections; testMetrics.appCategories = d.cats
        const al = loaded()
        launchSpy.target = al
        launchSpy.clear()
        const rows = all(al, i => i.objectName === "" && i.hasOwnProperty("storageId") && i.hasOwnProperty("isNew") && i.visible && i.width > 0)
        const row = rows.find(r => { const p = r.mapToItem(al, r.width / 2, r.height / 2); return p.y > 0 && p.y < al.height && p.x > 0 })
        verify(row, "a visible app row")
        mouseClick(row, row.width / 2, row.height / 2)
        compare(launchSpy.count, 1, "the click launches " + row.storageId)
        compare(launchSpy.signalArguments[0][0], row.storageId)
    }
    // Settings → General → "Most used apps": how many (1–15; the checkbox turns them off)
    function test_mostUsedCount() {
        const al = createTemporaryObject(listComp, test)
        const model = al.mostUsedModel
        verify(model)
        compare(model.limit, 6, "six by default")
        al.mostUsedCount = 12
        compare(model.limit, 12)
        al.mostUsedCount = 99
        compare(model.limit, 15, "at most 15")
        al.mostUsedCount = -3
        compare(model.limit, 1, "at least 1 while shown")
        al.showMostUsed = false
        compare(model.limit, 0, "off")
    }
}
