// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import Tessera.Native

// Native part of the panel button's drop target (loaded only when the module exists).
TileModel {
    layoutId: Plasmoid.configuration.layoutId
    // takes "Pin to Tessera" before the menu was ever opened (opening it takes over)
    // "Pin to Start" / "Pin to Tessera" in Dolphin and on the desktop
    readonly property string pinLabel: Plasmoid.configuration.pinLabel === "tessera" ? "tessera" : "start"
    onPinLabelChanged: Launcher.setPinMenuLabel(pinLabel)
    Component.onCompleted: {
        markActive()
        Launcher.setPinMenuLabel(pinLabel)
    }
}
