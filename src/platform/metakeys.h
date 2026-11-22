// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QKeySequence>
#include <QList>

namespace Tessera {

// "Meta key: Opens Tessera". Plasma gives the Meta key to its "Activate Application Launcher"
// action, which opens the first launcher it created. Turning the option on moves Meta from that
// action to Tessera's own widget shortcut; turning it off gives it back. The rest of the
// action's keys (Alt+F1) stay.
QKeySequence metaKey();
QList<QKeySequence> withoutMeta(const QList<QKeySequence> &keys);
QList<QKeySequence> withMeta(const QList<QKeySequence> &keys);   // Meta first, as Plasma has it

}
