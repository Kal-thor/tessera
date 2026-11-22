import QtQuick
import QtTest
import "../../package/contents/ui" as UI

// Layouts per Activity: switching Activity switches layoutId; off = nothing happens.
TestCase {
    id: test
    name: "ActivityLayoutChooser"
    QtObject {
        id: cfg
        property bool layoutPerActivity: false
        property var activityLayouts: []
        property string layoutId: "mine"
    }
    QtObject {
        id: source
        property string currentActivity: "act-a"
        property int calls: 0
        // a tiny stand-in for core ActivityLayouts::choose
        function choose(map, current) {
            calls++
            const m = Array.from(map)
            const hit = m.find(e => e.split("=")[0] === currentActivity)
            if (hit) return { layoutId: hit.split("=")[1], map: m, created: false }
            if (m.length === 0) return { layoutId: current, map: [currentActivity + "=" + current], created: false }
            return { layoutId: "new-" + currentActivity, map: m.concat([currentActivity + "=new-" + currentActivity]), created: true }
        }
    }
    UI.ActivityLayoutChooser { id: chooser; config: cfg; source: source }

    function test_switching() {
        compare(source.calls, 0, "off: not even asked")
        source.currentActivity = "act-b"
        compare(cfg.layoutId, "mine")
        source.currentActivity = "act-a"
        cfg.layoutPerActivity = true
        compare(Array.from(cfg.activityLayouts), ["act-a=mine"], "turning it on keeps this Activity's tiles")
        compare(cfg.layoutId, "mine")
        source.currentActivity = "act-b"
        compare(cfg.layoutId, "new-act-b", "another Activity: its own (new) tiles")
        source.currentActivity = "act-a"
        compare(cfg.layoutId, "mine", "and back")
        cfg.layoutPerActivity = false
        source.currentActivity = "act-b"
        compare(cfg.layoutId, "mine", "off: stays on what was shown")
        source.currentActivity = ""
    }
}
