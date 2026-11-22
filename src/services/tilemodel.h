// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QObject>
#include <QQmlParserStatus>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>
#include <memory>

class LayoutStore;

// QML view of one layout: groups with placed tiles, plus pin/unpin/resize.
class TileModel : public QObject, public QQmlParserStatus
{
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT
    Q_PROPERTY(QString layoutId READ layoutId WRITE setLayoutId NOTIFY layoutIdChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(bool readOnly READ readOnly NOTIFY changed)
    Q_PROPERTY(QString loadNote READ loadNote NOTIFY readyChanged)
    // [{ id, title, rows, tiles: [{ id, type, key, name, iconName, size, x, y, w, h, color, installed, url }] }]
    Q_PROPERTY(QVariantList groups READ groups NOTIFY changed)
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    Q_PROPERTY(int tileCount READ tileCount NOTIFY changed)
    // false: auto-reflow (list order); true: tiles stay where dropped, gaps allowed
    Q_PROPERTY(bool manualPlacement READ manualPlacement WRITE setManualPlacement NOTIFY manualPlacementChanged)
    // Automatic arrangement: true = single-cell packing (no 2x2 blocks)
    Q_PROPERTY(bool cellAligned READ cellAligned WRITE setCellAligned NOTIFY cellAlignedChanged)
    // Ctrl+Z / Ctrl+Shift+Z: undo and redo layout changes (this session)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY undoChanged)

public:
    explicit TileModel(QObject *parent = nullptr);
    ~TileModel() override;

    QString layoutId() const { return m_layoutId; }
    void setLayoutId(const QString &id);
    bool ready() const;
    bool readOnly() const;
    QString loadNote() const;
    QVariantList groups() const { return m_groups; }
    int revision() const { return m_revision; }
    int tileCount() const;

    Q_INVOKABLE static QString newLayoutId();
    Q_INVOKABLE bool isPinned(const QString &key) const;
    // Return the tile id (existing one if already pinned; empty if not loaded yet).
    Q_INVOKABLE QString pinApp(const QString &storageId);
    // the whole layout as JSON (backups), and replacing it (restore, start over)
    Q_INVOKABLE QString layoutJson() const;
    Q_INVOKABLE bool replaceLayout(const QString &json);
    Q_INVOKABLE bool resetToStarter();
    Q_INVOKABLE QString pinUrl(const QUrl &url, const QString &title, const QString &iconName);
    // a live tile (e.g. "tessera.clock"); size small|medium|wide|large
    Q_INVOKABLE QString pinLive(const QString &feedId, const QString &size);
    Q_INVOKABLE bool setLiveEnabled(const QString &tileId, bool enabled);
    // the menu was opened: pins from Dolphin, the desktop and tessera-ctl go to this layout
    Q_INVOKABLE void markActive();
    // Pins whatever a drag carried (Tessera app ids, .desktop files, other URLs,
    // task manager launcher URLs). Returns the tile ids, first one first.
    // appsOnly: only accept URLs that resolve to an application (used for task
    // manager drags, whose launcher URL can be a bare executable).
    Q_INVOKABLE QStringList pinDropped(const QStringList &storageIds, const QList<QUrl> &urls, bool appsOnly = false);
    Q_INVOKABLE void unpin(const QString &key);
    Q_INVOKABLE void removeTile(const QString &tileId);
    Q_INVOKABLE void resizeTile(const QString &tileId, const QString &size);
    // "" = accent colour. Returns false for invalid values.
    Q_INVOKABLE bool setTileColor(const QString &tileId, const QString &color);
    Q_INVOKABLE bool setTileNameHidden(const QString &tileId, bool hidden);
    Q_INVOKABLE bool setTileStyle(const QString &tileId, const QString &style);
    // Local file URL from a file dialog; empty URL removes the image.
    Q_INVOKABLE bool setTileImage(const QString &tileId, const QUrl &file);
    // KRunner match helpers: what a search result would pin as.
    Q_INVOKABLE static QString storageIdForUrl(const QUrl &url);

    bool manualPlacement() const { return m_manual; }
    void setManualPlacement(bool manual);
    bool cellAligned() const { return m_cellAligned; }
    void setCellAligned(bool cellAligned);
    Q_INVOKABLE bool setGroupWidth(const QString &groupId, int width);
    // Several groups at once (popup resize), saved as one change.
    Q_INVOKABLE bool setGroupWidths(const QVariantMap &widths);
    Q_INVOKABLE bool setFolderTitle(const QString &folderId, const QString &title);
    // "" = same as the menu, "auto", "manual"
    Q_INVOKABLE bool setFolderArrangement(const QString &folderId, const QString &mode);
    // a folder's own width (0 = the group's width)
    Q_INVOKABLE bool setFolderWidth(const QString &folderId, int width);
    // Import: a new group of small tiles ([{ app } | { url }], already pinned ones skipped).
    // { added, alreadyPinned, groupId }
    Q_INVOKABLE QVariantMap addFavoritesGroup(const QString &title, const QVariantList &items);
    Q_INVOKABLE bool undo();
    Q_INVOKABLE bool redo();
    bool canUndo() const;
    bool canRedo() const;
    // manual placement, keyboard: one cell; swap with what's in the way, or push it (Ctrl+Alt)
    Q_INVOKABLE bool nudgeTile(const QString &tileId, const QString &direction, bool push);
    // a folder's own height in rows (0 = fit the tiles)
    Q_INVOKABLE bool setFolderHeight(const QString &folderId, int height);
    // drag below an open folder's bottom edge: it grows and the tile drops in (all or nothing)
    Q_INVOKABLE bool growFolderAndDrop(const QString &tileId, const QString &folderId, int height, int x, int y, const QString &beforeId = QString());
    // drag past an open folder's right edge: widen it and drop the tile in (all or nothing)
    Q_INVOKABLE bool widenFolderAndDrop(const QString &tileId, const QString &folderId, int width, int x, int y, const QString &beforeId = QString());
    Q_INVOKABLE bool moveInFolder(const QString &tileId, const QString &folderId, const QString &beforeId);
    Q_INVOKABLE bool placeInFolder(const QString &tileId, const QString &folderId, int x, int y);
    // Drop past a group's right edge: widen it, then place (manual) or append (auto).
    Q_INVOKABLE bool widenGroupAndDrop(const QString &tileId, const QString &groupId, int width, int x, int y);
    // Drag and drop. groupId "" = a new group at the end.
    Q_INVOKABLE bool moveTile(const QString &tileId, const QString &groupId, const QString &beforeId, int newGroupColumn = 0);
    Q_INVOKABLE bool placeTile(const QString &tileId, const QString &groupId, int x, int y, int newGroupColumn = 0);
    Q_INVOKABLE bool moveTileUnder(const QString &tileId, const QString &anchorId);
    // Drag preview (Automatic arrangement): { tileId: { x, y } } after the given move,
    // computed on a copy. Empty in manual mode or if the move isn't possible.
    // manual placement: where tiles would be if tileId were dropped at (x, y) in groupId
    Q_INVOKABLE QVariantMap previewPlace(const QString &tileId, const QString &groupId, int x, int y) const;
    Q_INVOKABLE QVariantMap previewMove(const QString &tileId, const QString &groupId, const QString &beforeId,
                                        const QString &underId) const;
    Q_INVOKABLE bool setGroupTitle(const QString &groupId, const QString &title);
    Q_INVOKABLE bool moveGroup(const QString &groupId, int column, const QString &beforeGroupId);
    Q_INVOKABLE bool mergeTiles(const QString &dragId, const QString &targetId);
    Q_INVOKABLE bool moveIntoFolder(const QString &tileId, const QString &folderId);

    void classBegin() override {}
    void componentComplete() override;

Q_SIGNALS:
    void undoChanged();
    void layoutIdChanged();
    void readyChanged();
    void changed();
    void manualPlacementChanged();
    void cellAlignedChanged();

private:
    void attach();
    void rebuild();

    QString m_layoutId;
    std::shared_ptr<LayoutStore> m_store;
    QVariantList m_groups;
    int m_revision = 0;
    bool m_complete = false;
    bool m_manual = false;
    bool m_cellAligned = false;
    // Only models that set these drive the shared store. Others (e.g. the panel
    // button's drop target) must not reset the user's arrangement mode.
    bool m_manualSet = false;
    bool m_cellAlignedSet = false;
};
