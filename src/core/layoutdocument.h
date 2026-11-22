// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QJsonObject>
#include <QList>
#include <QString>
#include <QUrl>

namespace Tessera
{
enum class TileSize { Small, Medium, Wide, Large };
int tileWidth(TileSize s);  // in cells
int tileHeight(TileSize s); // in cells
QString sizeToString(TileSize s);
bool sizeFromString(const QString &s, TileSize *out);

struct Tile {
    QString id;
    QString type;   // "app" | "url" | "folder" | "live"
    QString app;    // storage id (type app)
    QUrl url;       // type url
    QString title;  // optional override / url title / folder title
    QString icon;   // optional (url tiles)
    TileSize size = TileSize::Medium;
    int x = 0;      // cell position inside the group (always stored)
    int y = 0;
    QString color;  // optional "#rrggbb"
    QString image;  // optional background image: absolute local file path
    QString under;  // auto mode: id of the tile (earlier in the group) this one sits below
    QString arrange; // folders: "" = same as the menu, "auto" or "manual"
    int width = 0;   // folders: columns their tiles are laid out in; 0 = the group's width
    int height = 0;  // folders: rows shown at least (empty rows to place tiles in); 0 = fit the tiles
    QString feed;   // live tiles: feed id (tessera.clock, com.example.mail, …)
    bool liveOff = false; // "Turn live tile off" (app tiles with a feed, live tiles)
    bool hideName = false; // "Hide name" (JSON "showName": false)
    QString style;         // "" = the menu's style, or "solid" | "glass" | "matte" | "satin"
    QList<Tile> children; // folders
    QJsonObject extra;    // unknown keys, kept for forward compatibility

    bool operator==(const Tile &o) const
    {
        return id == o.id && type == o.type && app == o.app && url == o.url && title == o.title && icon == o.icon && size == o.size && x == o.x
            && y == o.y && color == o.color && image == o.image && under == o.under && arrange == o.arrange && width == o.width && height == o.height && feed == o.feed && liveOff == o.liveOff && hideName == o.hideName && style == o.style && children == o.children && extra == o.extra;
    }
    int w() const { return tileWidth(size); }
    // columns a folder's tiles are laid out in, inside a group `groupWidth` wide
    int folderColumns(int groupWidth) const { return width > 0 ? width : groupWidth; }
    int h() const { return tileHeight(size); }
    // The pin identity: storage id for apps, URL string for url tiles.
    QString key() const;
};

struct Group {
    QString id;
    QString title;
    QList<Tile> tiles;
    QJsonObject extra;
    int column = 0; // display column; groups in the same column stack top-to-bottom in list order
    int width = 6;  // in cells; always at least as wide as its widest tile
    bool operator==(const Group &o) const
    {
        return id == o.id && title == o.title && tiles == o.tiles && extra == o.extra && column == o.column && width == o.width;
    }
};

// Versioned layout file (docs/ARCHITECTURE.md §4). Pure data + JSON.
class LayoutDocument
{
public:
    static constexpr int CurrentVersion = 1;
    static constexpr qint64 MaxFileBytes = 8 * 1024 * 1024;
    static constexpr int MaxTiles = 2000;
    static constexpr int MaxDepth = 8;

    enum class LoadResult { Ok, Empty, Malformed, NewerVersion };

    QList<Group> groups;
    // Set when the file came from a newer Tessera: never write it back.
    bool readOnly = false;

    static LoadResult fromJson(const QByteArray &data, LayoutDocument *out, QString *error = nullptr);
    QByteArray toJson() const;

    // Pinning. New tiles go to the end of the last group (creating one if needed).
    // Returns the new tile id, or the existing one if already pinned.
    QString pinApp(const QString &storageId, TileSize size = TileSize::Medium);
    QString pinUrl(const QUrl &url, const QString &title, const QString &icon, TileSize size = TileSize::Medium);
    // A live tile showing a feed (empty = invalid feed id). Built-ins: tessera.clock.
    QString pinLive(const QString &feedId, TileSize size = TileSize::Medium);
    bool setLiveEnabled(const QString &tileId, bool enabled);
    bool unpinKey(const QString &key);   // removes every top-level/nested tile with that key
    bool removeTile(const QString &tileId);
    bool isPinned(const QString &key) const;
    bool resizeTile(const QString &tileId, TileSize size);
    // Appearance. Empty resets (accent colour / no image). Invalid values are rejected.
    bool setTileColor(const QString &tileId, const QString &color);   // "#rrggbb"
    bool setTileNameHidden(const QString &tileId, bool hidden);
    bool setTileStyle(const QString &tileId, const QString &style);    // "" = follow the menu
    static bool isValidStyle(const QString &style);                   // solid/glass/matte/satin
    bool setTileImage(const QString &tileId, const QString &path);    // absolute local path
    static bool isValidImagePath(const QString &path);
    const Tile *findTile(const QString &tileId) const;
    int tileCount() const;

    // Drag-and-drop operations. Each either fully succeeds or leaves the
    // document unchanged; no operation can lose a tile.
    // Auto mode: move into group (empty id = new group at the end) before `beforeId` (empty = append).
    // `newGroupColumn` is used when groupId is empty: the new group goes at the
    // bottom of that column (where the "new group" drop target was).
    bool moveTile(const QString &tileId, const QString &groupId, const QString &beforeId, int newGroupColumn = 0);
    // Auto mode: put a tile directly below another top-level tile (the group grows).
    bool moveTileUnder(const QString &tileId, const QString &anchorId);
    // Manual mode: drop at a cell; overlapped tiles are pushed down.
    bool placeTile(const QString &tileId, const QString &groupId, int x, int y, int newGroupColumn = 0);
    // Groups.
    bool setGroupTitle(const QString &groupId, const QString &title);
    // Move a group to `column`, above `beforeGroupId` (empty = bottom of that column).
    bool moveGroup(const QString &groupId, int column, const QString &beforeGroupId);
    static constexpr int MaxColumns = 32;
    static constexpr int DefaultGroupWidth = 6;
    static constexpr int MaxGroupWidth = 24;
    static constexpr int MaxFolderRows = 24;
    // Clamped to [widest tile, MaxGroupWidth].
    bool setGroupWidth(const QString &groupId, int width);
    // Per-folder arrangement: "" (same as the menu), "auto" or "manual".
    bool setFolderArrangement(const QString &folderId, const QString &mode);
    // Clamped to [widest tile inside, MaxGroupWidth]; 0 = back to the group's width.
    bool setFolderWidth(const QString &folderId, int width);
    // Clamped to [tallest tile inside, MaxFolderRows]; 0 = fit the tiles.
    bool setFolderHeight(const QString &folderId, int height);
    // Manual placement, keyboard: move a tile one cell ("left"/"right"/"up"/"down") inside its
    // group or folder. `push` false (Ctrl+arrow): it swaps with the tile(s) in the way, which
    // move as a block to the other side of it. `push` true (Ctrl+Alt+arrow): the tiles in the
    // way are pushed one cell along, in a chain. Nothing else moves. False (no change) when it
    // would leave the group/folder or land on another tile.
    bool nudgeTile(const QString &tileId, const QString &direction, bool push);
    // Inside a folder: insert before `beforeId` (empty = at the end); the tile may come
    // from anywhere. Automatic folders use this order.
    bool moveInFolder(const QString &tileId, const QString &folderId, const QString &beforeId);
    // Inside a manual folder: put the tile at a cell (gaps allowed, overlaps pushed down).
    bool placeInFolder(const QString &tileId, const QString &folderId, int x, int y);
    // Folder names (empty = unnamed).
    bool setFolderTitle(const QString &folderId, const QString &title);
    // Drop a tile onto another: creates a folder (or adds to an existing one).
    // Folders can't be dropped onto tiles.
    bool mergeTiles(const QString &dragId, const QString &targetId);
    bool moveIntoFolder(const QString &tileId, const QString &folderId);
    // Removes a tile from wherever it is (dissolving folders left with one tile).
    bool takeTile(const QString &tileId, Tile *out);
    // Parent folder id of a tile, or empty if top-level / not found.
    QString parentFolderOf(const QString &tileId) const;
    // Groups and folders with nothing in them disappear (named or not).
    // Folders left with one tile turn back into that tile. Groups are widened to fit
    // their widest tile. Returns true if anything changed.
    bool pruneEmpty();

    static QString newId();
    // A new group under the last group (same column) holding these tiles in order, each at
    // the first free cell. Returns its id ("" and no group when `tiles` is empty).
    QString addGroupWith(const QString &title, QList<Tile> tiles);

private:
    Group &lastGroup();
    Group *groupById(const QString &groupId);
    Group &insertNewGroup(int column);
};
}
