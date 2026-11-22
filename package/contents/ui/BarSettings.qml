// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// A bounded, stable-ID configuration document, shared by the settings page and bars.
// Rows are actions (fixed ids) or spacers ("gap-N": a fixed gap, "stretch-N": takes the
// free space). Return new JSON for edits: callers own persistence; reading never rewrites config.
QtObject {
    property string layoutJson: ""
    // "menu" is the All apps / expand button: movable like the rest, but never hidden
    readonly property var ids: ["menu", "user", "places", "documents", "pictures", "settings", "power",
                                "downloads", "music", "videos", "home", "network", "filemanager", "fullscreen"]
    // added later: offered, but hidden until turned on (nobody's bar changes by itself)
    readonly property var optionalIds: ["downloads", "music", "videos", "home", "network", "filemanager"]
    readonly property int maxSpacers: 20
    // your own folders ("folder-N" with an address and a name)
    readonly property int maxFolders: 20
    readonly property int maxLabel: 60
    readonly property int maxUrl: 2048
    function isFolder(id) { return /^folder-\d{1,6}$/.test(String(id)) }
    // a folder address: a URL with a scheme Tessera opens folders with
    function validUrl(url) {
        const u = String(url || "")
        if (u.length === 0 || u.length > maxUrl) return false
        const m = /^([a-z][a-z0-9+.-]*):\/\/[^\s]*$/i.exec(u)
        return !!m && ["file", "smb", "sftp", "fish", "ftp", "ftps", "webdav", "webdavs", "nfs", "mtp", "remote", "trash", "recentlyused"].indexOf(m[1].toLowerCase()) >= 0
    }
    // the last part of the address, for a folder with no name of its own
    function defaultLabel(url) {
        const parts = String(url).replace(/\/+$/, "").split("/")
        let last = parts[parts.length - 1] || String(url)
        try { last = decodeURIComponent(last) } catch (_) {}
        return last
    }
    function cleanLabel(label, url) {
        const l = String(label || "").replace(/[\u0000-\u001f\u007f]/g, "").trim()
        return (l || defaultLabel(url)).slice(0, maxLabel)
    }
    readonly property var rows: normalized(layoutJson)
    function kindOf(id) {
        if (ids.indexOf(id) >= 0 || isFolder(id)) return "action"
        const m = /^(gap|stretch)-(\d{1,6})$/.exec(String(id))
        return m ? m[1] : ""
    }
    // "corner": the square where a side and a bottom bar meet; it holds one action
    function placementOf(row, kind) {
        const p = row ? row.placement : ""
        if (p === "corner") return kind === "action" ? "corner" : "bottom"
        return p === "bottom" ? "bottom" : "side"
    }
    function normalized(json) {
        let input = []
        try { input = JSON.parse(json) } catch (_) {}
        if (!Array.isArray(input)) input = []
        const out = [], seen = {}
        let spacers = 0, folders = 0, cornerTaken = false
        for (const row of input.slice(0, 100)) {
            const kind = row ? kindOf(row.id) : ""
            if (!kind || seen[row.id]) continue
            if (kind !== "action" && spacers >= maxSpacers) continue
            if (kind !== "action") ++spacers
            const folder = isFolder(row.id)
            if (folder && (folders >= maxFolders || !validUrl(row.url))) continue
            if (folder) ++folders
            seen[row.id] = true
            let placement = placementOf(row, kind)
            if (placement === "corner") {
                if (cornerTaken) placement = "bottom"
                cornerTaken = true
            }
            const r = {id: row.id, kind: kind, visible: row.id === "menu" || row.visible !== false, placement: placement}
            if (folder) { r.url = String(row.url); r.label = cleanLabel(row.label, row.url) }
            out.push(r)
        }
        // layouts saved before the menu button could move: it goes first, where it always was
        if (!seen.menu) out.unshift({id: "menu", kind: "action", visible: true, placement: "side"})
        for (const id of ids) if (!seen[id] && id !== "menu") out.push({id: id, kind: "action", visible: optionalIds.indexOf(id) < 0, placement: "side"})
        return out
    }
    function updated(id, key, value) {
        const next = normalized(layoutJson)
        const row = next.find(r => r.id === id)
        if (row && key === "visible") row.visible = id === "menu" || value === true
        if (row && key === "placement") {
            row.placement = placementOf({placement: value}, row.kind)
            if (row.placement === "corner") for (const r of next) if (r !== row && r.placement === "corner") r.placement = "bottom"
        }
        return JSON.stringify(next)
    }
    function moved(id, before, placement) {
        const next = normalized(layoutJson)
        const index = next.findIndex(r => r.id === id)
        if (index < 0 || id === before) return JSON.stringify(next)
        const row = next.splice(index, 1)[0]
        if (placement === "side" || placement === "bottom") row.placement = placement
        if (placement === "corner" && row.kind === "action") {
            row.placement = "corner"
            for (const r of next) if (r.placement === "corner") r.placement = "bottom"   // the one there makes room
        }
        const target = next.findIndex(r => r.id === before)
        next.splice(target < 0 ? next.length : target, 0, row)
        return JSON.stringify(next)
    }
    function shifted(id, delta) {
        const i = rows.findIndex(r => r.id === id)
        if (i < 0 || i + delta < 0 || i + delta >= rows.length) return JSON.stringify(rows)
        return moved(id, delta < 0 ? rows[i - 1].id : (i + 2 < rows.length ? rows[i + 2].id : ""), "")
    }
    // a new gap or stretchy spacer before `before` ("" = at the end)
    function withSpacer(kind, placement, before) {
        const next = normalized(layoutJson)
        if ((kind !== "gap" && kind !== "stretch") || next.filter(r => r.kind !== "action").length >= maxSpacers)
            return JSON.stringify(next)
        let n = 1
        while (next.some(r => r.id === kind + "-" + n)) ++n
        const row = {id: kind + "-" + n, kind: kind, visible: true, placement: placement === "bottom" ? "bottom" : "side"}
        const target = next.findIndex(r => r.id === before)
        next.splice(target < 0 ? next.length : target, 0, row)
        return JSON.stringify(next)
    }
    // one of your folders, before `before` ("" = at the end)
    function withFolder(url, label, placement, before) {
        const next = normalized(layoutJson)
        if (!validUrl(url) || next.filter(r => isFolder(r.id)).length >= maxFolders) return JSON.stringify(next)
        let n = 1
        while (next.some(r => r.id === "folder-" + n)) ++n
        const row = {id: "folder-" + n, kind: "action", visible: true, placement: placement === "bottom" ? "bottom" : "side",
                     url: String(url), label: cleanLabel(label, url)}
        const target = next.findIndex(r => r.id === before)
        next.splice(target < 0 ? next.length : target, 0, row)
        return JSON.stringify(next)
    }
    // spacers and your folders can be removed; the built-in actions only hidden
    function removed(id) {
        const next = normalized(layoutJson)
        const i = next.findIndex(r => r.id === id && (r.kind !== "action" || isFolder(r.id)))
        if (i >= 0) next.splice(i, 1)
        return JSON.stringify(next)
    }
}
