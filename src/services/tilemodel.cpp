// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "tilemodel.h"
#include "ctlargs.h"
#include "kickofffavorites.h"
#include "pinservice.h"
#include <KLocalizedString>
#include "feedvalidator.h"
#include "desktopid.h"
#include "layoutstore.h"
#include "tilelayout.h"
#include "starterlayout.h"

#include <KService>
#include <KSycoca>
#include <QFileInfo>
#include <QMimeDatabase>

using namespace Tessera;
using namespace Qt::StringLiterals;

// The first-run layout uses the apps that are installed here.
static LayoutDocument installedStarter()
{
    LayoutDocument d = starterLayout([](const QString &id) {
        const KService::Ptr s = KService::serviceByStorageId(id);
        return s && s->isValid() && !s->noDisplay();
    });
    for (Group &g : d.groups) {
        if (g.title == u"Productivity") g.title = i18nc("@title starter tile group", "Productivity");
        else if (g.title == u"Web") g.title = i18nc("@title starter tile group", "Web");
        else if (g.title == u"Media") g.title = i18nc("@title starter tile group", "Media");
    }
    return d;
}

TileModel::TileModel(QObject *parent)
    : QObject(parent)
{
    static const bool once = (LayoutStore::setStarterProvider(installedStarter), true);
    Q_UNUSED(once)
    connect(KSycoca::self(), &KSycoca::databaseChanged, this, &TileModel::rebuild);
}

TileModel::~TileModel()
{
    PinService::instance()->forget(this);
    if (m_store) {
        m_store->flush();
    }
}

QString TileModel::newLayoutId()
{
    return LayoutDocument::newId();
}

void TileModel::setLayoutId(const QString &id)
{
    if (id == m_layoutId) {
        return;
    }
    m_layoutId = id;
    Q_EMIT layoutIdChanged();
    attach();
}

void TileModel::componentComplete()
{
    m_complete = true;
    attach();
}

void TileModel::attach()
{
    if (!m_complete) {
        return;
    }
    if (m_store) {
        m_store->flush();
        disconnect(m_store.get(), nullptr, this, nullptr);
        m_store.reset();
    }
    if (LayoutStore::isValidId(m_layoutId)) {
        m_store = LayoutStore::forId(m_layoutId);
        connect(m_store.get(), &LayoutStore::changed, this, &TileModel::rebuild);
        connect(m_store.get(), &LayoutStore::undoChanged, this, &TileModel::undoChanged);
        connect(m_store.get(), &LayoutStore::loaded, this, &TileModel::readyChanged);
        if (m_manualSet) m_store->setManual(m_manual);
        if (m_cellAlignedSet) m_store->setCellAligned(m_cellAligned);
    }
    Q_EMIT readyChanged();
    rebuild();
}

bool TileModel::ready() const { return m_store && m_store->isLoaded(); }
bool TileModel::readOnly() const { return m_store && m_store->isReadOnly(); }
QString TileModel::loadNote() const { return m_store ? m_store->loadNote() : QString(); }
int TileModel::tileCount() const { return m_store ? m_store->document().tileCount() : 0; }

static QVariantMap tileToVariant(const Tile &t, int columns = 6, bool cellAligned = false, bool manual = false)
{
    QString name = t.title;
    QString icon = t.icon;
    bool installed = true;
    if (t.type == u"app") {
        const KService::Ptr s = KService::serviceByStorageId(t.app);
        installed = s && s->isValid();
        if (installed) {
            if (name.isEmpty()) name = s->name();
            if (icon.isEmpty()) icon = s->icon();
        } else if (name.isEmpty()) {
            name = QFileInfo(t.app).completeBaseName();
        }
    } else if (t.type == u"url") {
        if (name.isEmpty()) name = t.url.fileName().isEmpty() ? t.url.toDisplayString() : t.url.fileName();
        if (icon.isEmpty()) {
            if (t.url.isLocalFile()) {
                icon = QMimeDatabase().mimeTypeForFile(t.url.toLocalFile()).iconName();
            } else if (Tessera::isNetworkUrl(t.url)) {
                // a share or folder on a server; a file on one gets its type's icon
                const QMimeType mime = QMimeDatabase().mimeTypeForFile(t.url.fileName(), QMimeDatabase::MatchExtension);
                icon = mime.isDefault() ? QStringLiteral("folder-network") : mime.iconName();
            } else {
                icon = QStringLiteral("internet-web-browser");
            }
        }
        installed = !t.url.isLocalFile() || QFileInfo::exists(t.url.toLocalFile());
    }
    // the feed this tile shows: its own (live tiles) or the app's (storage id minus .desktop)
    QString feed;
    if (t.type == u"live") {
        feed = t.feed;
        if (feed == u"tessera.clock") {
            if (name.isEmpty()) name = i18nc("@label live tile name", "Clock");
            icon = QStringLiteral("clock");
        } else if (feed == u"tessera.weather") {
            if (name.isEmpty()) name = i18nc("@label live tile name", "Weather");
            icon = QStringLiteral("weather-few-clouds");
        } else if (feed == u"tessera.calendar") {
            if (name.isEmpty()) name = i18nc("@label live tile name", "Calendar");
            icon = QStringLiteral("view-calendar");
        } else if (feed == u"tessera.media") {
            if (name.isEmpty()) name = i18nc("@label live tile name", "Now playing");
            icon = QStringLiteral("media-playback-start");
        } else if (name.isEmpty()) {
            name = feed;
            icon = QStringLiteral("view-list-details");
        }
    } else if (t.type == u"app") {
        feed = Tessera::feedIdForApp(t.app);
    }
    // One-level display: folders show their leaves flattened and reflowed.
    // The stored tree (possibly nested) is never changed by this.
    QVariantList kids;
    QVariantList items;   // direct contents with their stored positions (nested-folder view)
    QVariantList preview;
    // a folder's tiles are laid out in its own width when it has one
    const int outer = columns;
    columns = t.folderColumns(outer);
    for (const Tile &c : t.children) items << tileToVariant(c, columns, cellAligned, manual);
    if (!t.children.isEmpty()) {
        QList<Tile> leaves;
        std::function<void(const QList<Tile> &)> collect = [&](const QList<Tile> &ts) {
            for (const Tile &c : ts) {
                if (c.children.isEmpty()) leaves << c; else collect(c.children);
            }
        };
        collect(t.children);
        // Manual folders show tiles where they were put; nested folders (shown flattened)
        // and automatic folders are packed.
        const bool folderManual = t.arrange.isEmpty() ? manual : t.arrange == u"manual";
        if (folderManual && leaves.size() == t.children.size()) {
            resolveCollisions(leaves, {}, columns);
        } else {
            reflowGroup(leaves, columns, cellAligned);
        }
        for (const Tile &c : leaves) {
            const QVariantMap v = tileToVariant(c, columns, cellAligned, manual);
            kids << v;
            if (preview.size() < 4) preview << v.value(QStringLiteral("iconName"));
        }
        if (name.isEmpty()) name = QString();
        icon = QStringLiteral("folder");
    }
    return {
        {QStringLiteral("id"), t.id},
        {QStringLiteral("type"), t.type},
        {QStringLiteral("key"), t.key()},
        {QStringLiteral("name"), name},
        {QStringLiteral("iconName"), icon},
        {QStringLiteral("size"), sizeToString(t.size)},
        {QStringLiteral("x"), t.x},
        {QStringLiteral("y"), t.y},
        {QStringLiteral("w"), t.w()},
        {QStringLiteral("h"), t.h()},
        {QStringLiteral("color"), t.color},
        {QStringLiteral("image"), t.image.isEmpty() ? QString() : QUrl::fromLocalFile(t.image).toString()},
        {QStringLiteral("installed"), installed},
        {QStringLiteral("feed"), feed},
        {QStringLiteral("liveEnabled"), !t.liveOff},
        {QStringLiteral("hideName"), t.hideName},
        {QStringLiteral("style"), t.style},
        {QStringLiteral("url"), t.url},
        {QStringLiteral("children"), kids},
        {QStringLiteral("items"), items},
        {QStringLiteral("preview"), preview},
        {QStringLiteral("count"), int(kids.size())},
        {QStringLiteral("arrange"), t.arrange},
        {QStringLiteral("folderWidth"), t.type == u"folder" ? t.folderColumns(outer) : 0},
        {QStringLiteral("ownWidth"), t.width > 0},
        {QStringLiteral("folderHeight"), t.height},
        {QStringLiteral("ownHeight"), t.height > 0},
        {QStringLiteral("manual"), t.type == u"folder" && (t.arrange.isEmpty() ? manual : t.arrange == u"manual")},
    };
}

void TileModel::rebuild()
{
    QVariantList groups;
    if (m_store) {
        for (const Group &g : m_store->document().groups) {
            if (g.tiles.isEmpty()) continue;
            QVariantList tiles;
            for (const Tile &t : g.tiles) tiles << tileToVariant(t, g.width, m_cellAligned, m_store->isManual());
            groups << QVariantMap{
                {QStringLiteral("id"), g.id},
                {QStringLiteral("title"), g.title},
                {QStringLiteral("width"), g.width},
                {QStringLiteral("rows"), groupRows(g.tiles)},
                {QStringLiteral("column"), g.column},
                {QStringLiteral("tiles"), tiles},
            };
        }
    }
    m_groups = groups;
    ++m_revision;
    Q_EMIT changed();
}

bool TileModel::isPinned(const QString &key) const
{
    return m_store && m_store->document().isPinned(key);
}

QString TileModel::pinApp(const QString &storageId)
{
    if (!m_store || storageId.isEmpty() || storageId.size() > 512) return {};
    QString id;
    m_store->mutate([&](LayoutDocument &d) {
        const int before = d.tileCount();
        id = d.pinApp(storageId);
        return d.tileCount() != before;
    });
    return id;
}

void TileModel::markActive()
{
    PinService::instance()->markActive(this);   // m_store may attach later; Pin() checks
}

QString TileModel::pinLive(const QString &feedId, const QString &size)
{
    if (!m_store) return {};
    TileSize s = TileSize::Medium;
    sizeFromString(size, &s);
    QString id;
    m_store->mutate([&](LayoutDocument &d) {
        id = d.pinLive(feedId, s);
        return !id.isEmpty();
    });
    return id;
}

bool TileModel::setLiveEnabled(const QString &tileId, bool enabled)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setLiveEnabled(tileId, enabled); });
    return ok;
}

QString TileModel::pinUrl(const QUrl &url, const QString &title, const QString &iconName)
{
    if (!m_store || !url.isValid()) return {};
    QString id;
    m_store->mutate([&](LayoutDocument &d) {
        const int before = d.tileCount();
        id = d.pinUrl(url, title, iconName);
        return d.tileCount() != before;
    });
    return id;
}

QStringList TileModel::pinDropped(const QStringList &storageIds, const QList<QUrl> &urls, bool appsOnly)
{
    QStringList ids;
    auto add = [&](const QString &id) { if (!id.isEmpty() && !ids.contains(id)) ids << id; };
    for (const QString &sid : storageIds) {
        const KService::Ptr s = KService::serviceByStorageId(sid);
        if (s && s->isValid()) add(pinApp(s->storageId()));
    }
    for (QUrl url : urls) {
        if (ids.size() >= 50) break; // a huge selection shouldn't flood the layout
        if (url.scheme() == u"applications") {
            const KService::Ptr s = KService::serviceByStorageId(url.path());
            if (s && s->isValid()) add(pinApp(s->storageId()));
            continue;
        }
        const QString sid = storageIdForUrl(url);
        if (!sid.isEmpty()) {
            add(pinApp(sid));
        } else if (!appsOnly && Tessera::isPinnableUrl(url)) {
            add(pinUrl(url, QString(), QString()));
        }
    }
    return ids;
}

void TileModel::unpin(const QString &key)
{
    if (!m_store) return;
    m_store->mutate([key](LayoutDocument &d) { return d.unpinKey(key); });
}

void TileModel::removeTile(const QString &tileId)
{
    if (!m_store) return;
    m_store->mutate([tileId](LayoutDocument &d) { return d.removeTile(tileId); });
}

void TileModel::resizeTile(const QString &tileId, const QString &size)
{
    TileSize s;
    if (!m_store || !sizeFromString(size, &s)) return;
    m_store->mutate([=](LayoutDocument &d) { return d.resizeTile(tileId, s); });
}

QString TileModel::storageIdForUrl(const QUrl &url)
{
    return Tessera::storageIdForDesktopFile(url);
}

void TileModel::setCellAligned(bool cellAligned)
{
    m_cellAlignedSet = true;
    if (m_store) m_store->setCellAligned(cellAligned);
    if (cellAligned == m_cellAligned) return;
    m_cellAligned = cellAligned;
    rebuild();
    Q_EMIT cellAlignedChanged();
}

bool TileModel::setGroupWidth(const QString &groupId, int width)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setGroupWidth(groupId, width); });
    return ok;
}

bool TileModel::setGroupWidths(const QVariantMap &widths)
{
    if (!m_store || widths.size() > LayoutDocument::MaxColumns * 8) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) {
        for (auto it = widths.cbegin(); it != widths.cend(); ++it) ok |= d.setGroupWidth(it.key(), it.value().toInt());
        return ok;
    });
    return ok;
}

bool TileModel::setFolderArrangement(const QString &folderId, const QString &mode)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setFolderArrangement(folderId, mode); });
    return ok;
}

bool TileModel::setFolderWidth(const QString &folderId, int width)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setFolderWidth(folderId, width); });
    return ok;
}

bool TileModel::widenFolderAndDrop(const QString &tileId, const QString &folderId, int width, int x, int y, const QString &beforeId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) {
        const QList<Group> backup = d.groups;
        const Tile *f = d.findTile(folderId);
        const bool folderManual = f && (f->arrange.isEmpty() ? m_store->isManual() : f->arrange == u"manual");
        d.setFolderWidth(folderId, width);
        ok = folderManual ? d.placeInFolder(tileId, folderId, x, y) : d.moveInFolder(tileId, folderId, beforeId);
        if (!ok) d.groups = backup;   // all or nothing
        return ok;
    });
    return ok;
}

QVariantMap TileModel::addFavoritesGroup(const QString &title, const QVariantList &items)
{
    QList<KickoffFavorites::Item> list;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString app = m.value(u"app"_s).toString();
        const QUrl url(m.value(u"url"_s).toString());
        if (!app.isEmpty() && app.size() <= 512) list << KickoffFavorites::Item{app, {}};
        else if (url.isLocalFile()) list << KickoffFavorites::Item{{}, url};
        if (list.size() >= KickoffFavorites::MaxItems) break;
    }
    KickoffFavorites::Result r;
    if (m_store && !m_store->document().readOnly)
        m_store->mutate([&](LayoutDocument &d) { r = KickoffFavorites::addGroup(d, list, title); return r.added > 0; });
    return {{u"added"_s, r.added}, {u"alreadyPinned"_s, r.alreadyPinned}, {u"groupId"_s, r.groupId}};
}

bool TileModel::undo() { return m_store && m_store->undo(); }
bool TileModel::redo() { return m_store && m_store->redo(); }
bool TileModel::canUndo() const { return m_store && m_store->canUndo(); }
bool TileModel::canRedo() const { return m_store && m_store->canRedo(); }

bool TileModel::nudgeTile(const QString &tileId, const QString &direction, bool push)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.nudgeTile(tileId, direction, push); });
    return ok;
}

bool TileModel::setFolderHeight(const QString &folderId, int height)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setFolderHeight(folderId, height); });
    return ok;
}

bool TileModel::growFolderAndDrop(const QString &tileId, const QString &folderId, int height, int x, int y, const QString &beforeId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) {
        const QList<Group> backup = d.groups;
        const Tile *f = d.findTile(folderId);
        const bool folderManual = f && (f->arrange.isEmpty() ? m_store->isManual() : f->arrange == u"manual");
        d.setFolderHeight(folderId, height);
        ok = folderManual ? d.placeInFolder(tileId, folderId, x, y) : d.moveInFolder(tileId, folderId, beforeId);
        if (!ok) d.groups = backup;   // all or nothing
        return ok;
    });
    return ok;
}

bool TileModel::moveInFolder(const QString &tileId, const QString &folderId, const QString &beforeId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.moveInFolder(tileId, folderId, beforeId); });
    return ok;
}

bool TileModel::placeInFolder(const QString &tileId, const QString &folderId, int x, int y)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.placeInFolder(tileId, folderId, x, y); });
    return ok;
}

bool TileModel::setFolderTitle(const QString &folderId, const QString &title)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setFolderTitle(folderId, title); });
    return ok;
}

bool TileModel::widenGroupAndDrop(const QString &tileId, const QString &groupId, int width, int x, int y)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) {
        const QList<Group> backup = d.groups;
        d.setGroupWidth(groupId, width);
        ok = m_store->isManual() ? d.placeTile(tileId, groupId, x, y) : d.moveTile(tileId, groupId, QString());
        if (!ok) d.groups = backup;   // all or nothing
        return ok;
    });
    return ok;
}

void TileModel::setManualPlacement(bool manual)
{
    m_manualSet = true;
    if (m_store) m_store->setManual(manual);
    if (manual == m_manual) return;
    m_manual = manual;
    Q_EMIT manualPlacementChanged();
}

bool TileModel::moveTile(const QString &tileId, const QString &groupId, const QString &beforeId, int newGroupColumn)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.moveTile(tileId, groupId, beforeId, newGroupColumn); });
    return ok;
}

bool TileModel::placeTile(const QString &tileId, const QString &groupId, int x, int y, int newGroupColumn)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.placeTile(tileId, groupId, x, y, newGroupColumn); });
    return ok;
}

bool TileModel::setTileNameHidden(const QString &tileId, bool hidden)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setTileNameHidden(tileId, hidden); });
    return ok;
}

bool TileModel::setTileStyle(const QString &tileId, const QString &style)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setTileStyle(tileId, style); });
    return ok;
}

bool TileModel::setTileColor(const QString &tileId, const QString &color)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setTileColor(tileId, color); });
    return ok;
}

bool TileModel::setTileImage(const QString &tileId, const QUrl &file)
{
    if (!m_store) return false;
    if (!file.isEmpty() && !file.isLocalFile()) return false;
    const QString path = file.isEmpty() ? QString() : file.toLocalFile();
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setTileImage(tileId, path); });
    return ok;
}

QVariantMap TileModel::previewMove(const QString &tileId, const QString &groupId, const QString &beforeId,
                                   const QString &underId) const
{
    QVariantMap out;
    if (!m_store || m_store->isManual()) return out;   // the store's mode, whoever set it
    const auto pos = previewPositions(m_store->document(), tileId, groupId, beforeId, underId, m_cellAligned);
    for (auto it = pos.cbegin(); it != pos.cend(); ++it) {
        out.insert(it.key(), QVariantMap{{QStringLiteral("x"), it.value().x()}, {QStringLiteral("y"), it.value().y()}});
    }
    return out;
}

QVariantMap TileModel::previewPlace(const QString &tileId, const QString &groupId, int x, int y) const
{
    QVariantMap out;
    if (!m_store || !m_store->isManual()) return out;
    const auto pos = previewPlacement(m_store->document(), tileId, groupId, x, y);
    for (auto it = pos.cbegin(); it != pos.cend(); ++it) {
        out.insert(it.key(), QVariantMap{{QStringLiteral("x"), it.value().x()}, {QStringLiteral("y"), it.value().y()}});
    }
    return out;
}

bool TileModel::moveTileUnder(const QString &tileId, const QString &anchorId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.moveTileUnder(tileId, anchorId); });
    return ok;
}

bool TileModel::setGroupTitle(const QString &groupId, const QString &title)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.setGroupTitle(groupId, title); });
    return ok;
}

bool TileModel::moveGroup(const QString &groupId, int column, const QString &beforeGroupId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.moveGroup(groupId, column, beforeGroupId); });
    return ok;
}

bool TileModel::mergeTiles(const QString &dragId, const QString &targetId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.mergeTiles(dragId, targetId); });
    return ok;
}

bool TileModel::moveIntoFolder(const QString &tileId, const QString &folderId)
{
    if (!m_store) return false;
    bool ok = false;
    m_store->mutate([&](LayoutDocument &d) { return ok = d.moveIntoFolder(tileId, folderId); });
    return ok;
}

QString TileModel::layoutJson() const
{
    return m_store ? QString::fromUtf8(m_store->document().toJson()) : QString();
}

bool TileModel::replaceLayout(const QString &json)
{
    if (!m_store || !m_store->isLoaded() || m_store->isReadOnly()) return false;
    LayoutDocument d;
    const auto r = LayoutDocument::fromJson(json.toUtf8(), &d);
    if (r != LayoutDocument::LoadResult::Ok && r != LayoutDocument::LoadResult::Empty) return false;
    m_store->replace(d);
    return true;
}

bool TileModel::resetToStarter()
{
    if (!m_store || !m_store->isLoaded() || m_store->isReadOnly()) return false;
    m_store->replace(LayoutStore::starter());
    return true;
}
