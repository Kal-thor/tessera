// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QTest>

#include "appcategories.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

class TestAppCategories : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void groupsLikeKickoff()
    {
        const QStringList listed{u"ark.desktop"_s, u"dolphin.desktop"_s, u"kate.desktop"_s, u"odd.desktop"_s, u"steam.desktop"_s};
        const QList<MenuGroup> groups{
            {u"Utilities/"_s, u"Utilities"_s, u"applications-utilities"_s, {u"kate.desktop"_s, u"ark.desktop"_s, u"gone.desktop"_s}},
            {u"Games/"_s, u"Games"_s, u"applications-games"_s, {u"steam.desktop"_s}},
            {u"Empty/"_s, u"Empty"_s, u"x"_s, {u"gone.desktop"_s}},
            {u"Development/"_s, u"Development"_s, u"applications-development"_s, {u"kate.desktop"_s}},
            {u"System/"_s, u"System"_s, u"applications-system"_s, {u"dolphin.desktop"_s, u"dolphin.desktop"_s}},
        };
        const auto c = appCategories(groups, listed, u"Lost & Found"_s);
        QStringList names;
        for (const auto &x : c) names << x.name;
        QCOMPARE(names, (QStringList{u"Development"_s, u"Games"_s, u"System"_s, u"Utilities"_s, u"Lost & Found"_s}));
        QCOMPARE(c[3].apps, (QStringList{u"ark.desktop"_s, u"kate.desktop"_s}));   // the list's order, only listed apps
        QCOMPARE(c[2].apps, QStringList{u"dolphin.desktop"_s});                  // no duplicates
        QCOMPARE(c[0].apps, QStringList{u"kate.desktop"_s});                     // an app can be in several
        QCOMPARE(c[4].id, u"lost"_s);
        QCOMPARE(c[4].apps, QStringList{u"odd.desktop"_s});
    }
    void systemLostAndFoundIsReused()
    {
        // the system menu can have its own Lost & Found: unplaced apps join it (no second one)
        const QList<MenuGroup> groups{
            {u"Utilities/"_s, u"Utilities"_s, {}, {u"a.desktop"_s}},
            {u"lost-found/"_s, u"Lost & Found"_s, u"applications-other"_s, {u"b.desktop"_s}},
        };
        const auto c = appCategories(groups, {u"a.desktop"_s, u"b.desktop"_s, u"c.desktop"_s}, u"Lost & Found"_s);
        QCOMPARE(c.size(), 2);
        QCOMPARE(c[1].name, u"Lost & Found"_s);
        QCOMPARE(c[1].apps, (QStringList{u"b.desktop"_s, u"c.desktop"_s}));
        QCOMPARE(c.last().id, u"lost-found/"_s);
    }
    void badInputIsSkipped()
    {
        const QList<MenuGroup> groups{
            {QString(), u"No id"_s, {}, {u"a.desktop"_s}},
            {u"A/"_s, u"  "_s, {}, {u"a.desktop"_s}},
            {u"B/"_s, u"Bee"_s, {}, {u"a.desktop"_s}},
            {u"B/"_s, u"Bee again"_s, {}, {u"a.desktop"_s}},
        };
        const auto c = appCategories(groups, {u"a.desktop"_s}, u"Lost"_s);
        QCOMPARE(c.size(), 1);
        QCOMPARE(c[0].name, u"Bee"_s);
        QVERIFY(appCategories({}, {}, u"Lost"_s).isEmpty());   // nothing listed: no Lost & Found either
    }
};

QTEST_GUILESS_MAIN(TestAppCategories)
#include "tst_appcategories.moc"
