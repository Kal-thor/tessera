// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "kickofffavorites.h"

#include <QDir>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace Tessera::KickoffFavorites {

// "" when the resource isn't usable; else "app:<id>.desktop" or "file:<absolute clean path>"
static QString keyOf(const QString &resource, Item *item = nullptr)
{
    static const QRegularExpression appRe(u"^applications:([A-Za-z0-9_][A-Za-z0-9_.+-]{0,200})$"_s);
    const auto m = appRe.match(resource);
    if (m.hasMatch()) {
        QString id = m.captured(1);
        if (!id.endsWith(u".desktop"_s)) id += u".desktop"_s;
        if (item) *item = Item{id, {}};
        return u"app:"_s + id;
    }
    QString path;
    if (resource.startsWith(u'/')) {
        path = resource;
    } else {
        path = QUrl(resource, QUrl::StrictMode).toLocalFile();   // "" for anything not file://
    }
    if (path.size() > 4096 || QDir::cleanPath(path) != path || !path.startsWith(u'/')) return {};
    if (item) *item = Item{{}, QUrl::fromLocalFile(path)};
    return u"file:"_s + path;
}

QList<Item> ordered(const QStringList &linked, const QStringList &ordering)
{
    QStringList linkedKeys;
    QList<Item> linkedItems;
    for (const QString &r : linked) {
        Item item;
        const QString k = keyOf(r, &item);
        if (k.isEmpty() || linkedKeys.contains(k)) continue;
        linkedKeys << k;
        linkedItems << item;
        if (linkedKeys.size() >= MaxItems * 2) break;
    }
    QList<Item> out;
    QStringList used;
    for (const QString &r : ordering) {
        const QString k = keyOf(r);
        const int at = linkedKeys.indexOf(k);
        if (at < 0 || used.contains(k)) continue;
        used << k;
        out << linkedItems[at];
        if (out.size() >= MaxItems) return out;
    }
    for (int i = 0; i < linkedKeys.size() && out.size() < MaxItems; ++i) {
        if (!used.contains(linkedKeys[i])) out << linkedItems[i];
    }
    return out;
}

Result addGroup(LayoutDocument &doc, const QList<Item> &items, const QString &title)
{
    Result r;
    QList<Tile> tiles;
    QStringList keys;
    for (const Item &i : items) {
        Tile t;
        t.size = TileSize::Small;
        if (!i.app.isEmpty()) {
            t.type = u"app"_s;
            t.app = i.app;
        } else if (i.url.isValid() && i.url.isLocalFile()) {
            t.type = u"url"_s;
            t.url = i.url;
        } else {
            continue;
        }
        if (doc.isPinned(t.key())) {
            ++r.alreadyPinned;
            continue;
        }
        if (keys.contains(t.key())) continue;
        keys << t.key();
        tiles << t;
    }
    r.added = int(tiles.size());
    r.groupId = doc.addGroupWith(title, tiles);
    return r;
}
}
