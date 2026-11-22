// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "metakeys.h"

#include <QTest>

using namespace Tessera;

class TestMetaKeys : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void removesOnlyMeta()
    {
        const QKeySequence altF1(Qt::ALT | Qt::Key_F1);
        QCOMPARE(withoutMeta({metaKey(), altF1}), QList<QKeySequence>{altF1});
        QCOMPARE(withoutMeta({altF1}), QList<QKeySequence>{altF1});
        QCOMPARE(withoutMeta({}), QList<QKeySequence>{});
        // Meta with another key is a different shortcut: kept
        const QKeySequence metaS(Qt::META | Qt::Key_S);
        QCOMPARE(withoutMeta({metaS}), QList<QKeySequence>{metaS});
    }
    void givesMetaBackFirst()
    {
        const QKeySequence altF1(Qt::ALT | Qt::Key_F1);
        QCOMPARE(withMeta({altF1}), (QList<QKeySequence>{metaKey(), altF1}));
        QCOMPARE(withMeta({metaKey(), altF1}), (QList<QKeySequence>{metaKey(), altF1}));   // not twice
        QCOMPARE(withMeta({}), QList<QKeySequence>{metaKey()});
    }
};

QTEST_GUILESS_MAIN(TestMetaKeys)
#include "tst_metakeys.moc"
