// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18nc("@title", "General")
        icon: "preferences-desktop-plasma"
        source: "ConfigGeneral.qml"
    }
    ConfigCategory {
        name: i18nc("@title", "Appearance")
        icon: "preferences-desktop-color"
        source: "ConfigAppearance.qml"
    }
    ConfigCategory {
        name: i18nc("@title", "Layout and typography")
        icon: "preferences-desktop-font"
        source: "ConfigLayout.qml"
    }
    ConfigCategory {
        name: i18nc("@title", "Tiles")
        icon: "view-grid-symbolic"
        source: "ConfigTiles.qml"
    }
    ConfigCategory {
        name: i18nc("@title", "Saved layouts")
        icon: "view-list-icons"
        source: "ConfigSavedLayouts.qml"
    }
    ConfigCategory {
        name: i18nc("@title", "Backup")
        icon: "document-save-all"
        source: "ConfigBackup.qml"
    }
}
