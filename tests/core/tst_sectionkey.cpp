// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "sectionkey.h"
#include <QTest>
using namespace Qt::StringLiterals;

class TestSectionKey : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void keys_data()
    {
        QTest::addColumn<QString>("name");
        QTest::addColumn<QString>("key");
        QTest::newRow("latin") << u"dolphin"_s << u"D"_s;
        QTest::newRow("upper") << u"Kate"_s << u"K"_s;
        QTest::newRow("digit") << u"7-Zip"_s << u"#"_s;
        QTest::newRow("symbol") << u"(Beta) app"_s << u"&"_s;
        QTest::newRow("accent") << u"Éditeur"_s << u"E"_s;
        QTest::newRow("cyrillic") << u"Жук"_s << u"Z"_s;
        QTest::newRow("greek") << u"Ωmega"_s << u"O"_s;
        QTest::newRow("han") << u"微信"_s << u"W"_s;
        QTest::newRow("empty") << QString() << u"&"_s;
        QTest::newRow("spaces") << u"   gimp"_s << u"G"_s;
        QTest::newRow("emoji") << u"😀 Fun"_s << u"&"_s;
    }
    void keys()
    {
        QFETCH(QString, name);
        QFETCH(QString, key);
        QCOMPARE(Tessera::sectionKey(name), key);
    }
};

QTEST_GUILESS_MAIN(TestSectionKey)
#include "tst_sectionkey.moc"
