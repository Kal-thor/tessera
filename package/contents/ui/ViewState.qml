// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// What the launcher shows (tiles, the app list, the Places panel) and how the side bar's
// All apps / menu and Places buttons switch between them.
QtObject {
    property bool listHiddenMode: false   // "App list starts hidden": tiles until All apps
    property bool listShares: false       // ...and then opens beside the tiles, not over them
    property bool placesShares: false     // Places opens beside the tiles, not over them
    property bool searching: false
    property bool allAppsShown: false
    property bool appListCollapsed: false
    property bool placesShown: false
    readonly property bool listVisible: (listHiddenMode ? allAppsShown : !appListCollapsed) || searching
    // the menu button shows as active only when the list is what you see
    readonly property bool appListShown: listVisible && !placesShown

    // Each of these is worked out from the inputs directly (not from one another): a binding
    // that reads another can see its old value for a moment, which showed as the tiles
    // hiding for a frame when the list opened beside them.
    function listBeside() {
        return !placesShown && (searching || (listHiddenMode ? allAppsShown : !appListCollapsed))
            && (!listHiddenMode || (listShares && allAppsShown))
    }
    // What the column beside the tiles holds: "list", "places" or "" (none)
    readonly property string column: placesShown && placesShares ? "places" : listBeside() ? "list" : ""
    // the list or Places over the whole tile area instead
    readonly property bool listCovers: !placesShown && listHiddenMode && (allAppsShown || searching) && !(listShares && allAppsShown)
    readonly property bool placesCovers: placesShown && !placesShares
    readonly property bool tilesHidden: placesShown ? !placesShares
        : listHiddenMode && (allAppsShown || searching) && !(listShares && allAppsShown)
    // the menu is wider by the column (always, with an always-shown list: its width stays put)
    readonly property bool columnTakesRoom: !listHiddenMode || (placesShown ? placesShares : (listShares && allAppsShown))

    function toggleAppList() {
        if (placesShown) {
            // from Places, All apps always means "show me the apps"
            placesShown = false
            allAppsShown = true
            appListCollapsed = false
            return
        }
        if (listHiddenMode) allAppsShown = !allAppsShown
        else appListCollapsed = !appListCollapsed
    }
    function togglePlaces() {
        placesShown = !placesShown
        // Places replaces a hidden-by-default list: closing it goes back to the tiles
        if (placesShown && listHiddenMode) allAppsShown = false
    }
    function reset() { allAppsShown = false; appListCollapsed = false; placesShown = false }
}
