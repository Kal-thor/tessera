// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QTest>

#include "kickofffavorites.h"
#include "layoutdocument.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

// Importing Kickoff's favourites: Plasma's linked resources, put in Kickoff's saved order,
// added as a new "Favourites" group of small tiles.
class TestKickoffFavorites : public QObject
{
    Q_OBJECT
    static QStringList describe(const QList<KickoffFavorites::Item> &items)
    {
        QStringList out;
        for (const auto &i : items) out << (i.app.isEmpty() ? i.url.toLocalFile() : i.app);
        return out;
    }
private Q_SLOTS:
    void ordered()
    {
        // what the activity database lists (no order), and Kickoff's ordering key
        const QStringList linked{u"applications:org.kde.konsole.desktop"_s, u"applications:org.kde.discover.desktop"_s,
                                 u"/home/user/Desktop/Projects"_s, u"applications:systemsettings.desktop"_s,
                                 u"applications:extra.desktop"_s};
        const QStringList ordering{u"applications:systemsettings.desktop"_s, u"applications:org.kde.konsole.desktop"_s,
                                   u"file:///home/user/Desktop/Projects"_s, u"applications:gone.desktop"_s,
                                   u"applications:org.kde.discover.desktop"_s};
        QCOMPARE(describe(KickoffFavorites::ordered(linked, ordering)),
                 (QStringList{u"systemsettings.desktop"_s, u"org.kde.konsole.desktop"_s, u"/home/user/Desktop/Projects"_s,
                              u"org.kde.discover.desktop"_s,
                              u"extra.desktop"_s}));   // not in the ordering: after, in database order
    }
    void cleansInput()
    {
        const QStringList linked{u"applications:a.desktop"_s, u"applications:a.desktop"_s,     // duplicate
                                 u"applications:"_s, u"applications:../x.desktop"_s, u"applications:b/c.desktop"_s,
                                 u"relative/path"_s, u"https://example.com/"_s, u"file:///tmp/../etc/passwd"_s,
                                 u"applications:b"_s,                                              // no .desktop
                                 u"file:///home/user/My%20Files"_s};
        QCOMPARE(describe(KickoffFavorites::ordered(linked, {})),
                 (QStringList{u"a.desktop"_s, u"b.desktop"_s, u"/home/user/My Files"_s}));
        // a flood is capped
        QStringList many;
        for (int i = 0; i < 1000; ++i) many << u"applications:app%1.desktop"_s.arg(i);
        QCOMPARE(KickoffFavorites::ordered(many, many).size(), KickoffFavorites::MaxItems);
    }
    void addedAsAGroup()
    {
        LayoutDocument d;
        d.pinApp(u"org.kde.konsole.desktop"_s);                      // already pinned: skipped
        const QString first = d.groups.first().id;
        QList<KickoffFavorites::Item> items{{u"systemsettings.desktop"_s, {}}, {u"org.kde.konsole.desktop"_s, {}},
                                            {{}, QUrl::fromLocalFile(u"/home/user/Desktop/Projects"_s)}, {u"discover.desktop"_s, {}}};
        const auto r = KickoffFavorites::addGroup(d, items, u"Favourites"_s);
        QCOMPARE(r.added, 3);
        QCOMPARE(r.alreadyPinned, 1);
        QCOMPARE(d.groups.size(), 2);
        const Group &g = d.groups.last();
        QCOMPARE(g.id, r.groupId);
        QCOMPARE(g.title, u"Favourites"_s);
        QCOMPARE(g.column, d.groups.first().column);                 // under the last group, same column
        QCOMPARE(d.groups.first().id, first);
        QStringList keys;
        for (const Tile &t : g.tiles) {
            QCOMPARE(t.size, TileSize::Small);
            keys << t.key();
        }
        QCOMPARE(keys, (QStringList{u"systemsettings.desktop"_s, QUrl::fromLocalFile(u"/home/user/Desktop/Projects"_s).toString(),
                                    u"discover.desktop"_s}));
        // in order, left to right
        QCOMPARE(g.tiles[0].x, 0);
        QCOMPARE(g.tiles[1].x, 1);
        QCOMPARE(g.tiles[2].x, 2);
        QCOMPARE(g.tiles[1].type, u"url"_s);
        // importing again adds nothing and makes no empty group
        const auto again = KickoffFavorites::addGroup(d, items, u"Favourites"_s);
        QCOMPARE(again.added, 0);
        QCOMPARE(again.alreadyPinned, 4);
        QVERIFY(again.groupId.isEmpty());
        QCOMPARE(d.groups.size(), 2);
    }
    void wrapsAtTheGroupWidth()
    {
        LayoutDocument d;
        QList<KickoffFavorites::Item> items;
        for (int i = 0; i < 8; ++i) items << KickoffFavorites::Item{u"app%1.desktop"_s.arg(i), {}};
        const auto r = KickoffFavorites::addGroup(d, items, u"Favourites"_s);
        QCOMPARE(r.added, 8);
        const Group &g = d.groups.last();
        QCOMPARE(g.width, LayoutDocument::DefaultGroupWidth);
        QCOMPARE(g.tiles[6].x, 0);
        QCOMPARE(g.tiles[6].y, 1);
    }
};

QTEST_GUILESS_MAIN(TestKickoffFavorites)
#include "tst_kickofffavorites.moc"
