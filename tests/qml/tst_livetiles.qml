import QtQuick
import QtTest
import Tessera.Native
import "../../package/contents/ui" as UI

// Live tiles in the tile: feed → template, flip, badge, off switch, plain text only.
TestCase {
    id: test
    name: "LiveTiles"
    when: windowShown
    width: 800; height: 600
    visible: true
    function i18nc(context, text) {
        let s = text
        for (let i = 2; i < arguments.length; ++i) s = s.replace("%" + (i - 1), arguments[i])
        return s
    }
    function i18ncp(context, singular, plural, count) { return (count === 1 ? singular : plural).replace("%1", count) }

    UI.Metrics { id: metrics }
    function tileData(size, extra) {
        const w = size === "small" ? 1 : size === "medium" ? 2 : 4
        const h = size === "large" ? 4 : size === "small" ? 1 : 2
        return Object.assign({ id: "t", type: "app", key: "test.app.desktop", name: "Mail", iconName: "mail-message",
                               size: size, x: 0, y: 0, w: w, h: h, color: "", image: "", installed: true,
                               feed: "test.app", liveEnabled: true, children: [], preview: [], count: 0 }, extra || {})
    }
    Component { id: tileComp; UI.Tile {} }

    function feedJson(id, templ, frames, extra) {
        return JSON.stringify(Object.assign({ format: "tessera-feed", version: 1, id: id, template: templ, frames: frames }, extra || {}))
    }
    function find(item, name) {
        if (item.objectName === name) return item
        for (const c of item.children) { const f = find(c, name); if (f) return f }
        return null
    }
    function texts(item, out) {
        if (item.text !== undefined && item.textFormat !== undefined && item.visible) out.push(item)
        for (const c of item.children) texts(c, out)
        return out
    }
    function init() { LiveTiles.clear("test.app"); LiveTiles.clear("test.other") }

    function count(item) { let n = 1; for (const c of item.children) n += count(c); return n }
    // Opening the menu touches every item (Plasma switches the popup's enabled state, and the
    // theme follows it through the whole tree), so a plain tile must stay small: no live face
    // and no rename field until they are needed.
    function test_plainTileIsLean() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("medium") })
        verify(!tile.live)
        compare(find(tile, "liveFace"), null, "no live face on a plain tile")
        compare(find(tile, "folderNameField"), null, "no rename field until renaming")
        verify(count(tile) < 40, "a plain tile has few items (" + count(tile) + ")")
        compare(LiveTiles.push("test.app", feedJson("test.app", "text", [{ title: "Inbox", text: ["Hi"] }])), "")
        tryVerify(() => find(tile, "liveFace") !== null, 1000, "made when the tile goes live")
        LiveTiles.clear("test.app")
        tryVerify(() => find(tile, "liveFace") === null, 1000, "and dropped again")
    }
    function test_staticWithoutFeed() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("medium") })
        verify(!tile.live)
        verify(find(tile, "tileIcon").visible)
    }
    function test_feedMakesTileLive() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide") })
        compare(LiveTiles.push("test.app", feedJson("test.app", "text", [{ title: "Inbox", text: ["Alice: Lunch?"] }])), "")
        tryVerify(() => tile.live)
        verify(!find(tile, "tileIcon").visible, "the icon gives way to live content")
        compare(find(tile, "liveTitle").text, "Inbox")
        verify(find(tile, "tileLabel").visible, "the name stays")
        verify(tile.Accessible.description.indexOf("Alice: Lunch?") >= 0, "screen readers hear the live content")
        LiveTiles.clear("test.app")
        tryVerify(() => !tile.live)
        verify(find(tile, "tileIcon").visible)
    }
    function test_invalidFeedIsRejected() {
        const err = LiveTiles.push("test.app", feedJson("test.app", "qml", [{ title: "x" }]))
        verify(err.indexOf("template") >= 0, err)
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide") })
        verify(!tile.live)
    }
    function test_plainTextOnly() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("large") })
        LiveTiles.push("test.app", feedJson("test.app", "list", [{ title: "<b>bold</b> <img src='http://x/y.png'>", text: ["<a href='x'>link</a>"] }]))
        tryVerify(() => tile.live)
        const all = texts(find(tile, "liveFace"), [])
        verify(all.length > 0)
        for (const t of all) compare(t.textFormat, Text.PlainText, "every feed text is plain: " + t.text)
        compare(find(tile, "liveTitle").text, "<b>bold</b> <img src='http://x/y.png'>")
    }
    function test_flipCyclesFrames() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide") })
        LiveTiles.push("test.app", feedJson("test.app", "text", [{ title: "One" }, { title: "Two" }, { title: "Three" }], { flipInterval: 6 }))
        tryVerify(() => tile.live)
        const face = find(tile, "liveFace")
        compare(face.flipTimer.interval, 6000)
        verify(face.flipTimer.running)
        compare(face.index, 0)
        face.next()
        compare(face.index, 1)
        tryVerify(() => face.shown.frame.title === "Two" && face.shown.opacity === 1, 3000)
        face.next(); face.next()
        compare(face.index, 0, "wraps around")
        // only while the menu is open
        metrics.liveRunning = false
        verify(!face.flipTimer.running)
        metrics.liveRunning = true
    }
    function test_crossFadeWhenFlipOff() {
        metrics.liveFlip = false
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide") })
        LiveTiles.push("test.app", feedJson("test.app", "text", [{ title: "One" }, { title: "Two" }]))
        tryVerify(() => tile.live)
        const face = find(tile, "liveFace")
        face.next()
        tryVerify(() => face.shown.opacity === 1 && face.shown.frame.title === "Two", 3000)
        compare(face.shown.rot.angle, 0, "no rotation when flipping is off")
        metrics.liveFlip = true
    }
    function test_smallTileShowsBadgeOnly() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("small") })
        LiveTiles.push("test.app", feedJson("test.app", "counter", [{ title: "Inbox", count: 3 }], { badge: 3 }))
        tryVerify(() => find(tile, "liveBadge").visible)
        verify(!tile.live, "small tiles keep their icon")
        compare(find(tile, "liveBadgeText").text, "3")
        verify(find(tile, "tileIcon").visible)
    }
    function test_turnedOff() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide", { liveEnabled: false }) })
        LiveTiles.push("test.app", feedJson("test.app", "text", [{ title: "Inbox" }], { badge: 2 }))
        wait(50)
        verify(!tile.live)
        verify(!find(tile, "liveBadge").visible)
    }
    function test_templatesRender_data() {
        return [
            { tag: "text", templ: "text", frame: { title: "T", text: ["a", "b"] }, visible: "liveTitle" },
            { tag: "counter", templ: "counter", frame: { title: "T", count: 42 }, visible: "liveCount" },
            { tag: "list", templ: "list", frame: { title: "T", text: ["a", "b", "c"] }, visible: "liveTitle" },
            { tag: "glance", templ: "glance", frame: { title: "10:42", text: ["Monday"] }, visible: "liveGlanceValue" },
            { tag: "image without picture", templ: "image", frame: { title: "T" }, visible: "liveTitle" },
        ]
    }
    function test_templatesRender(data) {
        for (const size of ["medium", "wide", "large"]) {
            const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData(size) })
            compare(LiveTiles.push("test.app", feedJson("test.app", data.templ, [data.frame])), "")
            tryVerify(() => tile.live, 1000, size)
            const v = find(find(tile, "liveFrameA"), data.visible)
            verify(v && v.visible, data.visible + " visible at " + size)
            verify(v.width > 0 && v.height > 0)
            LiveTiles.clear("test.app")
        }
        // not live: nothing of the live face is made
        compare(find(createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide") }), "liveCount"), null)
    }
    function test_contentStaysAboveTheName_data() {
        const lines = ["one", "two", "three", "four", "five"]
        const rows = []
        for (const size of ["medium", "wide", "large"])
            for (const templ of ["glance", "text", "list", "counter"])
                rows.push({ tag: templ + " " + size, size: size, templ: templ, frame: { title: "12:16 PM", count: 7, text: lines } })
        return rows
    }
    function test_contentStaysAboveTheName(data) {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData(data.size) })
        LiveTiles.push("test.app", feedJson("test.app", data.templ, [data.frame]))
        tryVerify(() => tile.live)
        wait(30)
        const label = find(tile, "tileLabel")
        const limit = label.mapToItem(tile, 0, 0).y
        const frame = find(tile, "liveFrameA")
        for (const t of texts(frame, [])) {
            if (t.opacity === 0 || t.text === "") continue
            const bottom = t.mapToItem(tile, 0, t.height).y
            verify(bottom <= limit + 1, data.tag + ": \"" + t.text + "\" ends at " + bottom + ", name starts at " + limit)
        }
        LiveTiles.clear("test.app")
    }
    function test_glanceJoinsCaptionsThatDontFit() {
        // little room (your real wide tile fits one caption line): weekday and date share it
        metrics.tileScale = 0.7
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide") })
        LiveTiles.push("test.app", feedJson("test.app", "glance", [{ title: "12:19 PM", text: ["Monday", "November 2, 2026"] }]))
        tryVerify(() => tile.live)
        const frame = find(tile, "liveFrameA")
        const shown = texts(frame, []).filter(t => t.objectName !== "liveGlanceValue").map(t => t.text)
        verify(shown.join(" ").indexOf("Monday") >= 0 && shown.join(" ").indexOf("November 2, 2026") >= 0, shown.join(" | "))
        compare(shown.length, 1, "one line: " + shown.join(" | "))
        compare(shown[0], "Monday · November 2, 2026")
        LiveTiles.clear("test.app")
        metrics.tileScale = 1
    }
    function test_frameIcon_data() {
        return [{ tag: "glance", templ: "glance" }, { tag: "text", templ: "text" }, { tag: "peek text side", templ: "peek" }]
    }
    function test_frameIcon(data) {
        for (const size of ["medium", "wide", "large"]) {
            const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData(size) })
            LiveTiles.push("test.app", feedJson("test.app", data.templ, [{ title: "15°", icon: "weather-few-clouds", text: ["Partly cloudy", "H 17° L 8°"] }]))
            tryVerify(() => tile.live)
            waitForRendering(tile)                         // layouts arrange on the next polish
            const icons = []
            const walk = (it) => { if (it.objectName === "liveIcon" && it.visible) icons.push(it); for (const c of it.children) walk(c) }
            walk(find(tile, "liveFrameA"))
            compare(icons.length, 1, size)
            compare(icons[0].source, "weather-few-clouds")
            verify(icons[0].width >= 16 && icons[0].width <= tile.width / 2, size + " icon " + icons[0].width)
            // nothing overlaps the icon: the texts sit beside or below it
            const ir = icons[0].mapToItem(tile, 0, 0, icons[0].width, icons[0].height)
            for (const t of texts(find(tile, "liveFrameA"), [])) {
                if (!t.text) continue
                const r = t.mapToItem(tile, 0, 0, t.contentWidth, t.height)
                const overlap = r.x < ir.x + ir.width && ir.x < r.x + r.width && r.y < ir.y + ir.height && ir.y < r.y + r.height
                verify(!overlap, size + ": \"" + t.text + "\" overlaps the icon")
            }
            LiveTiles.clear("test.app")
        }
    }
    function test_longTitleWrapsOnMediumTiles() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("medium") })
        LiveTiles.push("test.app", feedJson("test.app", "peek", [{ title: "Tessera Test Track", icon: "media-playback-start", text: ["Haruna"] }]))
        tryVerify(() => tile.live)
        waitForRendering(tile)
        const title = find(find(tile, "liveFrameA"), "liveTitle")
        verify(title.lineCount >= 2, "wraps instead of cutting to a few letters (lines: " + title.lineCount + ")")
        verify(!title.truncated || title.lineCount === 2)
        const limit = find(tile, "tileLabel").mapToItem(tile, 0, 0).y
        verify(title.mapToItem(tile, 0, title.height).y <= limit + 1, "still above the name")
        LiveTiles.clear("test.app")
    }
    FontMetrics { id: titleFm; font.pixelSize: Qt.application.font.pixelSize; font.bold: true }
    function test_titleGetsTwoLinesWhenTheyFit() {
        // a second title line when it fits together with the first detail line (or there are
        // no detail lines); otherwise the detail line wins (test_detailLineBeatsSecondTitleLine)
        let twoLineCases = 0
        for (const scale of [0.7, 0.8, 0.9, 1.0, 1.3]) {
            metrics.tileScale = scale
            for (const lines of [[], ["Paused in Haruna"]]) {
                const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("medium") })
                LiveTiles.push("test.app", feedJson("test.app", "peek", [{ title: "Tessera Test Track", icon: "media-playback-start", text: lines }]))
                tryVerify(() => tile.live)
                waitForRendering(tile)
                const frame = find(tile, "liveFrameA")
                const title = find(frame, "liveTitle")
                const oneLine = title.height / title.lineCount
                const need = 2 * oneLine + (lines.length ? frame.lineH : 0)
                const tag = "scale " + scale + ", " + lines.length + " detail line(s): " + frame.avail + " px"
                if (frame.avail >= need) {
                    compare(title.lineCount, 2, tag + " fits two title lines")
                    ++twoLineCases
                } else {
                    compare(title.lineCount, 1, tag + " doesn't")
                }
                const limit = find(tile, "tileLabel").mapToItem(tile, 0, 0).y
                verify(title.mapToItem(tile, 0, title.height).y <= limit + 1, tag + ": title stays above the name")
                LiveTiles.clear("test.app")
            }
        }
        metrics.tileScale = 1
        verify(twoLineCases >= 2, "the sweep covered the two-line case")
    }
    TextMetrics { id: wordTm; font.bold: true }
    function test_iconNeverForcesAMidWordBreak() {
        for (const scale of [0.7, 0.8, 0.9, 1.0, 1.3]) {
            metrics.tileScale = scale
            for (const title of ["Tessera Test Track", "Hi there", "Supercalifragilistic"]) {
                const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("medium") })
                LiveTiles.push("test.app", feedJson("test.app", "peek", [{ title: title, icon: "media-playback-start", text: ["x"] }]))
                tryVerify(() => tile.live)
                waitForRendering(tile)
                const frame = find(tile, "liveFrameA")
                const t = find(frame, "liveTitle")
                const icons = []
                const walk = (it) => { if (it.objectName === "liveIcon" && it.visible) icons.push(it); for (const c of it.children) walk(c) }
                walk(frame)
                wordTm.font = t.font
                wordTm.text = title.split(" ")[0]
                if (icons.length > 0)
                    verify(wordTm.advanceWidth <= t.width + 0.5, "scale " + scale + " \"" + title + "\": the first word (" + wordTm.advanceWidth
                           + " px) must fit beside the icon (" + t.width + " px) or the icon goes")
                LiveTiles.clear("test.app")
            }
        }
        metrics.tileScale = 1
    }
    function test_detailLineBeatsSecondTitleLine() {
        // your calendar tile (wide, 80%): the time must show; the title gives up its second line
        metrics.tileScale = 0.8
        for (const size of ["medium", "wide"]) {
            const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData(size) })
            LiveTiles.push("test.app", feedJson("test.app", "text", [{ title: "Tessera test: a rather long review title", icon: "view-calendar",
                                                                      text: ["Today, 7:11 PM – 8:11 PM", "Room 4"] }]))
            tryVerify(() => tile.live)
            waitForRendering(tile)
            const shown = texts(find(tile, "liveFrameA"), []).map(t => t.text)
            verify(shown.indexOf("Today, 7:11 PM – 8:11 PM") >= 0, size + ": the first detail line is shown: " + shown.join(" | "))
            LiveTiles.clear("test.app")
        }
        metrics.tileScale = 1
    }
    function test_clockIsALiveTile() {
        const tile = createTemporaryObject(tileComp, test, { metrics: metrics, tileData: tileData("wide", { type: "live", key: "", feed: "tessera.clock", name: "Clock", iconName: "clock" }) })
        tryVerify(() => tile.live)
        const value = find(tile, "liveGlanceValue")
        verify(value.visible)
        verify(/\d/.test(value.text), "shows the time: " + value.text)
    }
}
