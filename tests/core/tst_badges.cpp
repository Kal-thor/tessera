// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QTest>

#include "badgestore.h"
#include "recentagents.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

// Recent files per app (which activity "agents" are this app) and launcher badges
// (the Unity LauncherEntry protocol: partial updates, validated, gone with their sender).
class TestBadges : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void agents()
    {
        // the desktop id without .desktop (what Kickoff matches), the short legacy name,
        // and the program path some apps report
        QCOMPARE(RecentAgents::agentsFor(u"org.kde.gwenview.desktop"_s, u"/usr/bin/gwenview"_s),
                 (QStringList{u"org.kde.gwenview"_s, u"gwenview"_s, u"/usr/bin/gwenview"_s}));
        QCOMPARE(RecentAgents::agentsFor(u"firefox.desktop"_s, u"/usr/lib/firefox/firefox"_s),
                 (QStringList{u"firefox"_s, u"/usr/lib/firefox/firefox"_s}));
        // a program that isn't an absolute path isn't a usable agent; no duplicates
        QCOMPARE(RecentAgents::agentsFor(u"chromium.desktop"_s, u"chromium"_s), (QStringList{u"chromium"_s}));
        QCOMPARE(RecentAgents::agentsFor(u"org.example.App.desktop"_s, QString()), (QStringList{u"org.example.App"_s, u"App"_s}));
        // one-letter leftovers aren't names
        QCOMPARE(RecentAgents::agentsFor(u"org.x.desktop"_s, QString()), (QStringList{u"org.x"_s}));
        QCOMPARE(RecentAgents::agentsFor(QString(), QString()), QStringList());
        QCOMPARE(RecentAgents::agentsFor(u"../evil"_s, QString()), QStringList());
    }

    void countAndProgress()
    {
        BadgeStore s;
        QVERIFY(s.update(u":1.5"_s, u"application://org.kde.dolphin.desktop"_s,
                         {{u"count"_s, qlonglong(3)}, {u"count-visible"_s, true}}));
        QVariantMap b = s.badgeFor(u"org.kde.dolphin.desktop"_s);
        QCOMPARE(b.value(u"count"_s).toInt(), 3);
        QCOMPARE(b.value(u"countVisible"_s).toBool(), true);
        QCOMPARE(b.value(u"progressVisible"_s).toBool(), false);
        // partial update keeps the count
        QVERIFY(s.update(u":1.5"_s, u"application://org.kde.dolphin.desktop"_s,
                         {{u"progress"_s, 0.25}, {u"progress-visible"_s, true}}));
        b = s.badgeFor(u"org.kde.dolphin.desktop"_s);
        QCOMPARE(b.value(u"count"_s).toInt(), 3);
        QCOMPARE(b.value(u"progress"_s).toDouble(), 0.25);
        QVERIFY(b.value(u"progressVisible"_s).toBool());
        // nothing changed: no signal needed
        QVERIFY(!s.update(u":1.5"_s, u"application://org.kde.dolphin.desktop"_s, {{u"progress"_s, 0.25}}));
        // hidden everything: no badge at all
        s.update(u":1.5"_s, u"application://org.kde.dolphin.desktop"_s, {{u"count-visible"_s, false}, {u"progress-visible"_s, false}});
        QVERIFY(s.badgeFor(u"org.kde.dolphin.desktop"_s).isEmpty());
        QVERIFY(s.badgeFor(u"other.desktop"_s).isEmpty());
    }

    void idsAndValidation()
    {
        BadgeStore s;
        // without .desktop is the same app
        QVERIFY(s.update(u":1.2"_s, u"application://thunderbird"_s, {{u"count"_s, 7}, {u"count-visible"_s, true}}));
        QCOMPARE(s.badgeFor(u"thunderbird.desktop"_s).value(u"count"_s).toInt(), 7);
        // clamped
        s.update(u":1.2"_s, u"application://a.desktop"_s, {{u"count"_s, qlonglong(1) << 40}, {u"count-visible"_s, true}, {u"progress"_s, 7.0}, {u"progress-visible"_s, true}});
        QCOMPARE(s.badgeFor(u"a.desktop"_s).value(u"count"_s).toInt(), BadgeStore::MaxCount);
        QCOMPARE(s.badgeFor(u"a.desktop"_s).value(u"progress"_s).toDouble(), 1.0);
        s.update(u":1.2"_s, u"application://a.desktop"_s, {{u"count"_s, -4}, {u"progress"_s, qQNaN()}});
        QCOMPARE(s.badgeFor(u"a.desktop"_s).value(u"count"_s).toInt(), 0);
        QCOMPARE(s.badgeFor(u"a.desktop"_s).value(u"progress"_s).toDouble(), 0.0);
        // wrong types are ignored, not converted
        s.update(u":1.2"_s, u"application://b.desktop"_s, {{u"count"_s, 12}, {u"count-visible"_s, u"yes"_s}});
        QVERIFY(s.badgeFor(u"b.desktop"_s).isEmpty());
        s.update(u":1.2"_s, u"application://c.desktop"_s, {{u"count"_s, u"12"_s}, {u"count-visible"_s, true}});
        QVERIFY(s.badgeFor(u"c.desktop"_s).isEmpty());
        // not an application:// uri, or a path in it, or too long: refused
        QVERIFY(!s.update(u":1.2"_s, u"file:///tmp/x.desktop"_s, {{u"count"_s, 1}, {u"count-visible"_s, true}}));
        QVERIFY(!s.update(u":1.2"_s, u"application://x/../y.desktop"_s, {{u"count"_s, 1}, {u"count-visible"_s, true}}));
        QVERIFY(!s.update(u":1.2"_s, u"application://"_s + u"x"_s.repeated(400), {{u"count"_s, 1}, {u"count-visible"_s, true}}));
        QVERIFY(!s.update(u":1.2"_s, u"application://"_s, {{u"count"_s, 1}}));
    }

    void senderGoneClearsItsBadges()
    {
        BadgeStore s;
        s.update(u":1.7"_s, u"application://mail.desktop"_s, {{u"count"_s, 2}, {u"count-visible"_s, true}});
        s.update(u":1.8"_s, u"application://chat.desktop"_s, {{u"count"_s, 5}, {u"count-visible"_s, true}});
        QVERIFY(s.senderGone(u":1.7"_s));
        QVERIFY(s.badgeFor(u"mail.desktop"_s).isEmpty());
        QCOMPARE(s.badgeFor(u"chat.desktop"_s).value(u"count"_s).toInt(), 5);
        QVERIFY(!s.senderGone(u":1.99"_s));
    }

    void capped()
    {
        BadgeStore s;
        for (int i = 0; i < BadgeStore::MaxApps + 50; ++i)
            s.update(u":1.1"_s, u"application://app%1.desktop"_s.arg(i), {{u"count"_s, 1}, {u"count-visible"_s, true}});
        QCOMPARE(s.size(), BadgeStore::MaxApps);
        // updating one that's known still works
        QVERIFY(s.update(u":1.1"_s, u"application://app0.desktop"_s, {{u"count"_s, 9}}));
    }
};

QTEST_GUILESS_MAIN(TestBadges)
#include "tst_badges.moc"
