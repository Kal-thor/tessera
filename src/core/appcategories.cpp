// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "appcategories.h"

#include <QCollator>
#include <QSet>

using namespace Qt::StringLiterals;

namespace Tessera {

QList<AppCategory> appCategories(const QList<MenuGroup> &groups, const QStringList &listed, const QString &lostName)
{
    QHash<QString, int> order;
    for (int i = 0; i < listed.size(); ++i) order.insert(listed[i], i);
    QList<AppCategory> out;
    QSet<QString> placed;
    QSet<QString> ids;
    for (const MenuGroup &g : groups) {
        if (g.id.isEmpty() || ids.contains(g.id) || g.name.trimmed().isEmpty()) continue;
        QList<int> rows;
        for (const QString &app : g.apps) {
            const auto it = order.constFind(app);
            if (it != order.cend() && !rows.contains(*it)) rows << *it;
        }
        if (rows.isEmpty()) continue;
        std::sort(rows.begin(), rows.end());
        AppCategory c{g.id, g.name.trimmed().left(80), g.icon, {}};
        for (int r : rows) {
            c.apps << listed[r];
            placed.insert(listed[r]);
        }
        ids.insert(g.id);
        out << c;
    }
    QCollator coll;
    coll.setCaseSensitivity(Qt::CaseInsensitive);
    std::stable_sort(out.begin(), out.end(), [&](const AppCategory &a, const AppCategory &b) { return coll.compare(a.name, b.name) < 0; });
    QStringList unplaced;
    for (const QString &app : listed)
        if (!placed.contains(app)) unplaced << app;
    // the system's own Lost & Found (if any) takes them, and goes last like ours would
    const auto existing = std::find_if(out.begin(), out.end(), [&](const AppCategory &a) { return a.name == lostName; });
    if (existing != out.end()) {
        AppCategory lost = *existing;
        out.erase(existing);
        QSet<QString> in(lost.apps.cbegin(), lost.apps.cend());
        for (const QString &app : unplaced) in.insert(app);
        lost.apps.clear();
        for (const QString &app : listed)
            if (in.contains(app)) lost.apps << app;
        out << lost;
    } else if (!unplaced.isEmpty()) {
        out << AppCategory{u"lost"_s, lostName, u"applications-other"_s, unplaced};
    }
    return out;
}
}
