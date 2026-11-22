// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "layoutdocument.h"

#include <climits>
#include "feedvalidator.h"
#include "tilelayout.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QUuid>
#include <functional>

namespace Tessera
{
int tileWidth(TileSize s)
{
    switch (s) {
    case TileSize::Small: return 1;
    case TileSize::Medium: return 2;
    case TileSize::Wide: return 4;
    case TileSize::Large: return 4;
    }
    return 2;
}

int tileHeight(TileSize s)
{
    switch (s) {
    case TileSize::Small: return 1;
    case TileSize::Medium: return 2;
    case TileSize::Wide: return 2;
    case TileSize::Large: return 4;
    }
    return 2;
}

QString sizeToString(TileSize s)
{
    switch (s) {
    case TileSize::Small: return QStringLiteral("small");
    case TileSize::Medium: return QStringLiteral("medium");
    case TileSize::Wide: return QStringLiteral("wide");
    case TileSize::Large: return QStringLiteral("large");
    }
    return QStringLiteral("medium");
}

bool sizeFromString(const QString &s, TileSize *out)
{
    static const QHash<QString, TileSize> map{{QStringLiteral("small"), TileSize::Small},
                                              {QStringLiteral("medium"), TileSize::Medium},
                                              {QStringLiteral("wide"), TileSize::Wide},
                                              {QStringLiteral("large"), TileSize::Large}};
    auto it = map.find(s);
    if (it == map.end()) {
        return false;
    }
    *out = it.value();
    return true;
}

QString Tile::key() const
{
    if (type == u"app") {
        return app;
    }
    if (type == u"url") {
        return url.toString();
    }
    return {};
}

QString LayoutDocument::newId()
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

namespace
{
const QSet<QString> kTileKeys{QStringLiteral("id"), QStringLiteral("type"), QStringLiteral("app"), QStringLiteral("url"),
                              QStringLiteral("title"), QStringLiteral("icon"), QStringLiteral("size"), QStringLiteral("pos"),
                              QStringLiteral("color"), QStringLiteral("image"), QStringLiteral("under"), QStringLiteral("arrange"), QStringLiteral("children"), QStringLiteral("width"), QStringLiteral("height"),
                              QStringLiteral("feed"), QStringLiteral("liveEnabled"), QStringLiteral("template"),
                              QStringLiteral("showName"), QStringLiteral("style")};
const QSet<QString> kGroupKeys{QStringLiteral("id"), QStringLiteral("title"), QStringLiteral("tiles"), QStringLiteral("column"), QStringLiteral("width")};

QString cleanString(const QJsonValue &v, int maxLen)
{
    return v.toString().left(maxLen);
}

// "#rrggbb", "accent", "clear" (colourless glass), "clearmatte" (clear with grain) or "none" (no background).
bool isColor(const QString &s)
{
    static const QRegularExpression re(QStringLiteral("^#[0-9a-fA-F]{6}$"));
    return s == u"clear" || s == u"clearmatte" || s == u"none" || s == u"accent" || re.match(s).hasMatch();
}

// Parses a tile; returns false only for tiles that must be dropped.
bool parseTile(const QJsonObject &o, int depth, int *budget, Tile *t, QSet<QString> *ids)
{
    if (depth > LayoutDocument::MaxDepth || --(*budget) < 0) {
        return false;
    }
    t->type = o.value(u"type").toString();
    if (t->type != u"app" && t->type != u"url" && t->type != u"folder" && t->type != u"live") {
        return false;
    }
    t->id = cleanString(o.value(u"id"), 64);
    if (t->id.isEmpty() || ids->contains(t->id)) {
        t->id = LayoutDocument::newId(); // repair missing/duplicate ids instead of failing
    }
    ids->insert(t->id);
    t->app = cleanString(o.value(u"app"), 512);
    t->title = cleanString(o.value(u"title"), 200);
    t->icon = cleanString(o.value(u"icon"), 512);
    if (o.contains(u"url")) {
        t->url = QUrl(o.value(u"url").toString().left(4096));
    }
    if (t->type == u"app" && t->app.isEmpty()) {
        return false;
    }
    if (t->type == u"url" && !t->url.isValid()) {
        return false;
    }
    if (t->type == u"live") {
        // {"template": "clock"} was the proposal's form of the built-in clock
        const QString feed = o.contains(u"feed") ? o.value(u"feed").toString()
                           : o.value(u"template").toString() == u"clock" ? QStringLiteral("tessera.clock") : QString();
        if (!Tessera::isValidFeedId(feed)) return false;   // nothing it could ever show
        t->feed = feed;
    }
    t->liveOff = o.value(u"liveEnabled").isBool() && !o.value(u"liveEnabled").toBool();
    t->hideName = o.value(u"showName").isBool() && !o.value(u"showName").toBool();
    if (LayoutDocument::isValidStyle(o.value(u"style").toString())) t->style = o.value(u"style").toString();
    if (!sizeFromString(o.value(u"size").toString(), &t->size)) {
        t->size = TileSize::Medium;
    }
    const QJsonArray pos = o.value(u"pos").toArray();
    if (pos.size() == 2) {
        t->x = std::clamp(pos.at(0).toInt(), 0, LayoutDocument::MaxGroupWidth - 1);
        t->y = std::clamp(pos.at(1).toInt(), 0, 10000);
    }
    const QString color = o.value(u"color").toString();
    if (isColor(color)) {
        t->color = color.toLower();
    }
    const QString image = o.value(u"image").toString();
    if (LayoutDocument::isValidImagePath(image)) {
        t->image = image;
    }
    t->under = cleanString(o.value(u"under"), 64);
    const QString arrange = o.value(u"arrange").toString();
    if (t->type == u"folder" && (arrange == u"auto" || arrange == u"manual")) t->arrange = arrange;
    if (t->type == u"folder" && o.value(u"width").isDouble()) {
        t->width = std::clamp(o.value(u"width").toInt(), 0, int(LayoutDocument::MaxGroupWidth));
    }
    if (t->type == u"folder" && o.value(u"height").isDouble()) {
        const double hgt = o.value(u"height").toDouble();
        t->height = hgt >= LayoutDocument::MaxFolderRows ? int(LayoutDocument::MaxFolderRows) : std::max(0, int(hgt));
    }
    if (t->type == u"folder") {
        const QJsonArray kids = o.value(u"children").toArray();
        for (const QJsonValue &k : kids) {
            Tile child;
            if (k.isObject() && parseTile(k.toObject(), depth + 1, budget, &child, ids)) {
                t->children << child;
            }
        }
        if (t->children.isEmpty()) {
            return false;
        }
    }
    for (auto it = o.begin(); it != o.end(); ++it) {
        if (!kTileKeys.contains(it.key())) {
            t->extra.insert(it.key(), it.value());
        }
    }
    return true;
}

QJsonObject tileToJson(const Tile &t)
{
    QJsonObject o = t.extra;
    o.insert(QStringLiteral("id"), t.id);
    o.insert(QStringLiteral("type"), t.type);
    if (!t.app.isEmpty()) o.insert(QStringLiteral("app"), t.app);
    if (t.url.isValid()) o.insert(QStringLiteral("url"), t.url.toString());
    if (!t.title.isEmpty()) o.insert(QStringLiteral("title"), t.title);
    if (!t.icon.isEmpty()) o.insert(QStringLiteral("icon"), t.icon);
    o.insert(QStringLiteral("size"), sizeToString(t.size));
    o.insert(QStringLiteral("pos"), QJsonArray{t.x, t.y});
    if (!t.color.isEmpty()) o.insert(QStringLiteral("color"), t.color);
    if (!t.image.isEmpty()) o.insert(QStringLiteral("image"), t.image);
    if (!t.under.isEmpty()) o.insert(QStringLiteral("under"), t.under);
    if (!t.arrange.isEmpty()) o.insert(QStringLiteral("arrange"), t.arrange);
    if (t.width > 0) o.insert(QStringLiteral("width"), t.width);
    if (t.height > 0) o.insert(QStringLiteral("height"), t.height);
    if (!t.feed.isEmpty()) o.insert(QStringLiteral("feed"), t.feed);
    if (t.liveOff) o.insert(QStringLiteral("liveEnabled"), false);
    if (t.hideName) o.insert(QStringLiteral("showName"), false);
    if (!t.style.isEmpty()) o.insert(QStringLiteral("style"), t.style);
    if (!t.children.isEmpty()) {
        QJsonArray kids;
        for (const Tile &c : t.children) kids << tileToJson(c);
        o.insert(QStringLiteral("children"), kids);
    }
    return o;
}

template<typename F>
bool anyTile(const QList<Tile> &tiles, F &&pred)
{
    for (const Tile &t : tiles) {
        if (pred(t) || anyTile(t.children, pred)) {
            return true;
        }
    }
    return false;
}
}

LayoutDocument::LoadResult LayoutDocument::fromJson(const QByteArray &data, LayoutDocument *out, QString *error)
{
    *out = LayoutDocument();
    if (data.trimmed().isEmpty()) {
        return LoadResult::Empty;
    }
    if (data.size() > MaxFileBytes) {
        if (error) *error = QStringLiteral("file too large");
        return LoadResult::Malformed;
    }
    QJsonParseError pe;
    const QJsonDocument doc = QJsonDocument::fromJson(data, &pe);
    if (pe.error != QJsonParseError::NoError || !doc.isObject()) {
        if (error) *error = pe.errorString();
        return LoadResult::Malformed;
    }
    const QJsonObject root = doc.object();
    if (root.value(u"format").toString() != u"tessera-layout") {
        if (error) *error = QStringLiteral("not a tessera layout");
        return LoadResult::Malformed;
    }
    const int version = root.value(u"version").toInt(-1);
    if (version < 1) {
        if (error) *error = QStringLiteral("missing version");
        return LoadResult::Malformed;
    }
    // (future) migrations from older versions run here, in order.
    const bool newer = version > CurrentVersion;
    int budget = MaxTiles;
    QSet<QString> ids;
    const QJsonArray groups = root.value(u"groups").toArray();
    for (const QJsonValue &gv : groups) {
        if (!gv.isObject()) continue;
        const QJsonObject go = gv.toObject();
        Group g;
        g.id = cleanString(go.value(u"id"), 64);
        if (g.id.isEmpty()) g.id = newId();
        g.title = cleanString(go.value(u"title"), 120);
        g.column = std::clamp(go.value(u"column").toInt(0), 0, MaxColumns - 1);
        g.width = std::clamp(go.value(u"width").toInt(DefaultGroupWidth), 1, MaxGroupWidth); // widened to fit by pruneEmpty()
        for (const QJsonValue &tv : go.value(u"tiles").toArray()) {
            Tile t;
            if (tv.isObject() && parseTile(tv.toObject(), 0, &budget, &t, &ids)) {
                g.tiles << t;
            }
        }
        for (auto it = go.begin(); it != go.end(); ++it) {
            if (!kGroupKeys.contains(it.key())) g.extra.insert(it.key(), it.value());
        }
        out->groups << g;
    }
    out->readOnly = newer;
    return newer ? LoadResult::NewerVersion : LoadResult::Ok;
}

QByteArray LayoutDocument::toJson() const
{
    QJsonArray gs;
    for (const Group &g : groups) {
        QJsonObject go = g.extra;
        go.insert(QStringLiteral("id"), g.id);
        if (!g.title.isEmpty()) go.insert(QStringLiteral("title"), g.title);
        go.insert(QStringLiteral("column"), g.column);
        if (g.width != DefaultGroupWidth) go.insert(QStringLiteral("width"), g.width);
        QJsonArray ts;
        for (const Tile &t : g.tiles) ts << tileToJson(t);
        go.insert(QStringLiteral("tiles"), ts);
        gs << go;
    }
    QJsonObject root{{QStringLiteral("format"), QStringLiteral("tessera-layout")},
                     {QStringLiteral("version"), CurrentVersion},
                     {QStringLiteral("groups"), gs}};
    return QJsonDocument(root).toJson(QJsonDocument::Indented);
}

// New pins go to the first free cell: Manual arrangement keeps stored positions as they
// are, and Automatic arrangement reflows anyway.
static void placeNew(Group &g, Tile &t)
{
    g.width = std::max(g.width, t.w());
    const QPoint p = firstFreeCell(g.tiles, t.w(), t.h(), g.width);
    t.x = p.x();
    t.y = p.y();
    g.tiles << t;
}

Group &LayoutDocument::lastGroup()
{
    if (groups.isEmpty()) {
        Group g;
        g.id = newId();
        groups << g;
    }
    return groups.last();
}

QString LayoutDocument::pinApp(const QString &storageId, TileSize size)
{
    for (const Group &g : std::as_const(groups)) {
        for (const Tile &t : g.tiles) {
            if (t.key() == storageId && t.type == u"app") return t.id;
        }
    }
    Tile t;
    t.id = newId();
    t.type = QStringLiteral("app");
    t.app = storageId;
    t.size = size;
    placeNew(lastGroup(), t);
    return t.id;
}

QString LayoutDocument::pinLive(const QString &feedId, TileSize size)
{
    if (!Tessera::isValidFeedId(feedId)) return {};
    Tile t;
    t.id = newId();
    t.type = QStringLiteral("live");
    t.feed = feedId;
    t.size = size;
    placeNew(lastGroup(), t);
    return t.id;
}

bool LayoutDocument::setLiveEnabled(const QString &tileId, bool enabled)
{
    std::function<Tile *(QList<Tile> &)> find = [&](QList<Tile> &tiles) -> Tile * {
        for (Tile &t : tiles) {
            if (t.id == tileId) return &t;
            if (Tile *c = find(t.children)) return c;
        }
        return nullptr;
    };
    for (Group &g : groups) {
        if (Tile *t = find(g.tiles)) {
            if (t->type == u"folder" || t->liveOff == !enabled) return false;
            t->liveOff = !enabled;
            return true;
        }
    }
    return false;
}

QString LayoutDocument::pinUrl(const QUrl &url, const QString &title, const QString &icon, TileSize size)
{
    for (const Group &g : std::as_const(groups)) {
        for (const Tile &t : g.tiles) {
            if (t.type == u"url" && t.url == url) return t.id;
        }
    }
    Tile t;
    t.id = newId();
    t.type = QStringLiteral("url");
    t.url = url;
    t.title = title.left(200);
    t.icon = icon.left(512);
    t.size = size;
    placeNew(lastGroup(), t);
    return t.id;
}

static bool removeWhere(QList<Tile> &tiles, const std::function<bool(const Tile &)> &pred)
{
    bool changed = false;
    for (int i = tiles.size() - 1; i >= 0; --i) {
        if (pred(tiles[i])) {
            tiles.removeAt(i);
            changed = true;
            continue;
        }
        if (removeWhere(tiles[i].children, pred)) {
            changed = true;
            if (tiles[i].children.isEmpty()) {
                tiles.removeAt(i);
            } else if (tiles[i].children.size() == 1) {
                // folder with one tile left dissolves into that tile
                Tile only = tiles[i].children.first();
                only.x = tiles[i].x;
                only.y = tiles[i].y;
                tiles[i] = only;
            }
        }
    }
    return changed;
}

bool LayoutDocument::unpinKey(const QString &key)
{
    if (key.isEmpty()) return false;
    bool changed = false;
    for (Group &g : groups) {
        changed |= removeWhere(g.tiles, [&](const Tile &t) { return t.key() == key; });
    }
    if (changed) pruneEmpty();
    return changed;
}

bool LayoutDocument::removeTile(const QString &tileId)
{
    bool changed = false;
    for (Group &g : groups) {
        changed |= removeWhere(g.tiles, [&](const Tile &t) { return t.id == tileId; });
    }
    if (changed) pruneEmpty();
    return changed;
}

bool LayoutDocument::isPinned(const QString &key) const
{
    if (key.isEmpty()) return false;
    for (const Group &g : groups) {
        if (anyTile(g.tiles, [&](const Tile &t) { return t.key() == key; })) return true;
    }
    return false;
}

static Tile *findIn(QList<Tile> &tiles, const QString &id)
{
    for (Tile &t : tiles) {
        if (t.id == id) return &t;
        if (Tile *c = findIn(t.children, id)) return c;
    }
    return nullptr;
}

bool LayoutDocument::resizeTile(const QString &tileId, TileSize size)
{
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, tileId)) {
            if (t->size == size) return false;
            t->size = size;
            return true;
        }
    }
    return false;
}

bool LayoutDocument::isValidImagePath(const QString &path)
{
    // Local files only: no URLs (nothing is fetched from the network inside plasmashell).
    return path.size() > 1 && path.size() <= 4096 && path.startsWith(u'/') && !path.contains(QChar(0));
}

bool LayoutDocument::setTileColor(const QString &tileId, const QString &color)
{
    if (!color.isEmpty() && !isColor(color)) return false;
    const QString clean = color.toLower();
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, tileId)) {
            if (t->color == clean) return false;
            t->color = clean;
            return true;
        }
    }
    return false;
}

bool LayoutDocument::isValidStyle(const QString &style)
{
    return style == u"solid" || style == u"glass" || style == u"matte" || style == u"satin";
}

bool LayoutDocument::setTileNameHidden(const QString &tileId, bool hidden)
{
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, tileId)) {
            if (t->hideName == hidden) return false;
            t->hideName = hidden;
            return true;
        }
    }
    return false;
}

bool LayoutDocument::setTileStyle(const QString &tileId, const QString &style)
{
    if (!style.isEmpty() && !isValidStyle(style)) return false;
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, tileId)) {
            if (t->style == style) return false;
            t->style = style;
            return true;
        }
    }
    return false;
}

bool LayoutDocument::setTileImage(const QString &tileId, const QString &path)
{
    if (!path.isEmpty() && !isValidImagePath(path)) return false;
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, tileId)) {
            if (t->image == path) return false;
            t->image = path;
            return true;
        }
    }
    return false;
}

const Tile *LayoutDocument::findTile(const QString &tileId) const
{
    auto *self = const_cast<LayoutDocument *>(this);
    for (Group &g : self->groups) {
        if (Tile *t = findIn(g.tiles, tileId)) return t;
    }
    return nullptr;
}

int LayoutDocument::tileCount() const
{
    int n = 0;
    std::function<void(const QList<Tile> &)> count = [&](const QList<Tile> &ts) {
        for (const Tile &t : ts) { ++n; count(t.children); }
    };
    for (const Group &g : groups) count(g.tiles);
    return n;
}

Group *LayoutDocument::groupById(const QString &groupId)
{
    for (Group &g : groups) {
        if (g.id == groupId) return &g;
    }
    return nullptr;
}

static bool takeFrom(QList<Tile> &tiles, const QString &id, Tile *out)
{
    for (int i = 0; i < tiles.size(); ++i) {
        if (tiles[i].id == id) {
            *out = tiles.takeAt(i);
            return true;
        }
        if (takeFrom(tiles[i].children, id, out)) {
            if (tiles[i].children.isEmpty()) {
                tiles.removeAt(i);
            } else if (tiles[i].children.size() == 1 && tiles[i].type == u"folder") {
                Tile only = tiles[i].children.first();
                only.x = tiles[i].x;
                only.y = tiles[i].y;
                tiles[i] = only;
            }
            return true;
        }
    }
    return false;
}

bool LayoutDocument::takeTile(const QString &tileId, Tile *out)
{
    for (Group &g : groups) {
        if (takeFrom(g.tiles, tileId, out)) {
            return true;
        }
    }
    return false;
}

static QString parentIn(const QList<Tile> &tiles, const QString &id, const QString &parent)
{
    for (const Tile &t : tiles) {
        if (t.id == id) return parent;
        const QString p = parentIn(t.children, id, t.id);
        if (!p.isNull()) return p;
    }
    return QString(); // null = not found
}

QString LayoutDocument::parentFolderOf(const QString &tileId) const
{
    for (const Group &g : groups) {
        const QString p = parentIn(g.tiles, tileId, QStringLiteral(""));
        if (!p.isNull()) return p;
    }
    return {};
}

Group &LayoutDocument::insertNewGroup(int column)
{
    column = std::clamp(column, 0, MaxColumns - 1);
    int at = groups.size();
    for (int i = groups.size() - 1; i >= 0; --i) {
        if (groups[i].column == column) { at = i + 1; break; }
    }
    Group g;
    g.id = newId();
    g.column = column;
    groups.insert(at, g);
    return groups[at];
}

QString LayoutDocument::addGroupWith(const QString &title, QList<Tile> tiles)
{
    if (tiles.isEmpty()) return {};
    Group &g = insertNewGroup(groups.isEmpty() ? 0 : groups.last().column);
    g.title = title.simplified().left(120);
    g.width = DefaultGroupWidth;
    for (Tile &t : tiles) {
        if (t.id.isEmpty()) t.id = newId();
        placeNew(g, t);
    }
    return g.id;
}

bool LayoutDocument::setGroupTitle(const QString &groupId, const QString &title)
{
    Group *g = groupById(groupId);
    const QString clean = title.simplified().left(120);
    if (!g || g->title == clean) return false;
    g->title = clean;
    return true;
}

bool LayoutDocument::moveGroup(const QString &groupId, int column, const QString &beforeGroupId)
{
    if (groupId == beforeGroupId) return false;
    int from = -1;
    for (int i = 0; i < groups.size(); ++i) if (groups[i].id == groupId) from = i;
    if (from < 0) return false;
    const QList<Group> backup = groups;
    Group g = groups.takeAt(from);
    g.column = std::clamp(column, 0, MaxColumns - 1);
    int at = -1;
    if (!beforeGroupId.isEmpty()) {
        for (int i = 0; i < groups.size(); ++i) if (groups[i].id == beforeGroupId) { at = i; break; }
    }
    if (at < 0) {
        at = groups.size();
        for (int i = groups.size() - 1; i >= 0; --i) {
            if (groups[i].column == g.column) { at = i + 1; break; }
        }
    }
    groups.insert(at, g);
    return groups != backup;
}

bool LayoutDocument::moveTile(const QString &tileId, const QString &groupId, const QString &beforeId, int newGroupColumn)
{
    if (tileId == beforeId) return false;
    const QList<Group> backup = groups;
    Tile t;
    if (!takeTile(tileId, &t)) return false;
    t.under.clear();   // an ordinary move takes it out of any stack
    Group *g = groupId.isEmpty() ? nullptr : groupById(groupId);
    if (!g) {
        g = &insertNewGroup(newGroupColumn);
    }
    int idx = g->tiles.size();
    if (!beforeId.isEmpty()) {
        for (int i = 0; i < g->tiles.size(); ++i) {
            if (g->tiles[i].id == beforeId) { idx = i; break; }
        }
    }
    g->tiles.insert(idx, t);
    pruneEmpty();
    if (groups == backup) return false; // same position
    return true;
}

bool LayoutDocument::placeTile(const QString &tileId, const QString &groupId, int x, int y, int newGroupColumn)
{
    const QList<Group> backup = groups;
    Tile t;
    if (!takeTile(tileId, &t)) return false;
    Group *g = groupId.isEmpty() ? nullptr : groupById(groupId);
    if (!g) {
        g = &insertNewGroup(newGroupColumn);
    }
    t.under.clear();
    g->width = std::max(g->width, t.w());
    t.x = std::clamp(x, 0, std::max(0, g->width - t.w()));
    t.y = std::clamp(y, 0, 10000);
    g->tiles << t;
    resolveCollisions(g->tiles, t.id, g->width);
    pruneEmpty();
    return groups != backup;
}

bool LayoutDocument::moveTileUnder(const QString &tileId, const QString &anchorId)
{
    if (tileId.isEmpty() || tileId == anchorId) return false;
    Group *anchorGroup = nullptr;
    for (Group &g : groups) {
        for (const Tile &t : g.tiles) if (t.id == anchorId) anchorGroup = &g;
    }
    if (!anchorGroup || !findTile(tileId)) return false;   // anchor must be a top-level tile
    const QList<Group> backup = groups;
    const QString groupId = anchorGroup->id;
    Tile t;
    if (!takeTile(tileId, &t)) return false;
    Group *g = groupById(groupId);
    int idx = -1;
    if (g) {
        for (int i = 0; i < g->tiles.size(); ++i) if (g->tiles[i].id == anchorId) idx = i;
    }
    if (idx < 0) { groups = backup; return false; }       // anchor vanished (dissolved folder)
    t.under = anchorId;
    g->tiles.insert(idx + 1, t);
    pruneEmpty();
    if (groups == backup) return false;
    return true;
}

bool LayoutDocument::mergeTiles(const QString &dragId, const QString &targetId)
{
    if (dragId == targetId) return false;
    const Tile *drag = findTile(dragId);
    const Tile *target = findTile(targetId);
    if (!drag || !target || drag->type == u"folder") return false;
    if (target->type == u"folder") return moveIntoFolder(dragId, targetId);

    const QList<Group> backup = groups;
    Tile moving;
    takeTile(dragId, &moving);
    // find the target again (taking may have dissolved its folder)
    for (Group &g : groups) {
        std::function<bool(QList<Tile> &)> replace = [&](QList<Tile> &tiles) {
            for (Tile &t : tiles) {
                if (t.id == targetId) {
                    Tile folder;
                    folder.id = newId();
                    folder.type = QStringLiteral("folder");
                    folder.size = t.size;
                    folder.x = t.x;
                    folder.y = t.y;
                    Tile first = t;
                    folder.under = t.under;   // the folder takes the target's place
                    first.x = first.y = 0;
                    first.under.clear();
                    moving.under.clear();
                    const QPoint free = firstFreeCell({first}, moving.w(), moving.h(), g.width);
                    moving.x = free.x();   // beside the first tile, not on top of it
                    moving.y = free.y();
                    folder.children = {first, moving};
                    t = folder;
                    return true;
                }
                if (replace(t.children)) return true;
            }
            return false;
        };
        if (replace(g.tiles)) { pruneEmpty(); return true; }
    }
    groups = backup; // target vanished: undo, never lose the dragged tile
    return false;
}

bool LayoutDocument::moveIntoFolder(const QString &tileId, const QString &folderId)
{
    const Tile *drag = findTile(tileId);
    const Tile *folder = findTile(folderId);
    if (!drag || !folder || folder->type != u"folder" || drag->type == u"folder") return false;
    if (parentFolderOf(tileId) == folderId) return false; // already there
    const QList<Group> backup = groups;
    Tile moving;
    takeTile(tileId, &moving);
    moving.under.clear();
    for (Group &g : groups) {
        std::function<bool(QList<Tile> &)> add = [&](QList<Tile> &tiles) {
            for (Tile &t : tiles) {
                if (t.id == folderId) {
                    const QPoint p = firstFreeCell(t.children, moving.w(), moving.h(), g.width);
                    moving.x = p.x();
                    moving.y = p.y();
                    t.children << moving;
                    return true;
                }
                if (add(t.children)) return true;
            }
            return false;
        };
        if (add(g.tiles)) { pruneEmpty(); return true; }
    }
    groups = backup;
    return false;
}

static bool pruneTiles(QList<Tile> &tiles)
{
    bool changed = false;
    for (int i = tiles.size() - 1; i >= 0; --i) {
        Tile &t = tiles[i];
        if (t.type != u"folder") continue;
        changed |= pruneTiles(t.children);
        if (t.children.isEmpty()) {
            tiles.removeAt(i);
            changed = true;
        } else if (t.children.size() == 1) {
            Tile only = t.children.first();
            only.x = t.x;
            only.y = t.y;
            tiles[i] = only;
            changed = true;
        }
    }
    return changed;
}

// Includes the contents of folders laid out across the group's width (no width of their own).
static int widestTile(const QList<Tile> &tiles)
{
    int w = 1;
    for (const Tile &t : tiles) w = std::max({w, t.w(), t.width > 0 ? 1 : widestTile(t.children)});
    return w;
}

// widest tile anywhere inside a folder
static int widestInside(const QList<Tile> &tiles)
{
    int w = 1;
    for (const Tile &t : tiles) w = std::max({w, t.w(), widestInside(t.children)});
    return w;
}

bool LayoutDocument::setGroupWidth(const QString &groupId, int width)
{
    Group *g = groupById(groupId);
    if (!g) return false;
    const int w = std::clamp(width, widestTile(g->tiles), MaxGroupWidth);
    if (g->width == w) return false;
    g->width = w;
    return true;
}

bool LayoutDocument::setFolderArrangement(const QString &folderId, const QString &mode)
{
    if (!mode.isEmpty() && mode != u"auto" && mode != u"manual") return false;
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, folderId)) {
            if (t->type != u"folder" || t->arrange == mode) return false;
            if (mode == u"auto") sortByPosition(t->children);   // keep the visual order
            t->arrange = mode;
            return true;
        }
    }
    return false;
}

bool LayoutDocument::setFolderWidth(const QString &folderId, int width)
{
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, folderId)) {
            if (t->type != u"folder") return false;
            const int w = width <= 0 ? 0 : std::clamp(width, widestInside(t->children), int(MaxGroupWidth));
            if (t->width == w) return false;
            t->width = w;
            return true;
        }
    }
    return false;
}

static int tallestInside(const QList<Tile> &tiles)
{
    int h = 1;
    for (const Tile &t : tiles) h = std::max({h, t.h(), tallestInside(t.children)});
    return h;
}

bool LayoutDocument::setFolderHeight(const QString &folderId, int height)
{
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, folderId)) {
            if (t->type != u"folder") return false;
            const int h = height <= 0 ? 0 : std::clamp(height, tallestInside(t->children), int(MaxFolderRows));
            if (t->height == h) return false;
            t->height = h;
            return true;
        }
    }
    return false;
}

// The list holding `id` and the columns it's laid out in (group width, or a folder's own).
static QList<Tile> *containerOf(QList<Tile> &tiles, const QString &id, int columns, int *outColumns)
{
    for (Tile &t : tiles) {
        if (t.id == id) { *outColumns = columns; return &tiles; }
        if (!t.children.isEmpty()) {
            if (QList<Tile> *in = containerOf(t.children, id, t.folderColumns(columns), outColumns)) return in;
        }
    }
    return nullptr;
}

static bool tilesOverlap(const Tile &a, const Tile &b)
{
    return a.x < b.x + b.w() && b.x < a.x + a.w() && a.y < b.y + b.h() && b.y < a.y + a.h();
}

bool LayoutDocument::nudgeTile(const QString &tileId, const QString &direction, bool push)
{
    const int dx = direction == u"left" ? -1 : direction == u"right" ? 1 : 0;
    const int dy = direction == u"up" ? -1 : direction == u"down" ? 1 : 0;
    if (!dx && !dy) return false;
    int columns = DefaultGroupWidth;
    QList<Tile> *list = nullptr;
    for (Group &g : groups) if ((list = containerOf(g.tiles, tileId, g.width, &columns))) break;
    if (!list) return false;
    QList<Tile> tiles = *list;
    const qsizetype me = std::find_if(tiles.begin(), tiles.end(), [&](const Tile &t) { return t.id == tileId; }) - tiles.begin();
    const auto inBounds = [&](const Tile &t) { return t.x >= 0 && t.y >= 0 && t.x + t.w() <= columns && t.y <= 10000; };
    const auto valid = [&] {
        for (qsizetype i = 0; i < tiles.size(); ++i) {
            if (!inBounds(tiles[i])) return false;
            for (qsizetype j = i + 1; j < tiles.size(); ++j) if (tilesOverlap(tiles[i], tiles[j])) return false;
        }
        return true;
    };
    Tile moved = tiles[me];
    moved.x += dx;
    moved.y += dy;
    // what's in the way
    QList<qsizetype> hit;
    for (qsizetype i = 0; i < tiles.size(); ++i) if (i != me && tilesOverlap(moved, tiles[i])) hit << i;
    if (push) {
        // move it, then everything it lands on, one cell along, until nothing overlaps
        QSet<qsizetype> shifted{me};
        QList<qsizetype> queue{me};
        tiles[me] = moved;
        while (!queue.isEmpty()) {
            const qsizetype cur = queue.takeFirst();
            for (qsizetype i = 0; i < tiles.size(); ++i) {
                if (shifted.contains(i) || !tilesOverlap(tiles[cur], tiles[i])) continue;
                tiles[i].x += dx;
                tiles[i].y += dy;
                shifted.insert(i);
                queue << i;
            }
        }
    } else if (hit.isEmpty()) {
        tiles[me] = moved;
    } else {
        // swap with the block of tiles in the way: along the move, the tile takes the block's
        // near side and the block closes up behind it; across it, everyone keeps their place
        int x0 = INT_MAX, y0 = INT_MAX, x1 = INT_MIN, y1 = INT_MIN;
        for (qsizetype i : std::as_const(hit)) {
            x0 = std::min(x0, tiles[i].x); y0 = std::min(y0, tiles[i].y);
            x1 = std::max(x1, tiles[i].x + tiles[i].w()); y1 = std::max(y1, tiles[i].y + tiles[i].h());
        }
        Tile &t = tiles[me];
        int blockShift = 0;
        if (dx < 0) { blockShift = t.w(); t.x = x0; }
        else if (dx > 0) { blockShift = t.x - x0; t.x = t.x + (x1 - x0); }
        else if (dy < 0) { blockShift = t.h(); t.y = y0; }
        else { blockShift = t.y - y0; t.y = t.y + (y1 - y0); }
        for (qsizetype i : std::as_const(hit)) (dx ? tiles[i].x : tiles[i].y) += blockShift;
    }
    if (!valid() || tiles == *list) return false;
    *list = tiles;
    for (Tile &t : *list) t.under.clear();
    return true;
}

// Removes a tile from wherever it is without dissolving the folder it leaves; the caller
// runs pruneEmpty() afterwards (so a folder can be rearranged even with two tiles).
static bool takeRaw(QList<Tile> &tiles, const QString &id, Tile *out)
{
    for (int i = 0; i < tiles.size(); ++i) {
        if (tiles[i].id == id) { *out = tiles.takeAt(i); return true; }
        if (takeRaw(tiles[i].children, id, out)) return true;
    }
    return false;
}

// Finds the folder and the width of the group it's in.
static Tile *folderIn(QList<Group> &groups, const QString &folderId, int *width)
{
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, folderId); t && t->type == u"folder") {
            *width = t->folderColumns(g.width);
            return t;
        }
    }
    return nullptr;
}

bool LayoutDocument::moveInFolder(const QString &tileId, const QString &folderId, const QString &beforeId)
{
    if (tileId == folderId || tileId == beforeId) return false;
    const Tile *moving = findTile(tileId);
    int width = DefaultGroupWidth;
    if (!moving || moving->type == u"folder" || !folderIn(groups, folderId, &width)) return false;
    const QList<Group> backup = groups;
    Tile t;
    bool taken = false;
    for (Group &g : groups) if ((taken = takeRaw(g.tiles, tileId, &t))) break;
    if (!taken) return false;
    t.under.clear();
    Tile *folder = folderIn(groups, folderId, &width);
    if (!folder) { groups = backup; return false; }   // dissolved by taking its second-last tile
    int idx = folder->children.size();
    for (int i = 0; i < folder->children.size(); ++i) {
        if (folder->children[i].id == beforeId) { idx = i; break; }
    }
    folder->children.insert(idx, t);
    pruneEmpty();
    return groups != backup;
}

bool LayoutDocument::placeInFolder(const QString &tileId, const QString &folderId, int x, int y)
{
    if (tileId == folderId) return false;
    const Tile *moving = findTile(tileId);
    int width = DefaultGroupWidth;
    if (!moving || moving->type == u"folder" || !folderIn(groups, folderId, &width)) return false;
    const QList<Group> backup = groups;
    Tile t;
    bool taken = false;
    for (Group &g : groups) if ((taken = takeRaw(g.tiles, tileId, &t))) break;
    if (!taken) return false;
    t.under.clear();
    Tile *folder = folderIn(groups, folderId, &width);
    if (!folder) { groups = backup; return false; }
    t.x = std::clamp(x, 0, std::max(0, width - t.w()));
    t.y = std::clamp(y, 0, 10000);
    folder->children << t;
    resolveCollisions(folder->children, t.id, width);
    pruneEmpty();
    return groups != backup;
}

bool LayoutDocument::setFolderTitle(const QString &folderId, const QString &title)
{
    for (Group &g : groups) {
        if (Tile *t = findIn(g.tiles, folderId)) {
            const QString clean = title.simplified().left(120);
            if (t->type != u"folder" || t->title == clean) return false;
            t->title = clean;
            return true;
        }
    }
    return false;
}

bool LayoutDocument::pruneEmpty()
{
    bool changed = false;
    for (Group &g : groups) {
        changed |= pruneTiles(g.tiles);
        const int need = std::clamp(widestTile(g.tiles), g.width, MaxGroupWidth);
        if (need != g.width) { g.width = need; changed = true; }
    }
    const auto before = groups.size();
    groups.erase(std::remove_if(groups.begin(), groups.end(), [](const Group &g) { return g.tiles.isEmpty(); }), groups.end());
    return changed || groups.size() != before;
}
}
