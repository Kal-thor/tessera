// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QFutureWatcher>
#include <QObject>
#include <QTimer>
#include <memory>

#include "layoutdocument.h"

// Owns one layout file: async load with backup fallback, debounced atomic
// saves (QSaveFile), one backup rotation per session. Shared by every model
// that uses the same layout id.
class LayoutStore : public QObject
{
    Q_OBJECT
public:
    static std::shared_ptr<LayoutStore> forId(const QString &layoutId);
    static bool isValidId(const QString &layoutId);
    static QString directory();
    QString path() const;

    bool isLoaded() const { return m_loaded; }
    bool isReadOnly() const { return m_doc.readOnly; }
    QString loadNote() const { return m_loadNote; }
    const Tessera::LayoutDocument &document() const { return m_doc; }

    // Mutate through this so the change is reflowed, signalled and saved.
    void mutate(const std::function<bool(Tessera::LayoutDocument &)> &fn);
    void flush();
    // Replace the whole layout (restore from a backup, start over); saved right away.
    void replace(const Tessera::LayoutDocument &doc);
    // What a brand-new layout (no file yet) starts with; set once by the native module.
    static void setStarterProvider(std::function<Tessera::LayoutDocument()> provider);
    static Tessera::LayoutDocument starter();
    // Undo/redo of layout changes (everything through mutate() and replace()), this session only.
    static constexpr int MaxUndo = 50;
    bool canUndo() const { return !m_undo.isEmpty(); }
    bool canRedo() const { return !m_redo.isEmpty(); }
    int undoCount() const { return int(m_undo.size()); }
    bool undo();
    bool redo();
    bool isManual() const { return m_manual; }
    void setManual(bool manual);
    // Automatic arrangement packs tiles to single cells instead of 2x2 blocks.
    bool isCellAligned() const { return m_cellAligned; }
    void setCellAligned(bool cellAligned);

Q_SIGNALS:
    void loaded();
    void changed();
    void undoChanged();

private:
    explicit LayoutStore(const QString &layoutId);
    struct LoadOutcome {
        Tessera::LayoutDocument doc;
        QString note;
        bool fresh = false;   // no file and no backups: a new layout
    };
    static LoadOutcome loadFromDisk(const QString &path);
    void save();
    void reflowAll();

    void remember(const Tessera::LayoutDocument &before);   // an undo step, if anything changed
    void restore(QList<Tessera::LayoutDocument> &from, QList<Tessera::LayoutDocument> &to);

    QString m_id;
    Tessera::LayoutDocument m_doc;
    QList<Tessera::LayoutDocument> m_undo;
    QList<Tessera::LayoutDocument> m_redo;
    QString m_loadNote;
    bool m_loaded = false;
    bool m_rotated = false;
    bool m_manual = false;
    bool m_cellAligned = false;
    QTimer m_saveTimer;
    QFutureWatcher<LoadOutcome> m_watcher;
    QList<std::function<bool(Tessera::LayoutDocument &)>> m_pending; // mutations before load finished
};
