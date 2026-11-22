// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include "layoutdocument.h"
#include <QHash>
#include <QPoint>

namespace Tessera
{
// Auto-reflow for one group (6 cells wide): first fit in list order. Tiles snap
// to a lattice of min(size, 2) so medium tiles sit on 2x2 blocks and small
// tiles backfill them (as in the original Start menu). Rewrites x/y.
// cellAligned: tiles go to any free cell (no 2x2 blocks), for single-cell mode.
void reflowGroup(QList<Tile> &tiles, int columns = 6, bool cellAligned = false);
// Manual placement: keep tiles where they are; anything overlapping is pushed
// straight down (cascading). `fixedId` (if any) wins over the others.
void resolveCollisions(QList<Tile> &tiles, const QString &fixedId = {}, int columns = 6);
// Sort by visual position (row, then column): used when switching manual -> auto.
void sortByPosition(QList<Tile> &tiles);
// Rows used by a placed group.
int groupRows(const QList<Tile> &tiles);
// Live drag preview (Automatic arrangement): where every top-level tile would be if
// `tileId` were moved before `beforeId` in `groupId` (or stacked under `underId` when
// set), using the same operations and reflow as the real drop. Works on a copy; returns
// an empty map if the move isn't possible.
// Manual placement: where every tile would be if `tileId` were placed at (x, y) in `groupId`
// now (tiles it lands on are pushed down). Empty if the placement would change nothing.
QHash<QString, QPoint> previewPlacement(const LayoutDocument &doc, const QString &tileId, const QString &groupId, int x, int y);
QHash<QString, QPoint> previewPositions(const LayoutDocument &doc, const QString &tileId, const QString &groupId,
                                        const QString &beforeId, const QString &underId, bool cellAligned = false);
// Arranges one group the way the menu shows it: the group in Automatic or Manual
// arrangement, and each folder in its own mode ("" follows the menu).
void arrangeGroup(Group &g, bool manual, bool cellAligned);
// Fit the group's width to its tiles (after arranging). Manual: empty columns on both sides go
// (tiles shift left, gaps between them stay). Automatic: trailing empty columns go, but not
// below the standard width, so new tiles keep filling rows. Returns true if anything changed.
bool fitGroupWidth(Group &g, bool manual);
// First free top-left cell (row by row) for a w x h tile among already-placed tiles.
QPoint firstFreeCell(const QList<Tile> &tiles, int w, int h, int columns = 6);
// True if no two tiles overlap and all are inside the columns.
bool isValidPlacement(const QList<Tile> &tiles, int columns = 6);
}
