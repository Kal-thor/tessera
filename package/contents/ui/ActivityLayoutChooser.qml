// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import Tessera.Native

// Layouts per Activity (Settings → General, off by default). layoutId stays "the tiles shown
// now", so the menu, the panel button's drop target, Backup and Saved layouts all follow.
Item {
    id: chooser
    property var config: Plasmoid.configuration
    property var source: ActivityLayoutSource
    readonly property bool enabled: !!config && config.layoutPerActivity
    readonly property string activity: source ? source.currentActivity : ""

    function update() {
        if (!enabled || activity === "" || !config.layoutId) return
        const r = source.choose(config.activityLayouts || [], config.layoutId)
        if (JSON.stringify(Array.from(r.map)) !== JSON.stringify(Array.from(config.activityLayouts || [])))
            config.activityLayouts = Array.from(r.map)
        if (r.layoutId && r.layoutId !== config.layoutId) config.layoutId = r.layoutId
    }
    onEnabledChanged: update()
    onActivityChanged: update()
    Component.onCompleted: update()
}
