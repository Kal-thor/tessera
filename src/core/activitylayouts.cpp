// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "activitylayouts.h"

#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace Tessera::ActivityLayouts {

static bool validId(const QString &id)
{
    static const QRegularExpression re(u"^[A-Za-z0-9-]{1,64}$"_s);
    return re.match(id).hasMatch();
}

Choice choose(const QStringList &map, const QString &activity, const QString &currentLayoutId,
              const std::function<QString()> &newId)
{
    Choice c;
    QString found;
    for (const QString &entry : map) {
        const int eq = entry.indexOf(u'=');
        if (eq <= 0) continue;
        const QString a = entry.left(eq), id = entry.mid(eq + 1);
        if (!validId(a) || !validId(id) || c.map.size() >= MaxActivities) continue;
        c.map << entry;
        if (a == activity) found = id;
    }
    c.layoutId = currentLayoutId;
    if (!validId(activity)) return c;
    if (!found.isEmpty()) {
        c.layoutId = found;
    } else if (c.map.isEmpty()) {
        if (validId(currentLayoutId)) c.map << activity + u'=' + currentLayoutId;
    } else if (c.map.size() < MaxActivities) {
        const QString id = newId();
        if (validId(id)) {
            c.layoutId = id;
            c.created = true;
            c.map << activity + u'=' + id;
        }
    }
    return c;
}
}
