// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "statestore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>

static constexpr int StateVersion = 1;
static constexpr qint64 MaxStateBytes = 4 * 1024 * 1024;

StateStore &StateStore::instance()
{
    static StateStore s;
    return s;
}

StateStore::StateStore() = default;

QString StateStore::path()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/tessera/state.json");
}

void StateStore::load()
{
    m_loaded = true;
    QFile f(path());
    if (!f.exists()) {
        return;
    }
    m_existed = true;
    if (f.size() > MaxStateBytes || !f.open(QIODevice::ReadOnly)) {
        return;
    }
    const auto doc = QJsonDocument::fromJson(f.readAll());
    const auto root = doc.object();
    if (root.value(u"format").toString() != u"tessera-state" || root.value(u"version").toInt() > StateVersion) {
        return; // unknown/newer: ignore, we'll only add, never fail
    }
    const auto seen = root.value(u"firstSeen").toObject();
    for (auto it = seen.begin(); it != seen.end(); ++it) {
        m_firstSeen.insert(it.key(), qint64(it.value().toDouble()));
    }
}

void StateStore::save()
{
    QJsonObject seen;
    for (auto it = m_firstSeen.cbegin(); it != m_firstSeen.cend(); ++it) {
        seen.insert(it.key(), double(it.value()));
    }
    QJsonObject root{{QStringLiteral("format"), QStringLiteral("tessera-state")}, {QStringLiteral("version"), StateVersion}, {QStringLiteral("firstSeen"), seen}};
    QDir().mkpath(QFileInfo(path()).absolutePath());
    QSaveFile f(path());
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
        f.commit();
    }
}

QHash<QString, qint64> StateStore::touchFirstSeen(const QStringList &ids, qint64 now)
{
    if (!m_loaded) {
        load();
    }
    bool changed = false;
    QHash<QString, qint64> out;
    out.reserve(ids.size());
    for (const QString &id : ids) {
        auto it = m_firstSeen.find(id);
        if (it == m_firstSeen.end()) {
            it = m_firstSeen.insert(id, m_existed ? now : 0);
            changed = true;
        }
        out.insert(id, it.value());
    }
    if (changed || !m_existed) {
        m_existed = true;
        save();
    }
    return out;
}
