// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QTest>

#include "activitylayouts.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

// Layouts per Activity: which layout to show in an Activity, and the saved map.
class TestActivityLayouts : public QObject
{
    Q_OBJECT
    static ActivityLayouts::Choice choose(const QStringList &map, const QString &activity, const QString &current)
    {
        return ActivityLayouts::choose(map, activity, current, [] { return u"new-id"_s; });
    }
private Q_SLOTS:
    void firstActivityKeepsTheCurrentTiles()
    {
        const auto c = choose({}, u"act-a"_s, u"mine"_s);
        QCOMPARE(c.layoutId, u"mine"_s);
        QCOMPARE(c.map, (QStringList{u"act-a=mine"_s}));
        QVERIFY(!c.created);
    }
    void otherActivityGetsANewLayout()
    {
        const auto c = choose({u"act-a=mine"_s}, u"act-b"_s, u"mine"_s);
        QCOMPARE(c.layoutId, u"new-id"_s);
        QVERIFY(c.created);
        QCOMPARE(c.map, (QStringList{u"act-a=mine"_s, u"act-b=new-id"_s}));
    }
    void knownActivitySwitchesBack()
    {
        const QStringList map{u"act-a=mine"_s, u"act-b=other"_s};
        const auto c = choose(map, u"act-a"_s, u"other"_s);
        QCOMPARE(c.layoutId, u"mine"_s);
        QCOMPARE(c.map, map);
        QVERIFY(!c.created);
    }
    void badInput()
    {
        // damaged entries are dropped; an unusable activity id changes nothing
        const auto c = choose({u"junk"_s, u"act-a=../x"_s, u"=id"_s, u"act-c=ok-id"_s}, u"act-c"_s, u"mine"_s);
        QCOMPARE(c.layoutId, u"ok-id"_s);
        QCOMPARE(c.map, (QStringList{u"act-c=ok-id"_s}));
        const auto none = choose({u"act-a=mine"_s}, u""_s, u"mine"_s);
        QCOMPARE(none.layoutId, u"mine"_s);
        QCOMPARE(none.map, (QStringList{u"act-a=mine"_s}));
        const auto weird = choose({u"act-a=mine"_s}, u"a/b"_s, u"mine"_s);
        QCOMPARE(weird.layoutId, u"mine"_s);
        QVERIFY(!weird.created);
    }
    void capped()
    {
        QStringList map;
        for (int i = 0; i < ActivityLayouts::MaxActivities; ++i) map << u"act-%1=id-%1"_s.arg(i);
        // full: a new activity shares the current tiles rather than growing the list
        const auto c = choose(map, u"act-new"_s, u"id-3"_s);
        QCOMPARE(c.layoutId, u"id-3"_s);
        QVERIFY(!c.created);
        QCOMPARE(c.map.size(), ActivityLayouts::MaxActivities);
    }
};

QTEST_GUILESS_MAIN(TestActivityLayouts)
#include "tst_activitylayouts.moc"
