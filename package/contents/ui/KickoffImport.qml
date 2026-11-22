// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// Import Kickoff's favourites as a new "Favourites" group (Kickoff's order, small tiles,
// ones already pinned skipped). Undoable like any layout change; Kickoff is left as it is.
QtObject {
    property var reader: null      // KickoffFavoritesReader
    property var tileModel: null

    // { ok, text }
    function run() {
        if (!tileModel || tileModel.readOnly)
            return { ok: false, text: i18nc("@info", "The tiles can't be changed right now.") }
        const found = reader.read()
        const items = found.items || []
        if (items.length === 0)
            return { ok: false, text: i18nc("@info", "Kickoff has no favourites to import.") }
        const r = tileModel.addFavoritesGroup(i18nc("@title group of imported Kickoff favourites", "Favourites"), items)
        if (r.added === 0)
            return { ok: true, text: i18nc("@info", "Your Kickoff favourites are all pinned already.") }
        let text = i18ncp("@info", "Added %1 Kickoff favourite in a new group, “%2”.", "Added %1 Kickoff favourites in a new group, “%2”.",
                          r.added, i18nc("@title group of imported Kickoff favourites", "Favourites"))
        if (r.alreadyPinned > 0)
            text += " " + i18ncp("@info", "%1 was already pinned.", "%1 were already pinned.", r.alreadyPinned)
        if (found.notInstalled > 0)
            text += " " + i18ncp("@info", "%1 isn't installed any more.", "%1 aren't installed any more.", found.notInstalled)
        text += " " + i18nc("@info", "Ctrl+Z undoes it.")
        return { ok: true, text: text }
    }
}
