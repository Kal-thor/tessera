// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "metakeys.h"

namespace Tessera {

QKeySequence metaKey()
{
    return QKeySequence(Qt::Key_Meta);
}

QList<QKeySequence> withoutMeta(const QList<QKeySequence> &keys)
{
    QList<QKeySequence> out;
    for (const QKeySequence &k : keys) {
        if (k != metaKey() && !k.isEmpty()) out << k;
    }
    return out;
}

QList<QKeySequence> withMeta(const QList<QKeySequence> &keys)
{
    QList<QKeySequence> out{metaKey()};
    out << withoutMeta(keys);
    return out;
}

}
