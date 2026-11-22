// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "layoutdocument.h"
#include "tilelayout.h"
#include <QRandomGenerator>
#include <QTest>

using namespace Tessera;
using namespace Qt::StringLiterals;

class TestLayoutDocument : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void roundTrip()
    {
        LayoutDocument d;
        const QString a = d.pinApp(u"org.kde.dolphin.desktop"_s);
        d.pinUrl(QUrl(u"file:///home/u/Projects"_s), u"Projects"_s, u"folder"_s, TileSize::Small);
        QCOMPARE(d.pinApp(u"org.kde.dolphin.desktop"_s), a); // no duplicates
        QCOMPARE(d.tileCount(), 2);
        for (Group &g : d.groups) reflowGroup(g.tiles);

        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.toJson(), d.toJson());
        QVERIFY(back.isPinned(u"org.kde.dolphin.desktop"_s));
        QVERIFY(back.isPinned(u"file:///home/u/Projects"_s));
    }

    static Tile mk(const QString &id, TileSize size, const QString &under = {})
    {
        Tile t;
        t.id = id;
        t.type = u"app"_s;
        t.app = id + u".desktop"_s;
        t.size = size;
        t.under = under;
        return t;
    }
    static QPoint at(const QList<Tile> &tiles, const QString &id)
    {
        for (const Tile &t : tiles) if (t.id == id) return {t.x, t.y};
        return {-1, -1};
    }

    void reflowPlacesTileUnderItsAnchor()
    {
        // Large(0,0 4x4); small under it -> (0,4); medium afterwards still fills the right side
        QList<Tile> a{mk(u"L"_s, TileSize::Large), mk(u"s"_s, TileSize::Small, u"L"_s), mk(u"m"_s, TileSize::Medium)};
        reflowGroup(a);
        QCOMPARE(at(a, u"L"_s), QPoint(0, 0));
        QCOMPARE(at(a, u"s"_s), QPoint(0, 4));
        QCOMPARE(at(a, u"m"_s), QPoint(4, 0));
        QVERIFY(isValidPlacement(a));
        QCOMPARE(groupRows(a), 5);   // the group got taller

        // under a small tile: lines up with it, directly below
        QList<Tile> b{mk(u"a"_s, TileSize::Medium), mk(u"b"_s, TileSize::Small), mk(u"c"_s, TileSize::Small, u"b"_s),
                      mk(u"d"_s, TileSize::Medium)};
        reflowGroup(b);
        QCOMPARE(at(b, u"b"_s), QPoint(2, 0));
        QCOMPARE(at(b, u"c"_s), QPoint(2, 1));
        QCOMPARE(at(b, u"d"_s), QPoint(4, 0));
        QVERIFY(isValidPlacement(b));

        // anchor at the right edge: a wider tile shifts left to fit, still below
        QList<Tile> c{mk(u"m1"_s, TileSize::Medium), mk(u"m2"_s, TileSize::Medium), mk(u"s1"_s, TileSize::Small),
                      mk(u"s2"_s, TileSize::Small), mk(u"w"_s, TileSize::Medium, u"s2"_s)};
        reflowGroup(c);
        QCOMPARE(at(c, u"s2"_s), QPoint(5, 0));
        QCOMPARE(at(c, u"w"_s), QPoint(4, 1));   // directly below s2, shifted left to fit
        QVERIFY(isValidPlacement(c));
    }

    void reflowIgnoresBrokenAnchors()
    {
        // anchor missing, or placed after the tile: ordinary first fit
        QList<Tile> a{mk(u"x"_s, TileSize::Medium, u"gone"_s), mk(u"y"_s, TileSize::Medium, u"z"_s), mk(u"z"_s, TileSize::Medium)};
        reflowGroup(a);
        QCOMPARE(at(a, u"x"_s), QPoint(0, 0));
        QCOMPARE(at(a, u"y"_s), QPoint(2, 0));
        QCOMPARE(at(a, u"z"_s), QPoint(4, 0));
    }

    void moveTileUnder()
    {
        LayoutDocument d;
        const QString k = d.pinApp(u"konsole"_s, TileSize::Large);
        const QString c = d.pinApp(u"chromium"_s, TileSize::Small);
        const QString f = d.pinApp(u"dolphin"_s, TileSize::Medium);
        QVERIFY(d.moveTileUnder(f, k));
        const Group &g = d.groups.first();
        QCOMPARE(g.tiles.at(1).id, f);                  // right after its anchor
        QCOMPARE(g.tiles.at(1).under, k);
        QList<Tile> placed = g.tiles;
        reflowGroup(placed);
        QCOMPARE(at(placed, f), QPoint(0, 4));
        QCOMPARE(at(placed, c), QPoint(4, 0));

        LayoutDocument back;                            // persisted
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->under, k);

        QVERIFY(!d.moveTileUnder(f, k));                // already there
        QVERIFY(!d.moveTileUnder(f, f));
        QVERIFY(!d.moveTileUnder(f, u"nope"_s));
        QVERIFY(d.moveTile(f, g.id, QString()));        // an ordinary move clears it
        QVERIFY(d.findTile(f)->under.isEmpty());

        // anchors inside folders are not allowed
        QVERIFY(d.mergeTiles(c, k));
        QVERIFY(!d.moveTileUnder(f, k));
    }

    void autoPositionsPreviewsAMoveWithoutChangingTheDocument()
    {
        LayoutDocument d;
        const QString k = d.pinApp(u"konsole"_s, TileSize::Large);
        const QString c = d.pinApp(u"chromium"_s, TileSize::Small);
        const QString f = d.pinApp(u"dolphin"_s, TileSize::Medium);
        for (Group &g : d.groups) reflowGroup(g.tiles);
        const QByteArray before = d.toJson();

        // move dolphin before chromium
        auto p = previewPositions(d, f, d.groups.first().id, c, QString());
        QCOMPARE(p.value(f), QPoint(4, 0));
        QCOMPARE(p.value(c), QPoint(4, 2));
        QCOMPARE(p.value(k), QPoint(0, 0));
        QCOMPARE(d.toJson(), before);                    // the real document is untouched

        // stack chromium under konsole: dolphin flows up
        p = previewPositions(d, c, QString(), QString(), k);
        QCOMPARE(p.value(c), QPoint(0, 4));
        QCOMPARE(p.value(f), QPoint(4, 0));

        // impossible move: no preview
        QVERIFY(previewPositions(d, u"nope"_s, QString(), QString(), QString()).isEmpty());
    }

    void newPinsGetARealCell()
    {
        // Manual arrangement keeps positions as stored, so a new pin must land in a
        // real free cell, not a "sort last" placeholder.
        LayoutDocument d;
        const QString big = d.pinApp(u"big"_s, TileSize::Large);
        for (Group &g : d.groups) reflowGroup(g.tiles);
        const QString a = d.pinApp(u"a"_s);
        const QString u = d.pinUrl(QUrl(u"file:///tmp/x"_s), {}, {});
        QCOMPARE(QPoint(d.findTile(a)->x, d.findTile(a)->y), QPoint(4, 0));    // first free medium spot
        QCOMPARE(QPoint(d.findTile(u)->x, d.findTile(u)->y), QPoint(4, 2));
        QList<Tile> placed = d.groups.first().tiles;
        resolveCollisions(placed, {}, d.groups.first().width);                // manual mode: nothing moves
        QCOMPARE(at(placed, a), QPoint(4, 0));
        QCOMPARE(at(placed, u), QPoint(4, 2));
        QCOMPARE(at(placed, big), QPoint(0, 0));
        QVERIFY(isValidPlacement(placed));
    }

    void reflowCellAligned()
    {
        // block-aligned (default): a medium after a small skips to the next 2x2 block
        QList<Tile> a{mk(u"s"_s, TileSize::Small), mk(u"m"_s, TileSize::Medium)};
        reflowGroup(a);
        QCOMPARE(at(a, u"m"_s), QPoint(2, 0));
        // cell-aligned: no gap
        QList<Tile> b{mk(u"s"_s, TileSize::Small), mk(u"m"_s, TileSize::Medium), mk(u"m2"_s, TileSize::Medium)};
        reflowGroup(b, 6, true);
        QCOMPARE(at(b, u"m"_s), QPoint(1, 0));
        QCOMPARE(at(b, u"m2"_s), QPoint(3, 0));
        QVERIFY(isValidPlacement(b));
    }

    void groupWidth()
    {
        LayoutDocument d;
        const QString m1 = d.pinApp(u"a"_s, TileSize::Medium);
        d.pinApp(u"b"_s, TileSize::Medium);
        d.pinApp(u"c"_s, TileSize::Medium);
        d.pinApp(u"d"_s, TileSize::Medium);
        Group &g = d.groups.first();
        QCOMPARE(g.width, 6);
        QVERIFY(!d.toJson().contains("\"width\""));            // default isn't written
        QVERIFY(d.setGroupWidth(g.id, 8));
        QList<Tile> placed = d.groups.first().tiles;
        reflowGroup(placed, d.groups.first().width);
        QCOMPARE(groupRows(placed), 2);                         // four mediums in one row
        QVERIFY(!d.setGroupWidth(g.id, 8));                     // unchanged
        QVERIFY(d.setGroupWidth(g.id, 1));                      // clamps up to the widest tile (2)
        QCOMPARE(d.groups.first().width, 2);
        QVERIFY(d.setGroupWidth(g.id, 1000));
        QCOMPARE(d.groups.first().width, LayoutDocument::MaxGroupWidth);
        QVERIFY(!d.setGroupWidth(u"nope"_s, 6));

        // round trip
        d.setGroupWidth(d.groups.first().id, 9);
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.groups.first().width, 9);

        // a Large tile resized into a narrow group widens it to fit
        d.setGroupWidth(d.groups.first().id, 2);
        QVERIFY(d.resizeTile(m1, TileSize::Large));
        d.pruneEmpty();
        QCOMPARE(d.groups.first().width, 4);

        // manual placement uses the group's width
        d.setGroupWidth(d.groups.first().id, 10);
        QVERIFY(d.placeTile(m1, d.groups.first().id, 6, 0));
        QCOMPARE(d.findTile(m1)->x, 6);
    }

    void groupWidthValidatedOnLoad()
    {
        const QByteArray json = "{\"format\":\"tessera-layout\",\"version\":1,\"groups\":["
            "{\"id\":\"g\",\"width\":999,\"tiles\":[{\"id\":\"a\",\"type\":\"app\",\"app\":\"a.desktop\",\"pos\":[20,0]}]},"
            "{\"id\":\"h\",\"width\":1,\"tiles\":[{\"id\":\"b\",\"type\":\"app\",\"app\":\"b.desktop\",\"size\":\"large\"}]},"
            "{\"id\":\"i\",\"width\":\"wide\",\"tiles\":[{\"id\":\"c\",\"type\":\"app\",\"app\":\"c.desktop\"}]}]}";
        LayoutDocument d;
        QCOMPARE(LayoutDocument::fromJson(json, &d), LayoutDocument::LoadResult::Ok);
        d.pruneEmpty();
        QCOMPARE(d.groups.at(0).width, LayoutDocument::MaxGroupWidth);
        QCOMPARE(d.findTile(u"a"_s)->x, 20);
        QCOMPARE(d.groups.at(1).width, 4);                      // fits its Large tile
        QCOMPARE(d.groups.at(2).width, 6);                      // nonsense -> default
    }

    // folder with a, b, c (ids returned); group width w
    static QString makeFolder(LayoutDocument &d, QStringList *kids, int w = 6)
    {
        const QString a = d.pinApp(u"a"_s), b = d.pinApp(u"b"_s), c = d.pinApp(u"c"_s);
        d.mergeTiles(b, a);
        const QString folder = d.groups.first().tiles.first().id;
        d.moveIntoFolder(c, folder);
        d.setGroupWidth(d.groups.first().id, w);
        *kids = {a, b, c};
        return folder;
    }
    static QStringList childIds(const LayoutDocument &d, const QString &folder)
    {
        QStringList out;
        for (const Tile &t : d.findTile(folder)->children) out << t.id;
        return out;
    }

    void folderArrangementSetting()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);
        QVERIFY(d.findTile(f)->arrange.isEmpty());                 // follows the menu
        QVERIFY(d.setFolderArrangement(f, u"manual"_s));
        QVERIFY(!d.setFolderArrangement(f, u"manual"_s));
        QVERIFY(!d.setFolderArrangement(f, u"sideways"_s));        // invalid
        QVERIFY(!d.setFolderArrangement(k[0], u"auto"_s));         // not a folder
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->arrange, u"manual"_s);
        QVERIFY(d.setFolderArrangement(f, QString()));
        QVERIFY(!d.toJson().contains("arrange"));
        // junk in the file is ignored
        QByteArray json = d.toJson();
        json.replace("\"type\": \"folder\"", "\"type\": \"folder\", \"arrange\": \"diagonal\"");
        QCOMPARE(LayoutDocument::fromJson(json, &back), LayoutDocument::LoadResult::Ok);
        QVERIFY(back.findTile(f)->arrange.isEmpty());
    }

    // folders can have their own width (like groups); 0 = the group's width
    void folderWidth()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);                       // three mediums
        QCOMPARE(d.findTile(f)->width, 0);
        QVERIFY(!d.toJson().contains("\"width\""));                 // default isn't written
        QVERIFY(d.setFolderWidth(f, 4));
        QVERIFY(!d.setFolderWidth(f, 4));                          // unchanged
        Group g = d.groups.first();
        arrangeGroup(g, false, false);
        QCOMPARE(at(g.tiles.first().children, k[2]), QPoint(0, 2)); // wraps at 4, not the group's 6
        QVERIFY(d.setFolderWidth(f, 10));                          // wider than its group
        g = d.groups.first();
        arrangeGroup(g, false, false);
        QCOMPARE(at(g.tiles.first().children, k[2]), QPoint(4, 0));
        QCOMPARE(d.groups.first().width, 6);                       // the group keeps its width
        QVERIFY(d.setFolderWidth(f, 1));                           // clamps up to the widest tile
        QCOMPARE(d.findTile(f)->width, 2);
        QVERIFY(d.setFolderWidth(f, 1000));
        QCOMPARE(d.findTile(f)->width, int(LayoutDocument::MaxGroupWidth));
        QVERIFY(!d.setFolderWidth(k[0], 4));                       // not a folder
        QVERIFY(!d.setFolderWidth(u"nope"_s, 4));
        // manual placement inside respects the folder's width
        QVERIFY(d.setFolderWidth(f, 4));
        d.setFolderArrangement(f, u"manual"_s);
        QVERIFY(d.placeInFolder(k[2], f, 9, 0));
        QVERIFY(d.findTile(k[2])->x + 2 <= 4);
        // round trip, junk ignored, reset to the group's width
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->width, 4);
        QByteArray json = d.toJson();
        json.replace("\"width\": 4", "\"width\": \"wide\"");
        QCOMPARE(LayoutDocument::fromJson(json, &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->width, 0);
        json = d.toJson();
        json.replace("\"width\": 4", "\"width\": 99999");
        QCOMPARE(LayoutDocument::fromJson(json, &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->width, int(LayoutDocument::MaxGroupWidth));
        QVERIFY(d.setFolderWidth(f, 0));
        QCOMPARE(d.findTile(f)->width, 0);
    }

    // folders can keep empty rows: their own height (0 = fit the tiles)
    void folderHeight()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);
        QCOMPARE(d.findTile(f)->height, 0);
        QVERIFY(!d.toJson().contains("\"height\""));
        QVERIFY(d.setFolderHeight(f, 6));
        QVERIFY(!d.setFolderHeight(f, 6));
        QVERIFY(d.setFolderHeight(f, 1));                          // clamps up to the tallest tile
        QCOMPARE(d.findTile(f)->height, 2);
        QVERIFY(d.setFolderHeight(f, 1000));
        QCOMPARE(d.findTile(f)->height, int(LayoutDocument::MaxFolderRows));
        QVERIFY(!d.setFolderHeight(k[0], 4));                      // not a folder
        QVERIFY(d.setFolderHeight(f, 6));
        const auto groupsBefore = d.groups;
        Group g = d.groups.first();
        arrangeGroup(g, false, false);
        QCOMPARE(g.tiles.first().children, d.groups.first().tiles.first().children); // arrangement untouched
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->height, 6);
        QByteArray json = d.toJson();
        json.replace("\"height\": 6", "\"height\": -3");
        QCOMPARE(LayoutDocument::fromJson(json, &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->height, 0);
        json = d.toJson();
        json.replace("\"height\": 6", "\"height\": 1e9");
        QCOMPARE(LayoutDocument::fromJson(json, &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(f)->height, int(LayoutDocument::MaxFolderRows));
        QVERIFY(d.setFolderHeight(f, 0));
        QVERIFY(!d.toJson().contains("\"height\""));
    }

    // Manual placement, keyboard: Ctrl+arrow swaps with what's in the way, Ctrl+Alt+arrow pushes
    // it along; nothing else moves, the same in every direction
    // a(0,0 M) b(2,0 M)
    // c(0,2 S) d(1,2 S)
    static LayoutDocument nudgeFixture(QString *a, QString *b, QString *c, QString *d)
    {
        LayoutDocument doc;
        *a = doc.pinApp(u"a"_s, TileSize::Medium);
        *b = doc.pinApp(u"b"_s, TileSize::Medium);
        *c = doc.pinApp(u"c"_s, TileSize::Small);
        *d = doc.pinApp(u"d"_s, TileSize::Small);
        Group &g = doc.groups.first();
        const QHash<QString, QPoint> pos{{*a, {0, 0}}, {*b, {2, 0}}, {*c, {0, 2}}, {*d, {1, 2}}};
        for (Tile &t : g.tiles) { t.x = pos[t.id].x(); t.y = pos[t.id].y(); }
        return doc;
    }
    void swapByKey()
    {
        QString a, b, c, d;
        LayoutDocument doc = nudgeFixture(&a, &b, &c, &d);
        QVERIFY(doc.nudgeTile(a, u"right"_s, false));
        QCOMPARE(at(doc.groups.first().tiles, a), QPoint(2, 0));
        QCOMPARE(at(doc.groups.first().tiles, b), QPoint(0, 0));
        QVERIFY(doc.nudgeTile(a, u"left"_s, false));              // and back
        QCOMPARE(at(doc.groups.first().tiles, a), QPoint(0, 0));
        QCOMPARE(at(doc.groups.first().tiles, b), QPoint(2, 0));
        // down onto two small tiles: they swap with it as a block
        QVERIFY(doc.nudgeTile(a, u"down"_s, false));
        QCOMPARE(at(doc.groups.first().tiles, c), QPoint(0, 0));
        QCOMPARE(at(doc.groups.first().tiles, d), QPoint(1, 0));
        QCOMPARE(at(doc.groups.first().tiles, a), QPoint(0, 1));
        QCOMPARE(at(doc.groups.first().tiles, b), QPoint(2, 0));  // untouched
        QVERIFY(doc.nudgeTile(a, u"up"_s, false));                // up swaps the same way
        QCOMPARE(at(doc.groups.first().tiles, a), QPoint(0, 0));
        QCOMPARE(at(doc.groups.first().tiles, c), QPoint(0, 2));
        QCOMPARE(at(doc.groups.first().tiles, d), QPoint(1, 2));
        // nothing in the way: a plain one-cell move
        QVERIFY(doc.nudgeTile(d, u"right"_s, false));
        QCOMPARE(at(doc.groups.first().tiles, d), QPoint(2, 2));
        // a swap that would land on a third tile: nothing happens
        doc = nudgeFixture(&a, &b, &c, &d);
        const auto before = doc.groups;
        QVERIFY(!doc.nudgeTile(c, u"up"_s, false));               // a would come down onto d
        QCOMPARE(doc.groups, before);
        QVERIFY(!doc.nudgeTile(a, u"left"_s, false));             // the edge
        QVERIFY(!doc.nudgeTile(a, u"sideways"_s, false));
    }
    void pushByKey()
    {
        QString a, b, c, d;
        LayoutDocument doc = nudgeFixture(&a, &b, &c, &d);
        QVERIFY(doc.nudgeTile(a, u"right"_s, true));
        QCOMPARE(at(doc.groups.first().tiles, a), QPoint(1, 0));
        QCOMPARE(at(doc.groups.first().tiles, b), QPoint(3, 0));  // pushed right, not down
        QCOMPARE(at(doc.groups.first().tiles, c), QPoint(0, 2));
        doc = nudgeFixture(&a, &b, &c, &d);
        QVERIFY(doc.nudgeTile(a, u"down"_s, true));
        QCOMPARE(at(doc.groups.first().tiles, a), QPoint(0, 1));
        QCOMPARE(at(doc.groups.first().tiles, c), QPoint(0, 3));
        QCOMPARE(at(doc.groups.first().tiles, d), QPoint(1, 3));
        // pushing something past the top or a side edge: nothing happens
        doc = nudgeFixture(&a, &b, &c, &d);
        const auto before = doc.groups;
        QVERIFY(!doc.nudgeTile(c, u"up"_s, true));                // would push a above row 0
        QVERIFY(!doc.nudgeTile(b, u"left"_s, true));              // would push a past the left edge
        QCOMPARE(doc.groups, before);
        // the far edge of a 6-wide group
        doc = nudgeFixture(&a, &b, &c, &d);
        QVERIFY(doc.nudgeTile(b, u"right"_s, true));
        QVERIFY(doc.nudgeTile(b, u"right"_s, true));
        QVERIFY(!doc.nudgeTile(b, u"right"_s, true));             // at x 4: the edge
    }
    void nudgeInsideAFolder()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);                       // three mediums
        d.setFolderArrangement(f, u"manual"_s);
        d.placeInFolder(k[0], f, 0, 0);
        d.placeInFolder(k[1], f, 2, 0);
        d.placeInFolder(k[2], f, 4, 0);
        QVERIFY(d.nudgeTile(k[0], u"right"_s, false));
        QCOMPARE(d.findTile(k[0])->x, 2);
        QCOMPARE(d.findTile(k[1])->x, 0);
        d.setFolderWidth(f, 6);
        QVERIFY(!d.nudgeTile(k[2], u"right"_s, true));             // the folder's own edge
    }

    void reorderInsideFolder()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);
        QCOMPARE(childIds(d, f), (QStringList{k[0], k[1], k[2]}));
        QVERIFY(d.moveInFolder(k[2], f, k[0]));                     // c before a
        QCOMPARE(childIds(d, f), (QStringList{k[2], k[0], k[1]}));
        QVERIFY(d.moveInFolder(k[2], f, QString()));                // to the end
        QCOMPARE(childIds(d, f), (QStringList{k[0], k[1], k[2]}));
        QVERIFY(!d.moveInFolder(k[2], f, QString()));               // no change
        QVERIFY(!d.moveInFolder(f, f, QString()));                  // a folder into itself
        // from outside, at a position
        const QString x = d.pinApp(u"x"_s);
        QVERIFY(d.moveInFolder(x, f, k[1]));
        QCOMPARE(childIds(d, f), (QStringList{k[0], x, k[1], k[2]}));
        QCOMPARE(d.tileCount(), 5);
    }

    void placeInsideFolder()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k, 8);
        for (Group &g : d.groups) arrangeGroup(g, true, false);
        QVERIFY(d.placeInFolder(k[2], f, 6, 3));                    // gaps allowed
        QCOMPARE(QPoint(d.findTile(k[2])->x, d.findTile(k[2])->y), QPoint(6, 3));
        QVERIFY(d.placeInFolder(k[1], f, 7, 3));                    // clamped to the group width (8) and pushes
        Group g = d.groups.first();
        arrangeGroup(g, true, false);
        const Tile *folder = nullptr;
        for (const Tile &t : g.tiles) if (t.id == f) folder = &t;
        QVERIFY(isValidPlacement(folder->children, 8));
        QCOMPARE(at(folder->children, k[1]), QPoint(6, 3));          // medium (2 wide) clamped to x=6, kept
        QCOMPARE(at(folder->children, k[2]), QPoint(6, 5));          // pushed down
    }

    void folderModeDecidesArrangement()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);
        d.placeInFolder(k[2], f, 4, 6);
        // auto folder in a manual menu: packed
        d.setFolderArrangement(f, u"auto"_s);
        Group g = d.groups.first();
        arrangeGroup(g, true, false);
        QCOMPARE(at(g.tiles.first().children, k[2]), QPoint(4, 0));
        // manual folder in an automatic menu: stays where it was put
        d.setFolderArrangement(f, u"manual"_s);
        d.placeInFolder(k[2], f, 4, 6);
        g = d.groups.first();
        arrangeGroup(g, false, false);
        QCOMPARE(at(g.tiles.first().children, k[2]), QPoint(4, 6));
        // "" follows the menu
        d.setFolderArrangement(f, QString());
        g = d.groups.first();
        arrangeGroup(g, false, false);
        QCOMPARE(at(g.tiles.first().children, k[2]), QPoint(4, 0));
    }

    void newFolderChildGetsAFreeCell()
    {
        LayoutDocument d;
        QStringList k;
        const QString f = makeFolder(d, &k);
        d.setFolderArrangement(f, u"manual"_s);
        Group g0 = d.groups.first();
        arrangeGroup(g0, true, false);
        d.groups.first() = g0;
        const QString x = d.pinApp(u"x"_s);
        QVERIFY(d.moveIntoFolder(x, f));
        const Tile *t = d.findTile(x);
        QVERIFY(t->y < 100);                                         // a real cell, not a placeholder
        Group g = d.groups.first();
        arrangeGroup(g, true, false);
        QVERIFY(isValidPlacement(g.tiles.first().children));
    }

    void rearrangeTwoTileFolder()
    {
        // taking one of two tiles out would dissolve the folder: moves inside it must not
        LayoutDocument d;
        const QString a = d.pinApp(u"a"_s), b = d.pinApp(u"b"_s);
        d.mergeTiles(b, a);
        const QString f = d.groups.first().tiles.first().id;
        QVERIFY(d.placeInFolder(b, f, 4, 2));
        QCOMPARE(QPoint(d.findTile(b)->x, d.findTile(b)->y), QPoint(4, 2));
        QCOMPARE(d.findTile(f)->children.size(), 2);
        QVERIFY(d.moveInFolder(b, f, a));
        QCOMPARE(childIds(d, f), (QStringList{b, a}));
    }

    void folderModeRoundTripKeepsPositions_data()
    {
        QTest::addColumn<bool>("menuManual");
        QTest::newRow("manual menu") << true;
        QTest::newRow("auto menu") << false;
    }
    void folderModeRoundTripKeepsPositions()
    {
        // real layout: wide tile + folder (two mediums side by side) in a 6-wide group
        QFETCH(bool, menuManual);
        LayoutDocument d;
        const QString h = d.pinApp(u"chat.desktop"_s, TileSize::Wide);
        const QString a = d.pinApp(u"a"_s), b = d.pinApp(u"b"_s);
        d.mergeTiles(b, a);
        const QString f = d.groups.first().tiles.at(1).id;
        auto settle = [&] { for (Group &g : d.groups) arrangeGroup(g, menuManual, false); };
        settle();
        QCOMPARE(at(d.findTile(f)->children, b), QPoint(2, 0));
        d.setFolderArrangement(f, u"auto"_s); settle();
        QCOMPARE(at(d.findTile(f)->children, b), QPoint(2, 0));
        d.setFolderArrangement(f, QString()); settle();
        QCOMPARE(at(d.findTile(f)->children, b), QPoint(2, 0));
        Q_UNUSED(h);
    }

    void liveTiles()
    {
        LayoutDocument d;
        const QString clock = d.pinLive(u"tessera.clock"_s, TileSize::Wide);
        QVERIFY(!clock.isEmpty());
        QVERIFY(d.pinLive(u"../etc"_s).isEmpty());                 // invalid feed id
        const Tile *t = d.findTile(clock);
        QCOMPARE(t->type, u"live"_s);
        QCOMPARE(t->feed, u"tessera.clock"_s);
        QCOMPARE(t->size, TileSize::Wide);
        QVERIFY(!t->liveOff);
        // the "Turn live tile off" switch, for app tiles too
        const QString app = d.pinApp(u"org.kde.dolphin.desktop"_s);
        QVERIFY(d.setLiveEnabled(app, false));
        QVERIFY(!d.setLiveEnabled(app, false));
        QVERIFY(!d.setLiveEnabled(u"nope"_s, false));
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(clock)->feed, u"tessera.clock"_s);
        QVERIFY(back.findTile(app)->liveOff);
        QVERIFY(d.toJson().contains("\"liveEnabled\": false"));
        QVERIFY(d.setLiveEnabled(app, true));
        QVERIFY(!d.toJson().contains("liveEnabled"));               // default isn't written
        // live tiles can't go into folders as folders, but can be in folders
        const QString a = d.pinApp(u"a"_s);
        QVERIFY(d.mergeTiles(clock, a));
    }

    void liveTilesOnLoad()
    {
        // the proposal's {"template": "clock"} form, bad feed ids, and live tiles without a feed
        const QByteArray json = R"({"format":"tessera-layout","version":1,"groups":[{"id":"g","tiles":[
            {"id":"a","type":"live","template":"clock","size":"wide","pos":[0,0]},
            {"id":"b","type":"live","feed":"../../x","size":"medium","pos":[0,2]},
            {"id":"c","type":"live","size":"medium","pos":[2,2]},
            {"id":"d","type":"live","feed":"com.example.mail","size":"medium","pos":[4,2]}]}]})";
        LayoutDocument d;
        QCOMPARE(LayoutDocument::fromJson(json, &d), LayoutDocument::LoadResult::Ok);
        QCOMPARE(d.findTile(u"a"_s)->feed, u"tessera.clock"_s);
        QVERIFY(!d.findTile(u"b"_s));                                // nothing to show: dropped
        QVERIFY(!d.findTile(u"c"_s));
        QCOMPARE(d.findTile(u"d"_s)->feed, u"com.example.mail"_s);
    }

    void groupFitsTilesInsideFolders()
    {
        LayoutDocument d;
        const QString big = d.pinApp(u"big"_s, TileSize::Large);
        const QString s1 = d.pinApp(u"s1"_s, TileSize::Small);
        const QString s2 = d.pinApp(u"s2"_s, TileSize::Small);
        d.mergeTiles(s2, s1);
        const QString f = d.groups.first().tiles.at(1).id;
        d.moveIntoFolder(big, f);                                  // only small tiles at the top level now
        QVERIFY(d.setGroupWidth(d.groups.first().id, 4));          // 4 fits the Large tile inside the folder
        d.setGroupWidth(d.groups.first().id, 2);
        QCOMPARE(d.groups.first().width, 4);
    }

    void folderTitle()
    {
        LayoutDocument d;
        const QString a = d.pinApp(u"a"_s);
        const QString b = d.pinApp(u"b"_s);
        QVERIFY(d.mergeTiles(b, a));
        const QString folder = d.groups.first().tiles.first().id;
        QVERIFY(d.setFolderTitle(folder, u"  Dev   tools "_s));
        QCOMPARE(d.findTile(folder)->title, u"Dev tools"_s);
        QVERIFY(!d.setFolderTitle(a, u"x"_s));                   // apps can't be renamed this way
        QVERIFY(!d.setFolderTitle(folder, u"Dev tools"_s));
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(folder)->title, u"Dev tools"_s);
        QVERIFY(d.setFolderTitle(folder, QString()));            // clear
        QVERIFY(d.findTile(folder)->title.isEmpty());
    }

    // Groups fit their tiles: empty columns on both sides go (manual tiles shift left).
    void manualPlacementPreview()
    {
        LayoutDocument d;
        Group g;
        g.id = u"g"_s;
        g.width = 6;
        Tile a; a.id = u"a"_s; a.type = u"app"_s; a.app = u"a.desktop"_s; a.size = TileSize::Medium; a.x = 0; a.y = 0;
        Tile b; b.id = u"b"_s; b.type = u"app"_s; b.app = u"b.desktop"_s; b.size = TileSize::Medium; b.x = 2; b.y = 0;
        Tile c; c.id = u"c"_s; c.type = u"app"_s; c.app = u"c.desktop"_s; c.size = TileSize::Small; c.x = 4; c.y = 0;
        g.tiles = {a, b, c};
        d.groups = {g};
        const LayoutDocument before = d;
        // c dropped onto a's cells: a is pushed down below it, b stays
        const auto p = previewPlacement(d, u"c"_s, u"g"_s, 0, 0);
        QCOMPARE(p.value(u"c"_s), QPoint(0, 0));
        QVERIFY2(p.value(u"a"_s).y() >= 1, "a moves out of the way");
        QCOMPARE(p.value(u"b"_s), QPoint(2, 0));
        QCOMPARE(d.groups, before.groups);                         // only a preview
        // into free space: nothing else moves
        const auto free = previewPlacement(d, u"c"_s, u"g"_s, 4, 1);
        QCOMPARE(free.value(u"a"_s), QPoint(0, 0));
        QCOMPARE(free.value(u"b"_s), QPoint(2, 0));
        QVERIFY(previewPlacement(d, u"nope"_s, u"g"_s, 0, 0).isEmpty());
        QVERIFY(previewPlacement(d, u"c"_s, QString(), 0, 0).isEmpty());
    }

    void groupsFitTheirTiles()
    {
        Group g;
        g.width = 16;
        Tile a = mk(u"a"_s, TileSize::Wide);   a.x = 2; a.y = 0;
        Tile b = mk(u"b"_s, TileSize::Wide);   b.x = 2; b.y = 2;
        Tile c = mk(u"c"_s, TileSize::Medium); c.x = 6; c.y = 4;
        g.tiles = {a, b, c};
        QVERIFY(fitGroupWidth(g, true));
        QCOMPARE(g.width, 6);                                     // cells 2..7 → 0..5
        QCOMPARE(QPoint(g.tiles[0].x, g.tiles[0].y), QPoint(0, 0));
        QCOMPARE(QPoint(g.tiles[1].x, g.tiles[1].y), QPoint(0, 2));
        QCOMPARE(QPoint(g.tiles[2].x, g.tiles[2].y), QPoint(4, 4)); // gaps between tiles stay
        QVERIFY(!fitGroupWidth(g, true));                          // already fitted: no change

        // one tile: the group is as wide as the tile
        Group one;
        one.width = 6;
        Tile f = mk(u"f"_s, TileSize::Medium); f.x = 3; f.y = 0;
        one.tiles = {f};
        fitGroupWidth(one, true);
        QCOMPARE(one.width, 2);
        QCOMPARE(one.tiles[0].x, 0);

        // automatic arrangement: trailing empty columns go; never below the standard width,
        // so new tiles still fill rows instead of stacking in a narrow column
        Group autoG;
        autoG.width = 14;
        Tile m = mk(u"m"_s, TileSize::Medium);
        Tile w = mk(u"w"_s, TileSize::Wide);
        autoG.tiles = {m, w};
        arrangeGroup(autoG, false, false);
        fitGroupWidth(autoG, false);
        QCOMPARE(autoG.width, LayoutDocument::DefaultGroupWidth);
        Tile l1 = mk(u"l1"_s, TileSize::Large), l2 = mk(u"l2"_s, TileSize::Large);
        autoG.width = 14;
        autoG.tiles = {l1, l2};
        arrangeGroup(autoG, false, false);
        fitGroupWidth(autoG, false);
        QCOMPARE(autoG.width, 8);                                  // two large tiles side by side
        QCOMPARE(autoG.tiles[0].x, 0);                             // auto tiles never move
        QCOMPARE(autoG.tiles[1].x, 4);

        Group empty;
        empty.width = 9;
        QVERIFY(!fitGroupWidth(empty, true));                      // empty groups are pruned elsewhere
    }

    void tileNameAndStyle()
    {
        LayoutDocument d;
        QStringList kids;
        const QString folder = makeFolder(d, &kids);
        const QString a = kids[0];                                   // inside the folder
        const QString b = d.pinApp(u"org.kde.konsole.desktop"_s);
        const QString clock = d.pinLive(u"tessera.clock"_s, TileSize::Wide);
        // names: every kind of tile, including tiles inside folders
        for (const QString &id : {a, folder, clock}) {
            QVERIFY2(d.setTileNameHidden(id, true), qPrintable(id));
            QVERIFY(!d.setTileNameHidden(id, true));                 // unchanged
            QVERIFY(d.findTile(id)->hideName);
        }
        QVERIFY(!d.setTileNameHidden(u"nope"_s, true));
        // styles: "" follows the menu; only the known ones are accepted
        for (const QString &st : {u"solid"_s, u"glass"_s, u"matte"_s, u"satin"_s}) {
            QVERIFY(d.setTileStyle(b, st));
            QCOMPARE(d.findTile(b)->style, st);
        }
        QVERIFY(!d.setTileStyle(b, u"satin"_s));
        QVERIFY(!d.setTileStyle(b, u"chrome"_s));
        QVERIFY(!d.setTileStyle(b, u"glass\"; x"_s));
        QVERIFY(d.setTileStyle(folder, u"glass"_s));
        // round trip
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QVERIFY(back.findTile(a)->hideName && back.findTile(folder)->hideName && back.findTile(clock)->hideName);
        QCOMPARE(back.findTile(b)->style, u"satin"_s);
        QCOMPARE(back.findTile(folder)->style, u"glass"_s);
        QVERIFY(back.groups == d.groups);
        // the file says "showName": false, and nothing when shown / following the menu
        QVERIFY(QByteArray(d.toJson()).replace(" ", "").contains("\"showName\":false"));
        QVERIFY(d.setTileNameHidden(a, false));
        QVERIFY(d.setTileStyle(b, QString()));
        LayoutDocument back2;
        LayoutDocument::fromJson(d.toJson(), &back2);
        QVERIFY(!back2.findTile(a)->hideName);
        QVERIFY(back2.findTile(b)->style.isEmpty());
        // hand-edited files: bad values ignored, not fatal
        const QByteArray bad = R"({"format":"tessera-layout","version":1,"groups":[{"id":"g","title":"","tiles":[
            {"id":"t1","type":"app","app":"org.kde.kate.desktop","size":"medium","pos":[0,0],"style":"chrome","showName":"no"}]}]})";
        LayoutDocument e;
        QCOMPARE(LayoutDocument::fromJson(bad, &e), LayoutDocument::LoadResult::Ok);
        QVERIFY(e.findTile(u"t1"_s)->style.isEmpty());
        QVERIFY(!e.findTile(u"t1"_s)->hideName);
    }

    void tileAppearance()
    {
        LayoutDocument d;
        const QString a = d.pinApp(u"org.kde.dolphin.desktop"_s);
        QVERIFY(d.setTileColor(a, u"#3366CC"_s));
        QCOMPARE(d.findTile(a)->color, u"#3366cc"_s);           // normalised
        QVERIFY(!d.setTileColor(a, u"#3366cc"_s));              // unchanged
        QVERIFY(!d.setTileColor(a, u"red; rm -rf"_s));          // rejected
        QVERIFY(!d.setTileColor(a, u"#12345"_s));
        QVERIFY(d.setTileColor(a, u"none"_s));                    // no background
        QCOMPARE(d.findTile(a)->color, u"none"_s);
        QVERIFY(d.setTileColor(a, u"clear"_s));                   // see-through glass
        QCOMPARE(d.findTile(a)->color, u"clear"_s);
        {
            LayoutDocument c;
            QCOMPARE(LayoutDocument::fromJson(d.toJson(), &c), LayoutDocument::LoadResult::Ok);
            QCOMPARE(c.findTile(a)->color, u"clear"_s);
        }
        QVERIFY(!d.setTileColor(a, u"CLEAR!"_s));
        QVERIFY(d.setTileColor(a, u"clearmatte"_s));                // clear with a matte grain
        QVERIFY(d.setTileColor(a, u"accent"_s));                    // the accent, whatever the default
        QCOMPARE(d.findTile(a)->color, u"accent"_s);
        QVERIFY(d.setTileColor(a, u"#3366cc"_s));
        QVERIFY(d.setTileImage(a, u"/home/u/Pictures/bg.png"_s));
        QCOMPARE(d.findTile(a)->image, u"/home/u/Pictures/bg.png"_s);
        QVERIFY(!d.setTileImage(a, u"relative/bg.png"_s));      // must be absolute local
        QVERIFY(!d.setTileImage(a, u"https://example.com/x.png"_s));
        QVERIFY(!d.setTileImage(a, QString(5000, u'a').prepend(u'/')));
        QVERIFY(!d.setTileImage(u"nope"_s, u"/x.png"_s));

        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.findTile(a)->color, u"#3366cc"_s);
        QCOMPARE(back.findTile(a)->image, u"/home/u/Pictures/bg.png"_s);

        QVERIFY(d.setTileColor(a, QString()));                 // reset to accent
        QVERIFY(d.setTileImage(a, QString()));                 // remove image
        QVERIFY(d.findTile(a)->color.isEmpty() && d.findTile(a)->image.isEmpty());
        QVERIFY(!d.toJson().contains("image"));
    }

    void tileImageValidatedOnLoad()
    {
        const QByteArray json = "{\"format\":\"tessera-layout\",\"version\":1,\"groups\":[{\"id\":\"g\",\"tiles\":["
            "{\"id\":\"a\",\"type\":\"app\",\"app\":\"a.desktop\",\"image\":\"http://evil/x.png\"},"
            "{\"id\":\"b\",\"type\":\"app\",\"app\":\"b.desktop\",\"image\":\"/ok.png\"}]}]}";
        LayoutDocument d;
        QCOMPARE(LayoutDocument::fromJson(json, &d), LayoutDocument::LoadResult::Ok);
        QVERIFY(d.findTile(u"a"_s)->image.isEmpty());
        QCOMPARE(d.findTile(u"b"_s)->image, u"/ok.png"_s);
        QVERIFY(!d.findTile(u"a"_s)->extra.contains(u"image"_s)); // not kept as an unknown key either
    }

    void rejects_data()
    {
        QTest::addColumn<QByteArray>("json");
        QTest::addColumn<int>("result");
        QTest::newRow("empty") << QByteArray("  ") << int(LayoutDocument::LoadResult::Empty);
        QTest::newRow("garbage") << QByteArray("{nope") << int(LayoutDocument::LoadResult::Malformed);
        QTest::newRow("array") << QByteArray("[]") << int(LayoutDocument::LoadResult::Malformed);
        QTest::newRow("wrong format") << QByteArray("{\"format\":\"x\",\"version\":1}") << int(LayoutDocument::LoadResult::Malformed);
        QTest::newRow("no version") << QByteArray("{\"format\":\"tessera-layout\"}") << int(LayoutDocument::LoadResult::Malformed);
        QTest::newRow("newer") << QByteArray("{\"format\":\"tessera-layout\",\"version\":99,\"groups\":[]}") << int(LayoutDocument::LoadResult::NewerVersion);
        QTest::newRow("truncated") << QByteArray("{\"format\":\"tessera-layout\",\"version\":1,\"groups\":[{\"tiles\":[{\"type\":\"app\",") << int(LayoutDocument::LoadResult::Malformed);
    }
    void rejects()
    {
        QFETCH(QByteArray, json);
        QFETCH(int, result);
        LayoutDocument d;
        QCOMPARE(int(LayoutDocument::fromJson(json, &d)), result);
        if (result == int(LayoutDocument::LoadResult::NewerVersion)) QVERIFY(d.readOnly);
    }

    void repairsAndSanitises()
    {
        const QByteArray json = "{\"format\":\"tessera-layout\",\"version\":1,\"groups\":[{\"id\":\"g\",\"tiles\":[             {\"id\":\"same\",\"type\":\"app\",\"app\":\"a.desktop\",\"size\":\"huge\",\"pos\":[99,-4],\"color\":\"red\",\"future\":42},             {\"id\":\"same\",\"type\":\"app\",\"app\":\"b.desktop\"},             {\"type\":\"app\"},             {\"type\":\"bogus\",\"app\":\"c.desktop\"},             {\"type\":\"folder\",\"children\":[]},             {\"type\":\"folder\",\"title\":\"F\",\"children\":[{\"type\":\"app\",\"app\":\"d.desktop\"},{\"type\":\"url\",\"url\":\"https://kde.org\"}]}         ]}]}";
        LayoutDocument d;
        QCOMPARE(LayoutDocument::fromJson(json, &d), LayoutDocument::LoadResult::Ok);
        const auto &tiles = d.groups.first().tiles;
        QCOMPARE(tiles.size(), 3);                      // app, app (re-id'd), folder
        QCOMPARE(tiles[0].size, TileSize::Medium);      // unknown size -> medium
        QCOMPARE(tiles[0].x, LayoutDocument::MaxGroupWidth - 1); // clamped on load...
        {
            QList<Tile> placed = tiles;                 // ...and to the group's width when placed
            const QString id0 = tiles[0].id;
            resolveCollisions(placed, id0, d.groups.first().width);
            QCOMPARE(at(placed, id0).x(), 6 - 2);
        }
        QCOMPARE(tiles[0].y, 0);
        QVERIFY(tiles[0].color.isEmpty());              // invalid colour dropped
        QCOMPARE(tiles[0].extra.value(u"future").toInt(), 42); // unknown key preserved
        QVERIFY(tiles[1].id != tiles[0].id);            // duplicate id repaired
        QCOMPARE(tiles[2].children.size(), 2);
        QVERIFY(d.toJson().contains("\"future\": 42"));
    }

    void unpinNestedDissolvesFolder()
    {
        LayoutDocument d;
        const QByteArray json = "{\"format\":\"tessera-layout\",\"version\":1,\"groups\":[{\"id\":\"g\",\"tiles\":[             {\"id\":\"f\",\"type\":\"folder\",\"pos\":[2,0],\"children\":[{\"id\":\"x\",\"type\":\"app\",\"app\":\"x.desktop\"},{\"id\":\"y\",\"type\":\"app\",\"app\":\"y.desktop\"}]}]}]}";
        QCOMPARE(LayoutDocument::fromJson(json, &d), LayoutDocument::LoadResult::Ok);
        QVERIFY(d.unpinKey(u"x.desktop"_s));
        QCOMPARE(d.groups.first().tiles.size(), 1);
        QCOMPARE(d.groups.first().tiles.first().id, u"y"_s); // folder dissolved into remaining tile
        QCOMPARE(d.groups.first().tiles.first().x, 2);       // keeps the folder's spot
    }

    void deepNestingIsBounded()
    {
        QByteArray inner = "{\"type\":\"app\",\"app\":\"leaf.desktop\"}";
        for (int i = 0; i < 40; ++i) inner = "{\"type\":\"folder\",\"children\":[" + inner + ",{\"type\":\"app\",\"app\":\"s.desktop\"}]}";
        LayoutDocument d;
        QCOMPARE(LayoutDocument::fromJson("{\"format\":\"tessera-layout\",\"version\":1,\"groups\":[{\"tiles\":[" + inner + "]}]}", &d),
                 LayoutDocument::LoadResult::Ok);
        QVERIFY(d.tileCount() < 40);  // cut at MaxDepth, no crash
    }

    void reflowAlignment()
    {
        QList<Tile> t;
        auto add = [&](TileSize s) { Tile x; x.id = QString::number(t.size()); x.type = u"app"_s; x.app = x.id; x.size = s; t << x; };
        add(TileSize::Medium); add(TileSize::Small); add(TileSize::Small); add(TileSize::Wide); add(TileSize::Small);
        reflowGroup(t);
        QCOMPARE(QPoint(t[0].x, t[0].y), QPoint(0, 0));
        QCOMPARE(QPoint(t[1].x, t[1].y), QPoint(2, 0));
        QCOMPARE(QPoint(t[2].x, t[2].y), QPoint(3, 0));
        QCOMPARE(QPoint(t[3].x, t[3].y), QPoint(0, 2)); // wide can't start at x=2..4 in row 0 (4 cols needed)
        QCOMPARE(QPoint(t[4].x, t[4].y), QPoint(4, 0)); // small backfills the gap
        QVERIFY(isValidPlacement(t));
    }

    void reflowRandomInvariants()
    {
        auto *rng = QRandomGenerator::global();
        for (int round = 0; round < 300; ++round) {
            QList<Tile> t;
            const int n = rng->bounded(1, 40);
            for (int i = 0; i < n; ++i) {
                Tile x; x.id = QString::number(i); x.type = u"app"_s; x.app = x.id;
                x.size = TileSize(rng->bounded(4));
                t << x;
            }
            reflowGroup(t);
            QVERIFY2(isValidPlacement(t), qPrintable(QString::number(round)));
            QCOMPARE(t.size(), n);
        }
    }

    static QStringList leaves(const LayoutDocument &d)
    {
        QStringList out;
        std::function<void(const QList<Tile> &)> walk = [&](const QList<Tile> &ts) {
            for (const Tile &t : ts) { if (t.children.isEmpty()) out << t.key(); else walk(t.children); }
        };
        for (const Group &g : d.groups) walk(g.tiles);
        out.sort();
        return out;
    }
    static LayoutDocument fiveApps()
    {
        LayoutDocument d;
        for (const char *a : {"a", "b", "c", "d", "e"}) d.pinApp(QString::fromLatin1(a));
        for (Group &g : d.groups) reflowGroup(g.tiles);
        return d;
    }
    static QString idOf(const LayoutDocument &d, const QString &key)
    {
        QString id;
        std::function<void(const QList<Tile> &)> walk = [&](const QList<Tile> &ts) {
            for (const Tile &t : ts) { if (t.key() == key) id = t.id; walk(t.children); }
        };
        for (const Group &g : d.groups) walk(g.tiles);
        return id;
    }

    void mergeCreatesFolderAtTargetSpot()
    {
        LayoutDocument d = fiveApps();
        const Tile target = *d.findTile(idOf(d, u"b"_s));
        QVERIFY(d.mergeTiles(idOf(d, u"a"_s), idOf(d, u"b"_s)));
        const auto &tiles = d.groups.first().tiles;
        QCOMPARE(tiles.size(), 4);
        const Tile *folder = nullptr;
        for (const Tile &t : tiles) if (t.type == u"folder") folder = &t;
        QVERIFY(folder);
        QCOMPARE(folder->x, target.x);
        QCOMPARE(folder->children.size(), 2);
        QCOMPARE(folder->children[0].key(), u"b"_s); // target first, dragged second
        // drop a third onto the folder
        QVERIFY(d.mergeTiles(idOf(d, u"c"_s), folder->id));
        QCOMPARE(d.findTile(folder->id)->children.size(), 3);
        QCOMPARE(leaves(d), QStringList({u"a"_s, u"b"_s, u"c"_s, u"d"_s, u"e"_s}));
    }

    void folderRules()
    {
        LayoutDocument d = fiveApps();
        QVERIFY(d.mergeTiles(idOf(d, u"a"_s), idOf(d, u"b"_s)));
        const QString folder = d.parentFolderOf(idOf(d, u"a"_s));
        QVERIFY(!folder.isEmpty());
        QVERIFY(!d.mergeTiles(folder, idOf(d, u"c"_s)));            // folder onto tile: rejected
        QVERIFY(!d.moveIntoFolder(idOf(d, u"a"_s), folder));         // already inside: no-op
        QVERIFY(!d.mergeTiles(idOf(d, u"c"_s), idOf(d, u"c"_s)));    // onto itself
        // dragging a child onto its sibling: old folder dissolves, a new one is made
        QVERIFY(d.mergeTiles(idOf(d, u"a"_s), idOf(d, u"b"_s)));
        QCOMPARE(leaves(d), QStringList({u"a"_s, u"b"_s, u"c"_s, u"d"_s, u"e"_s}));
        // child dragged out to the group: folder dissolves into the remaining tile
        QVERIFY(d.moveTile(idOf(d, u"a"_s), d.groups.first().id, QString()));
        for (const Tile &t : d.groups.first().tiles) QVERIFY(t.type != u"folder");
        QCOMPARE(leaves(d), QStringList({u"a"_s, u"b"_s, u"c"_s, u"d"_s, u"e"_s}));
    }

    void moveToNewGroupAndBack()
    {
        LayoutDocument d = fiveApps();
        QVERIFY(d.moveTile(idOf(d, u"e"_s), QString(), QString()));
        QCOMPARE(d.groups.size(), 2);
        QCOMPARE(d.groups.last().tiles.first().key(), u"e"_s);
        QVERIFY(d.moveTile(idOf(d, u"e"_s), d.groups.first().id, idOf(d, u"a"_s)));
        QCOMPARE(d.groups.first().tiles.first().key(), u"e"_s);
    }

    void groupsColumnsTitlesAndMoves()
    {
        LayoutDocument d = fiveApps();
        const QString g0 = d.groups.first().id;
        // new group lands at the bottom of the requested column
        QVERIFY(d.moveTile(idOf(d, u"e"_s), QString(), QString(), 1));
        QCOMPARE(d.groups.size(), 2);
        QCOMPARE(d.groups.last().column, 1);
        const QString g1 = d.groups.last().id;
        QVERIFY(d.moveTile(idOf(d, u"d"_s), QString(), QString(), 0));   // second group in column 0
        QCOMPARE(d.groups.size(), 3);
        QCOMPARE(d.groups[1].column, 0);                                 // inserted after g0, before g1
        QCOMPARE(d.groups[2].id, g1);
        const QString g2 = d.groups[1].id;
        // titles
        QVERIFY(d.setGroupTitle(g0, u"  Work   stuff "_s));
        QCOMPARE(d.groups.first().title, u"Work stuff"_s);
        QVERIFY(!d.setGroupTitle(g0, u"Work stuff"_s));
        QVERIFY(!d.setGroupTitle(u"nope"_s, u"x"_s));
        // move g2 above g0, then to the bottom of column 1
        QVERIFY(d.moveGroup(g2, 0, g0));
        QCOMPARE(d.groups.first().id, g2);
        QVERIFY(d.moveGroup(g2, 1, QString()));
        QCOMPARE(d.groups.last().id, g2);
        QCOMPARE(d.groups.last().column, 1);
        QVERIFY(!d.moveGroup(g2, 1, g2));
        // column + title survive JSON
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
        QCOMPARE(back.groups.last().column, 1);
        QCOMPARE(back.groups.first().title, u"Work stuff"_s);
        QCOMPARE(leaves(back), QStringList({u"a"_s, u"b"_s, u"c"_s, u"d"_s, u"e"_s}));
    }

    void emptyGroupsAndFoldersDisappear()
    {
        LayoutDocument d = fiveApps();
        // named group emptied by dragging its only tile away -> gone
        QVERIFY(d.moveTile(idOf(d, u"e"_s), QString(), QString(), 1));
        const QString named = d.groups.last().id;
        QVERIFY(d.setGroupTitle(named, u"Games"_s));
        QVERIFY(d.moveTile(idOf(d, u"e"_s), d.groups.first().id, QString()));
        for (const Group &g : d.groups) QVERIFY(g.id != named);
        // named group emptied by unpinning -> gone
        QVERIFY(d.moveTile(idOf(d, u"d"_s), QString(), QString(), 2));
        d.setGroupTitle(d.groups.last().id, u"Work"_s);
        QVERIFY(d.unpinKey(u"d"_s));
        QCOMPARE(d.groups.size(), 1);
        // folder emptied tile by tile -> becomes a tile, then disappears with its last tile
        QVERIFY(d.mergeTiles(idOf(d, u"a"_s), idOf(d, u"b"_s)));
        QVERIFY(d.removeTile(idOf(d, u"a"_s)));
        for (const Tile &t : d.groups.first().tiles) QVERIFY(t.type != u"folder");
        // loading a file with an empty named group and an empty folder drops both
        LayoutDocument f;
        LayoutDocument::fromJson("{\"format\":\"tessera-layout\",\"version\":1,\"groups\":[{\"title\":\"Empty\",\"tiles\":[]},"
                                 "{\"tiles\":[{\"type\":\"app\",\"app\":\"x\"}]}]}", &f);
        f.pruneEmpty();
        QCOMPARE(f.groups.size(), 1);
    }

    void manualPlacementPushesDown()
    {
        LayoutDocument d = fiveApps();
        const QString g = d.groups.first().id;
        // a,b,c at row 0 (medium, x 0/2/4); drop e onto a's spot
        QVERIFY(d.placeTile(idOf(d, u"e"_s), g, 0, 0));
        const Tile *e = d.findTile(idOf(d, u"e"_s));
        QCOMPARE(QPoint(e->x, e->y), QPoint(0, 0));
        QVERIFY(isValidPlacement(d.groups.first().tiles));
        // gaps allowed: drop far below
        QVERIFY(d.placeTile(idOf(d, u"d"_s), g, 4, 12));
        QCOMPARE(d.findTile(idOf(d, u"d"_s))->y, 12);
        // x is clamped so a medium tile fits
        QVERIFY(d.placeTile(idOf(d, u"c"_s), g, 5, 20));
        QCOMPARE(d.findTile(idOf(d, u"c"_s))->x, 4);
        QVERIFY(isValidPlacement(d.groups.first().tiles));
    }

    void randomOperationsNeverLoseTiles()
    {
        auto *rng = QRandomGenerator::global();
        for (int round = 0; round < 200; ++round) {
            LayoutDocument d;
            QStringList keys;
            for (int i = 0; i < 12; ++i) { keys << QString::number(i); d.pinApp(keys.last(), TileSize(rng->bounded(4))); }
            keys.sort();
            for (int step = 0; step < 40; ++step) {
                QStringList ids;
                std::function<void(const QList<Tile> &)> walk = [&](const QList<Tile> &ts) { for (const Tile &t : ts) { ids << t.id; walk(t.children); } };
                QStringList groupIds{QString()};
                for (const Group &g : d.groups) { walk(g.tiles); groupIds << g.id; }
                const QString a = ids.at(rng->bounded(int(ids.size())));
                const QString b = ids.at(rng->bounded(int(ids.size())));
                const QString g = groupIds.at(rng->bounded(int(groupIds.size())));
                if (rng->bounded(5) == 0 && d.groups.size() > 1) {
                    d.moveGroup(d.groups.at(rng->bounded(int(d.groups.size()))).id, rng->bounded(4),
                                rng->bounded(2) ? d.groups.at(rng->bounded(int(d.groups.size()))).id : QString());
                }
                if (rng->bounded(4) == 0) d.moveTileUnder(a, b);
                if (rng->bounded(5) == 0) d.moveInFolder(a, b, rng->bounded(2) ? QString() : ids.at(rng->bounded(int(ids.size()))));
                if (rng->bounded(5) == 0) d.placeInFolder(a, b, rng->bounded(8), rng->bounded(8));
                if (rng->bounded(5) == 0) d.setFolderArrangement(b, QStringList{QString(), u"auto"_s, u"manual"_s}.at(rng->bounded(3)));
                if (rng->bounded(6) == 0) d.setGroupWidth(g, rng->bounded(1, 12));
                if (rng->bounded(6) == 0) d.resizeTile(a, TileSize(rng->bounded(4)));
                d.pruneEmpty();
                switch (rng->bounded(4)) {
                case 0: d.mergeTiles(a, b); break;
                case 1: d.moveIntoFolder(a, b); break;
                case 2: d.moveTile(a, g, rng->bounded(2) ? b : QString(), rng->bounded(4)); break;
                case 3: d.placeTile(a, g, rng->bounded(7), rng->bounded(20), rng->bounded(4)); break;
                }
                QCOMPARE(leaves(d), keys);
                for (const Group &gr : d.groups) {
                    QVERIFY(!gr.tiles.isEmpty());   // no empty groups left behind
                    QList<Tile> placed = gr.tiles;  // auto reflow (with "under" anchors) never overlaps
                    QVERIFY(gr.width >= 1 && gr.width <= LayoutDocument::MaxGroupWidth);
                    for (const Tile &t : gr.tiles) QVERIFY(t.w() <= gr.width);   // widest tile always fits
                    reflowGroup(placed, gr.width, rng->bounded(2));
                    QVERIFY(isValidPlacement(placed, gr.width));
                    Group arranged = gr;                                   // folders too, in either menu mode
                    arrangeGroup(arranged, rng->bounded(2), rng->bounded(2));
                    std::function<void(const QList<Tile> &)> check = [&](const QList<Tile> &ts) {
                        QVERIFY(isValidPlacement(ts, gr.width));
                        for (const Tile &t : ts) if (!t.children.isEmpty()) check(t.children);
                    };
                    check(arranged.tiles);
                }
            }
            // serialisation round-trip still valid
            LayoutDocument back;
            QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
            QCOMPARE(leaves(back), keys);
        }
    }
};

QTEST_GUILESS_MAIN(TestLayoutDocument)
#include "tst_layoutdocument.moc"
