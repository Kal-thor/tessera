// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QStringList>
#include <functional>

namespace Tessera::ActivityLayouts {
inline constexpr int MaxActivities = 64;

struct Choice {
    QString layoutId;   // the layout to show in this Activity
    QStringList map;    // "activityId=layoutId", cleaned
    bool created = false;   // layoutId is new: start it empty
};

// Layouts per Activity. The first Activity seen keeps the tiles shown now; another one gets
// a new layout (newId()) the first time; a known one gets its own back. Damaged entries are
// dropped; an unusable activity id changes nothing.
Choice choose(const QStringList &map, const QString &activity, const QString &currentLayoutId,
              const std::function<QString()> &newId);
}
