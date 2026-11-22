// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QList>
#include <QStringList>
#include <QUrl>

#include "layoutdocument.h"

namespace Tessera::KickoffFavorites {
inline constexpr int MaxItems = 100;

// one favourite: an app (desktop id) or a local file/folder
struct Item {
    QString app;
    QUrl url;
};

// Kickoff's favourites are Plasma activity "linked resources" ("applications:<id>.desktop",
// or a local path / file:// URL); the order Kickoff shows is a separate list of the same
// strings. Returns them in that order, then any not in it; invalid, non-local, relative
// and duplicate entries dropped; at most MaxItems.
QList<Item> ordered(const QStringList &linked, const QStringList &ordering);

struct Result {
    QString groupId;        // "" when nothing was added
    int added = 0;
    int alreadyPinned = 0;
};
// Adds the ones not pinned yet as small tiles in a new group under the last group.
Result addGroup(LayoutDocument &doc, const QList<Item> &items, const QString &title);
}
