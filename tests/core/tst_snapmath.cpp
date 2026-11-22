// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "snapmath.h"
#include <QTest>

using Tessera::SnapSpec;

class TestSnapMath : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void groupColumns_data()
    {
        QTest::addColumn<double>("width");
        QTest::addColumn<int>("units");
        // chrome 400, group 316 wide, 32 gap -> 1:716 2:1064 3:1412
        QTest::newRow("tiny") << 10.0 << 1;
        QTest::newRow("exact1") << 716.0 << 1;
        QTest::newRow("just below midpoint") << 889.0 << 1;
        QTest::newRow("just above midpoint") << 891.0 << 2;
        QTest::newRow("exact2") << 1064.0 << 2;
        QTest::newRow("clamped max") << 99999.0 << 4;
        QTest::newRow("nan") << std::numeric_limits<double>::quiet_NaN() << 1;
    }
    void groupColumns()
    {
        QFETCH(double, width);
        QFETCH(int, units);
        SnapSpec s{400, 316, 32, 1, 4};
        QCOMPARE(s.unitsFor(width), units);
        QCOMPARE(s.snap(width), s.widthFor(units));
    }
    void cells()
    {
        // single small-tile cell mode: unit 48, gap 4
        SnapSpec s{400, 48, 4, 6, 36};
        QCOMPARE(s.widthFor(6), 400.0 + 6 * 48 + 5 * 4);
        QCOMPARE(s.unitsFor(s.widthFor(7) + 20), 7);
        QCOMPARE(s.unitsFor(s.widthFor(7) + 30), 8);
        QCOMPARE(s.unitsFor(0), 6); // min clamp
    }
    void degenerate()
    {
        SnapSpec s{0, 0, 0, 3, 1}; // zero stride, max < min
        QCOMPARE(s.unitsFor(500), 3);
        SnapSpec t{100, 50, 0, 2, 1};
        QCOMPARE(t.unitsFor(10000), 2); // max < min -> min wins
    }
};

QTEST_GUILESS_MAIN(TestSnapMath)
#include "tst_snapmath.moc"
