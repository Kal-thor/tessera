// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.ksvg as KSvg
// importing PlasmaCore makes KSvg use the current Plasma theme
import org.kde.plasma.core as PlasmaCore

// Settings → Appearance → Buttons and rows: "Theme highlight". Controls get no theme frame of
// their own (Plasma has every themed item re-read its theme each time the menu opens, so
// one frame per control slows opening). Instead, a few frames drawn with the theme's own
// artwork move to whatever is hovered or selected: one for the hover, one per selected
// control (pooled). HighlightOverlay reports to this; the menu offers it as `sharedHighlights`.
//
// Rows use the theme's list highlight (widgets/viewitem, as Kickoff); buttons use its flat
// button artwork (widgets/button toolbutton-*).
Item {
    id: root
    visible: false     // only a holder for frames that aren't on a control

    property Item hoverTarget: null
    property string hoverKind: "row"
    property Item hoverFrame: null
    property var strong: []     // [{ control, frame }]
    property var pool: []       // released selection frames, reused

    function frameCount() { return (hoverFrame ? 1 : 0) + strong.length + pool.length }
    function strongCount() { return strong.length }
    function strongFrameFor(control) {
        const e = strong.find(s => s.control === control)
        return e ? e.frame : null
    }

    function setHover(control, kind, on) {
        if (on) {
            if (!hoverFrame) hoverFrame = frameComp.createObject(root, { isHover: true })
            hoverKind = kind
            hoverTarget = control
        } else if (hoverTarget === control) {
            hoverTarget = null
        }
    }
    function setStrong(control, kind, on) {
        const i = strong.findIndex(s => s.control === control)
        if (on && i < 0) {
            const frame = pool.length ? pool.pop() : frameComp.createObject(root)
            frame.kind = kind
            frame.target = control
            strong = strong.concat([{ control: control, frame: frame }])
        } else if (!on && i >= 0) {
            const frame = strong[i].frame
            frame.target = null
            pool.push(frame)
            strong = strong.filter((s, j) => j !== i)
        }
    }

    Component {
        id: frameComp
        KSvg.FrameSvgItem {
            property Item target: null
            property string kind: "row"
            property bool isHover: false
            readonly property Item shownOn: isHover ? root.hoverTarget : target
            readonly property string shownKind: isHover ? root.hoverKind : kind
            // a selected control that's also hovered: its selection frame shows both
            readonly property bool alsoHovered: !isHover && target !== null && root.hoverTarget === target
            parent: shownOn || root
            anchors.fill: parent
            z: -1
            visible: shownOn !== null && (!isHover || !root.strong.some(s => s.control === root.hoverTarget))
            imagePath: shownKind === "button" ? "widgets/button" : "widgets/viewitem"
            prefix: shownKind === "button"
                    ? (isHover ? ["toolbutton-hover", "normal"] : ["toolbutton-pressed", "pressed"])
                    : (isHover ? "hover" : alsoHovered ? "selected+hover" : "selected")
        }
    }
}
