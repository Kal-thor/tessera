// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "layoutstore.h"
#include "tilelayout.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QHash>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QtConcurrent>

using namespace Tessera;

static constexpr int Backups = 3;

static std::function<LayoutDocument()> &starterProvider()
{
    static std::function<LayoutDocument()> p;
    return p;
}

void LayoutStore::setStarterProvider(std::function<LayoutDocument()> provider)
{
    starterProvider() = std::move(provider);
}

LayoutDocument LayoutStore::starter()
{
    return starterProvider() ? starterProvider()() : LayoutDocument();
}

void LayoutStore::replace(const LayoutDocument &doc)
{
    if (!m_loaded || m_doc.readOnly) return;
    const LayoutDocument before = m_doc;
    m_doc = doc;
    m_doc.readOnly = false;
    reflowAll();
    remember(before);
    Q_EMIT changed();
    m_saveTimer.stop();
    save();
}

std::shared_ptr<LayoutStore> LayoutStore::forId(const QString &layoutId)
{
    static QHash<QString, std::weak_ptr<LayoutStore>> registry;
    if (auto existing = registry.value(layoutId).lock()) {
        return existing;
    }
    std::shared_ptr<LayoutStore> store(new LayoutStore(layoutId));
    registry.insert(layoutId, store);
    return store;
}

bool LayoutStore::isValidId(const QString &layoutId)
{
    static const QRegularExpression re(QStringLiteral("^[A-Za-z0-9-]{1,64}$"));
    return re.match(layoutId).hasMatch();
}

QString LayoutStore::directory()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/tessera/layouts");
}

QString LayoutStore::path() const
{
    return directory() + u'/' + m_id + QStringLiteral(".json");
}

LayoutStore::LayoutStore(const QString &layoutId)
    : m_id(layoutId)
{
    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(500);
    connect(&m_saveTimer, &QTimer::timeout, this, &LayoutStore::save);
    connect(&m_watcher, &QFutureWatcherBase::finished, this, [this] {
        LoadOutcome out = m_watcher.result();
        m_doc = std::move(out.doc);
        m_loadNote = out.note;
        m_loaded = true;
        const bool fresh = out.fresh && starterProvider();
        if (fresh) m_doc = starter();   // first run: a starter layout instead of an empty menu
        const auto pending = std::exchange(m_pending, {});
        for (const auto &fn : pending) {
            fn(m_doc);
        }
        reflowAll();
        if (!pending.isEmpty() || fresh) {
            m_saveTimer.start();
        }
        Q_EMIT loaded();
        Q_EMIT changed();
    });
    m_watcher.setFuture(QtConcurrent::run(&LayoutStore::loadFromDisk, path()));
}

LayoutStore::LoadOutcome LayoutStore::loadFromDisk(const QString &path)
{
    LoadOutcome out;
    QStringList candidates{path};
    out.fresh = true;
    for (int i = 1; i <= Backups; ++i) {
        candidates << path + QStringLiteral(".bak%1").arg(i);
    }
    for (int i = 0; i < candidates.size(); ++i) {
        QFile f(candidates[i]);
        if (!f.exists()) {
            continue;
        }
        out.fresh = false;   // something was there (even if unusable): not a first run
        if (f.size() > LayoutDocument::MaxFileBytes || !f.open(QIODevice::ReadOnly)) {
            continue;
        }
        QString error;
        LayoutDocument doc;
        const auto result = LayoutDocument::fromJson(f.readAll(), &doc, &error);
        if (result == LayoutDocument::LoadResult::Ok || result == LayoutDocument::LoadResult::NewerVersion) {
            out.doc = std::move(doc);
            if (result == LayoutDocument::LoadResult::NewerVersion) {
                out.note = QStringLiteral("newer");
            } else if (i > 0) {
                out.note = QStringLiteral("restored-backup");
            }
            if (i > 0) {
                // keep the broken main file for inspection
                QFile::copy(path, path + QStringLiteral(".corrupt-") + QString::number(QDateTime::currentSecsSinceEpoch()));
            }
            return out;
        }
        qWarning("tessera: layout %s unusable: %s", qPrintable(candidates[i]), qPrintable(error));
    }
    return out; // nothing usable: empty layout (first run creates starter later)
}

void LayoutStore::reflowAll()
{
    m_doc.pruneEmpty(); // empty groups/folders disappear, also when loading older files
    for (Group &g : m_doc.groups) {
        arrangeGroup(g, m_manual, m_cellAligned);
        if (fitGroupWidth(g, m_manual)) arrangeGroup(g, m_manual, m_cellAligned);   // folders follow the new width
    }
}

void LayoutStore::setManual(bool manual)
{
    if (manual == m_manual) {
        return;
    }
    m_manual = manual;
    if (!m_loaded || m_doc.readOnly) {
        return;
    }
    if (!manual) {
        // keep the visual order the user arranged when going back to auto
        for (Group &g : m_doc.groups) sortByPosition(g.tiles);
    }
    reflowAll();
    Q_EMIT changed();
    m_saveTimer.start();
}

void LayoutStore::setCellAligned(bool cellAligned)
{
    if (cellAligned == m_cellAligned) return;
    m_cellAligned = cellAligned;
    if (!m_loaded || m_doc.readOnly || m_manual) return;
    reflowAll();
    Q_EMIT changed();
    m_saveTimer.start();
}

void LayoutStore::mutate(const std::function<bool(LayoutDocument &)> &fn)
{
    if (!m_loaded) {
        m_pending << fn;
        return;
    }
    if (m_doc.readOnly) {
        qWarning("tessera: layout was written by a newer version; not modifying it");
        return;
    }
    const LayoutDocument before = m_doc;
    if (fn(m_doc)) {
        reflowAll();
        remember(before);
        Q_EMIT changed();
        m_saveTimer.start();
    }
}

void LayoutStore::remember(const LayoutDocument &before)
{
    if (before.groups == m_doc.groups) return;   // nothing really changed: not a step
    m_undo << before;
    if (m_undo.size() > MaxUndo) m_undo.removeFirst();
    m_redo.clear();
    Q_EMIT undoChanged();
}

void LayoutStore::restore(QList<LayoutDocument> &from, QList<LayoutDocument> &to)
{
    to << m_doc;
    m_doc = from.takeLast();
    m_doc.readOnly = false;
    reflowAll();
    Q_EMIT undoChanged();
    Q_EMIT changed();
    m_saveTimer.start();
}

bool LayoutStore::undo()
{
    if (!m_loaded || m_doc.readOnly || m_undo.isEmpty()) return false;
    restore(m_undo, m_redo);
    return true;
}

bool LayoutStore::redo()
{
    if (!m_loaded || m_doc.readOnly || m_redo.isEmpty()) return false;
    restore(m_redo, m_undo);
    return true;
}

void LayoutStore::flush()
{
    if (m_saveTimer.isActive()) {
        m_saveTimer.stop();
        save();
    }
}

void LayoutStore::save()
{
    if (!m_loaded || m_doc.readOnly) {
        return;
    }
    QDir().mkpath(directory());
    const QString p = path();
    if (!m_rotated && QFile::exists(p)) {
        // once per session: keep the last known good versions
        QFile::remove(p + QStringLiteral(".bak%1").arg(Backups));
        for (int i = Backups - 1; i >= 1; --i) {
            QFile::rename(p + QStringLiteral(".bak%1").arg(i), p + QStringLiteral(".bak%1").arg(i + 1));
        }
        QFile::copy(p, p + QStringLiteral(".bak1"));
        m_rotated = true;
    }
    QSaveFile f(p);
    if (!f.open(QIODevice::WriteOnly)) {
        qWarning("tessera: cannot write %s", qPrintable(p));
        return;
    }
    f.write(m_doc.toJson());
    if (!f.commit()) {
        qWarning("tessera: commit failed for %s", qPrintable(p));
    }
}
