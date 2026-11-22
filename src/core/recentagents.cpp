// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "recentagents.h"

#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace Tessera::RecentAgents {

QStringList agentsFor(const QString &storageId, const QString &program)
{
    static const QRegularExpression idRe(u"^[A-Za-z0-9_][A-Za-z0-9_.+-]{0,200}$"_s);
    QString id = storageId;
    if (id.endsWith(u".desktop"_s)) id.chop(8);
    if (!idRe.match(id).hasMatch()) return {};
    QStringList out{id};
    const int dot = id.lastIndexOf(u'.');
    if (dot > 0) {
        const QString shortName = id.mid(dot + 1);
        if (shortName.size() >= 2 && !out.contains(shortName)) out << shortName;
    }
    if (program.startsWith(u'/') && program.size() < 512 && !program.contains(u"/../"_s) && !out.contains(program))
        out << program;
    return out;
}
}
