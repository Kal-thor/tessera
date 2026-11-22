// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QStringList>

namespace Tessera::RecentAgents {
// The activity-stats "agents" that mean this app opened a file: the desktop id without
// ".desktop" (what Kickoff matches), the short name after the last dot (older KDE apps
// report "gwenview" for org.kde.gwenview), and the program's absolute path (some report that).
QStringList agentsFor(const QString &storageId, const QString &program);
}
