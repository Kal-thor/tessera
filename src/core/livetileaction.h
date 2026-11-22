// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <functional>
#include <QString>

namespace Tessera {

// What clicking a built-in live tile opens.
struct LiveTileTarget {
    enum Kind { None, App, Install, Player };
    Kind kind = None;
    QString id;   // App: a menu id; Install: an appstream:// URL
};

// clock → a clock app with alarms, weather → a weather app, calendar → a calendar app:
// the first installed one, else the app's page in the software centre. media → the player.
// Other feeds (pushed by scripts) open nothing.
LiveTileTarget liveTileTarget(const QString &feed, const std::function<bool(const QString &)> &installed);

// The providers' RaisePlayer reply: "raised", "none" or "launch:<desktop entry>".
// Returns the menu id to launch ("" = nothing to do). The entry is checked: no paths.
QString playerLaunchId(const QString &reply);
}
