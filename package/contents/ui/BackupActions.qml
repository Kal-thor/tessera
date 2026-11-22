// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// Back up (layout + settings), restore, and start over with the starter layout.
// Restore and start over first save a safety copy of the current state.
QtObject {
    id: actions
    property var config: null      // Plasmoid.configuration
    property var tileModel: null
    property var file: null        // BackupFile
    property var saved: null       // SavedLayouts
    property string lastError: ""
    // belongs to this widget (names its layout file), never carried over
    readonly property var notCarried: ["layoutId", "activityLayouts"]

    // Plasma's configuration map also lists "<key>Default" for every key: not settings
    function isSetting(k, known) {
        if (notCarried.indexOf(k) >= 0) return false
        return !(k.endsWith("Default") && known.indexOf(k.slice(0, -7)) >= 0)
    }
    function kindOf(v) {
        if (Array.isArray(v)) return "list"
        return typeof v
    }
    function collectSettings() {
        const out = {}
        const known = config.keys()
        for (const k of known) {
            if (!isSetting(k, known)) continue
            const v = config[k]
            const kind = kindOf(v)
            if (kind === "string" || kind === "number" || kind === "boolean") out[k] = v
            else if (kind === "list") out[k] = Array.from(v).map(String)
        }
        return out
    }
    // Only keys this version knows, with the same kind of value; the rest is skipped.
    function applySettings(settings) {
        const known = config.keys()
        let applied = 0
        const skipped = []
        for (const k in settings) {
            const v = settings[k]
            if (!isSetting(k, known) || known.indexOf(k) < 0 || kindOf(v) !== kindOf(config[k])) {
                skipped.push(k)
                continue
            }
            config[k] = kindOf(v) === "list" ? v.map(String) : v
            ++applied
        }
        return { applied: applied, skipped: skipped }
    }
    function exportTo(url) {
        lastError = file.write(url, tileModel.layoutJson(), collectSettings())
        return lastError === ""
    }
    function safetyCopy() {
        lastError = file.writeSafetyCopy(tileModel.layoutJson(), collectSettings())
        return lastError === ""
    }
    function restoreFrom(url) {
        const r = file.read(url)
        if (!r.ok) { lastError = r.error; return false }
        if (!safetyCopy()) return false
        if (!tileModel.replaceLayout(r.layout)) {
            lastError = i18nc("@info", "The layout couldn't be replaced right now. Nothing was changed.")
            return false
        }
        applySettings(r.settings)
        lastError = ""
        return true
    }
    function startOver() {
        if (!safetyCopy()) return false
        if (!tileModel.resetToStarter()) {
            lastError = i18nc("@info", "The layout couldn't be replaced right now. Nothing was changed.")
            return false
        }
        lastError = ""
        return true
    }
    // Saved layouts: tiles only, or tiles and these settings
    function saveNamed(name, withSettings) {
        lastError = saved.save(name, tileModel.layoutJson(), withSettings ? collectSettings() : ({}))
        return lastError === ""
    }
    // Ctrl+Z undoes the tiles; settings can't be undone, so a safety copy first
    function loadSaved(id) {
        const r = saved.read(id)
        if (!r.ok) { lastError = r.error; return false }
        if (!safetyCopy()) return false
        if (!tileModel.replaceLayout(r.layout)) {
            lastError = i18nc("@info", "The layout couldn't be replaced right now. Nothing was changed.")
            return false
        }
        applySettings(r.settings)
        lastError = ""
        return true
    }
}
