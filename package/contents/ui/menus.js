// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
.pragma library
.import Tessera.Native 1.0 as Native

// Tessera takes clicks only where it draws (the rest of its window lets them through). A menu
// can go past that edge, so while one is open the whole window takes clicks.
function track(menu) {
    Native.PopupInput.setMenuOpen(menu, menu.parent, menu.visible)
}
