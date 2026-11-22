// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// Full-screen mode (Settings → General, or the side bar's Full screen button): whether the
// full-screen window is open. Stands in for the applet (`expanded`, `menuDragActive`) for the
// menu content shown in that window.
QtObject {
    id: fs
    property bool enabled: false
    property bool expanded: false
    property bool menuDragActive: false
    // when the window lost the focus and closed (a press on the panel button does that just
    // before its click, which must then not open it again)
    property real closedAt: 0
    property var now: () => Date.now()
    signal switchModeRequested()

    function toggle() {
        if (!enabled) return
        if (expanded) { expanded = false; return }
        if (now() - closedAt < 500) return
        expanded = true
    }
    function windowDeactivated() {
        if (!expanded) return
        expanded = false
        closedAt = now()
    }
    // the side bar's switch (called by the menu content, like on the applet)
    function switchMode() { switchModeRequested() }
    onEnabledChanged: if (!enabled) expanded = false
}
