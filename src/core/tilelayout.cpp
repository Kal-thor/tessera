// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "tilelayout.h"

#include <QHash>
#include <QSet>

namespace Tessera
{
namespace
{
quint64 cellKey(int x, int y) { return (quint64(quint32(y)) << 32) | quint32(x); }

bool fits(const QSet<quint64> &occ, int x, int y, int w, int h, int cols)
{
    if (x < 0 || y < 0 || x + w > cols) return false;
    for (int r = y; r < y + h; ++r)
        for (int c = x; c < x + w; ++c)
            if (occ.contains(cellKey(c, r))) return false;
    return true;
}
}

void reflowGroup(QList<Tile> &tiles, int columns, bool cellAligned)
{
    QSet<quint64> occ;
    QHash<QString, const Tile *> done; // already placed, for "under" anchors
    for (Tile &t : tiles) {
        const int w = std::min(t.w(), columns), h = t.h();
        const int ax = cellAligned ? 1 : std::min(w, 2), ay = cellAligned ? 1 : std::min(h, 2);
        bool placed = false;
        if (const Tile *a = t.under.isEmpty() ? nullptr : done.value(t.under)) {
            // directly below the anchor, lined up with it (shifted left if too wide)
            const int x = std::clamp(a->x, 0, std::max(0, columns - w));
            for (int y = a->y + a->h(); !placed && y < 100000; ++y) {
                if (fits(occ, x, y, w, h, columns)) {
                    t.x = x;
                    t.y = y;
                    placed = true;
                }
            }
        }
        for (int y = 0; !placed && y < 100000; y += ay) {
            for (int x = 0; x + w <= columns; x += ax) {
                if (fits(occ, x, y, w, h, columns)) {
                    t.x = x;
                    t.y = y;
                    placed = true;
                    break;
                }
            }
        }
        for (int r = t.y; r < t.y + h; ++r)
            for (int c = t.x; c < t.x + w; ++c)
                occ.insert(cellKey(c, r));
        done.insert(t.id, &t);
    }
}

int groupRows(const QList<Tile> &tiles)
{
    int rows = 0;
    for (const Tile &t : tiles) rows = std::max(rows, t.y + t.h());
    return rows;
}

bool isValidPlacement(const QList<Tile> &tiles, int columns)
{
    QSet<quint64> occ;
    for (const Tile &t : tiles) {
        if (t.x < 0 || t.y < 0 || t.x + t.w() > columns) return false;
        for (int r = t.y; r < t.y + t.h(); ++r)
            for (int c = t.x; c < t.x + t.w(); ++c) {
                if (occ.contains(cellKey(c, r))) return false;
                occ.insert(cellKey(c, r));
            }
    }
    return true;
}

static bool overlaps(const Tile &a, const Tile &b)
{
    return a.x < b.x + b.w() && b.x < a.x + a.w() && a.y < b.y + b.h() && b.y < a.y + a.h();
}

void resolveCollisions(QList<Tile> &tiles, const QString &fixedId, int columns)
{
    for (Tile &t : tiles) {
        t.x = std::clamp(t.x, 0, std::max(0, columns - t.w()));
        t.y = std::max(0, t.y);
    }
    // fixed tile first, then top-to-bottom; each later tile moves below anything it hits
    std::stable_sort(tiles.begin(), tiles.end(), [&](const Tile &a, const Tile &b) {
        if ((a.id == fixedId) != (b.id == fixedId)) return a.id == fixedId;
        return a.y != b.y ? a.y < b.y : a.x < b.x;
    });
    for (int i = 1; i < tiles.size(); ++i) {
        bool moved = true;
        while (moved) {
            moved = false;
            for (int j = 0; j < i; ++j) {
                if (overlaps(tiles[i], tiles[j])) {
                    tiles[i].y = tiles[j].y + tiles[j].h();
                    moved = true;
                }
            }
        }
    }
    sortByPosition(tiles);
}

void sortByPosition(QList<Tile> &tiles)
{
    std::stable_sort(tiles.begin(), tiles.end(), [](const Tile &a, const Tile &b) {
        return a.y != b.y ? a.y < b.y : a.x < b.x;
    });
}

QHash<QString, QPoint> previewPositions(const LayoutDocument &doc, const QString &tileId, const QString &groupId,
                                        const QString &beforeId, const QString &underId, bool cellAligned)
{
    LayoutDocument copy = doc;
    const bool ok = underId.isEmpty() ? copy.moveTile(tileId, groupId, beforeId) : copy.moveTileUnder(tileId, underId);
    QHash<QString, QPoint> out;
    if (!ok) return out;
    for (Group &g : copy.groups) {
        reflowGroup(g.tiles, g.width, cellAligned);
        for (const Tile &t : g.tiles) out.insert(t.id, QPoint(t.x, t.y));
    }
    return out;
}

QHash<QString, QPoint> previewPlacement(const LayoutDocument &doc, const QString &tileId, const QString &groupId, int x, int y)
{
    LayoutDocument copy = doc;
    QHash<QString, QPoint> out;
    if (groupId.isEmpty() || !copy.placeTile(tileId, groupId, x, y)) return out;
    for (const Group &g : copy.groups)
        for (const Tile &t : g.tiles) out.insert(t.id, QPoint(t.x, t.y));
    return out;
}

QPoint firstFreeCell(const QList<Tile> &tiles, int w, int h, int columns)
{
    QSet<quint64> occ;
    for (const Tile &t : tiles)
        for (int r = t.y; r < t.y + t.h() && r < 100000; ++r)
            for (int c = t.x; c < t.x + t.w(); ++c) occ.insert(cellKey(c, r));
    w = std::min(w, columns);
    for (int y = 0; y < 100000; ++y)
        for (int x = 0; x + w <= columns; ++x)
            if (fits(occ, x, y, w, h, columns)) return {x, y};
    return {0, groupRows(tiles)};
}

static void arrangeFolders(QList<Tile> &tiles, int width, bool manual, bool cellAligned)
{
    for (Tile &t : tiles) {
        if (t.children.isEmpty()) continue;
        const bool folderManual = t.arrange.isEmpty() ? manual : t.arrange == u"manual";
        const int columns = t.folderColumns(width);
        if (folderManual) {
            resolveCollisions(t.children, {}, columns);
        } else {
            reflowGroup(t.children, columns, cellAligned);
        }
        arrangeFolders(t.children, columns, manual, cellAligned);
    }
}

void arrangeGroup(Group &g, bool manual, bool cellAligned)
{
    if (manual) {
        resolveCollisions(g.tiles, {}, g.width);
    } else {
        reflowGroup(g.tiles, g.width, cellAligned);
    }
    arrangeFolders(g.tiles, g.width, manual, cellAligned);
}

bool fitGroupWidth(Group &g, bool manual)
{
    if (g.tiles.isEmpty()) return false;
    int left = LayoutDocument::MaxGroupWidth, right = 0;
    for (const Tile &t : g.tiles) {
        left = std::min(left, t.x);
        right = std::max(right, t.x + t.w());
    }
    bool changed = false;
    if (manual && left > 0) {
        for (Tile &t : g.tiles) t.x -= left;
        right -= left;
        changed = true;
    }
    int width = std::clamp(right, 1, LayoutDocument::MaxGroupWidth);
    if (!manual) width = std::max(width, std::min(g.width, int(LayoutDocument::DefaultGroupWidth)));
    if (width != g.width) {
        g.width = width;
        changed = true;
    }
    return changed;
}
}
