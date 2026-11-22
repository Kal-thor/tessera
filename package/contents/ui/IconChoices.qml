// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

// The panel button's icon. To add a built-in icon: put NAME.svg and NAME-symbolic.svg in
// contents/icons/ and add one line below. "custom" is the user's own: a theme icon name
// or a picture file (validated here; anything unusable falls back to the default).
QtObject {
    readonly property var builtins: [
        { id: "flip", name: i18nc("@item:inlistbox panel icon", "Flipping tile"),
          colour: Qt.resolvedUrl("../icons/tessera-flip.svg"), symbolic: Qt.resolvedUrl("../icons/tessera-flip-symbolic.svg"), flip: true, lines: true },
        { id: "flip-plain", name: i18nc("@item:inlistbox panel icon", "Flipping tile (plain)"),
          colour: Qt.resolvedUrl("../icons/tessera-flip.svg"), symbolic: Qt.resolvedUrl("../icons/tessera-flip-symbolic.svg"), flip: true, lines: false },
        { id: "stone", name: i18nc("@item:inlistbox panel icon", "Tessera stone"),
          colour: Qt.resolvedUrl("../icons/tessera-stone.svg"), symbolic: Qt.resolvedUrl("../icons/tessera-stone-symbolic.svg") }
    ]
    // the flipping tile's colours: presets (add one line for more), or "custom" = "#back,#front"
    // the theme's colours (the panel button passes its own); "theme" follows them live
    property color accent: Kirigami.Theme.highlightColor
    property color text: Kirigami.Theme.textColor
    property color base: Kirigami.Theme.backgroundColor
    readonly property string themeBack: hex(Qt.tint(base, Qt.alpha(text, 0.55)))
    readonly property string themeFront: hex(accent)
    readonly property var palettes: [
        { id: "graphite", name: i18nc("@item:inlistbox icon colours", "Graphite & blue"), back: "#5d6d7e", front: "#3daee9" },
        { id: "theme", name: i18nc("@item:inlistbox icon colours", "Theme colours (accent)"), back: themeBack, front: themeFront },
        { id: "breeze", name: i18nc("@item:inlistbox icon colours", "Breeze blue"), back: "#3daee9", front: "#1e5b8f" },
        { id: "violet", name: i18nc("@item:inlistbox icon colours", "Violet & blue"), back: "#8e6ad8", front: "#3daee9" },
        { id: "sunset", name: i18nc("@item:inlistbox icon colours", "Sunset"), back: "#f67400", front: "#da4453" }
    ]
    // [back, front] for a preset or valid custom colours, else the default preset's
    function flipColours(palette, custom) {
        if (palette === "custom") {
            const m = /^(#[0-9a-fA-F]{6}),(#[0-9a-fA-F]{6})$/.exec(String(custom || ""))
            if (m) return [m[1], m[2]]
        }
        const p = palettes.find(q => q.id === palette) || palettes[0]
        return [p.back, p.front]
    }
    function hex(c) {
        const h = (v) => ("0" + Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)).slice(-2)
        return "#" + h(c.r) + h(c.g) + h(c.b)
    }
    // the colour icon, drawn from the template with these colours (validated hex only)
    function flipSource(palette, custom, plain) {
        const [back, front] = flipColours(palette, custom)
        const back2 = hex(Qt.darker(back, 1.35)), front2 = hex(Qt.darker(front, 1.35))
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
            + '<defs><linearGradient id="b" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + back + '"/><stop offset="1" stop-color="' + back2 + '"/></linearGradient>'
            + '<linearGradient id="f" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="' + front + '"/><stop offset="1" stop-color="' + front2 + '"/></linearGradient></defs>'
            + '<rect x="4" y="10" width="26" height="30" rx="5" fill="url(#b)"/>'
            + (plain ? '' : '<rect x="9" y="27" width="10" height="2.4" rx="1.2" fill="#fff" opacity=".9"/><rect x="9" y="31.5" width="15" height="2.4" rx="1.2" fill="#fff" opacity=".6"/>')
            + '<path d="M27 6 L43 11 Q45 11.6 45 14 L45 36 Q45 38.4 43 39 L27 44 Q25 44.6 25 42 L25 8 Q25 5.4 27 6Z" fill="url(#f)"/>'
            + '<path d="M27 6 L43 11 Q45 11.6 45 14 L45 20 L25 16 L25 8 Q25 5.4 27 6Z" fill="#fff" opacity=".15"/></svg>'
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg)
    }
    // a theme icon name, or a local picture as a file:// URL; "" if unusable
    function customSource(value) {
        const v = String(value || "").trim()
        if (v === "" || v.length > 4096) return ""
        if (/^file:\/\/\//.test(v)) return v.indexOf("/../") < 0 ? v : ""
        if (v.charAt(0) === "/") return v.indexOf("/../") < 0 ? "file://" + v : ""
        return /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/.test(v) ? v : ""
    }
    function builtin(id) { return builtins.find(b => b.id === id) || builtins[0] }
    function source(choice, custom, symbolic, palette, colours) {
        if (choice === "custom") {
            const c = customSource(custom)
            if (c !== "") return c
        }
        const b = builtin(choice)
        if (symbolic) return String(b.symbolic)
        if (b.flip) return flipSource(palette || "", colours || "", !b.lines)
        return String(b.colour)
    }
    // one-colour built-ins are drawn in the panel's text colour
    function isMask(choice, symbolic) { return symbolic && choice !== "custom" }
}
