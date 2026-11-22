// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import Tessera.Native

// "Meta key: Opens Tessera" (Settings → General): moves Meta from Plasma's launcher action to
// this widget's own shortcut (MetaKey). Loaded separately: needs the native module.
Item {
    id: meta
    function apply() {
        if (MetaKey.opensTessera(Plasmoid) !== Plasmoid.configuration.metaKeyOpens)
            MetaKey.setOpensTessera(Plasmoid, Plasmoid.configuration.metaKeyOpens)
    }
    Component.onCompleted: if (Plasmoid.configuration.metaKeyOpens) apply()
    Connections {
        target: Plasmoid.configuration
        function onMetaKeyOpensChanged() { meta.apply() }
    }
}
