// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "fileusagemodel.h"

#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultModel>
#include <PlasmaActivities/Stats/Terms>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QUrl>

namespace KAStats = KActivities::Stats;
using namespace KAStats::Terms;
using namespace Qt::StringLiterals;

FileUsageModel::FileUsageModel(QObject *parent)
    : QObject(parent)
{
}

FileUsageModel::~FileUsageModel() = default;

void FileUsageModel::setMode(const QString &mode)
{
    const QString m = mode == u"frequent" ? u"frequent"_s : u"recent"_s;
    if (m == m_mode) {
        return;
    }
    m_mode = m;
    Q_EMIT modeChanged();
    rebuildQuery();
}

void FileUsageModel::setLimit(int limit)
{
    limit = std::clamp(limit, 0, 30);
    if (limit == m_limit) {
        return;
    }
    m_limit = limit;
    Q_EMIT limitChanged();
    rebuildQuery();
}

void FileUsageModel::componentComplete()
{
    m_complete = true;
    rebuildQuery();
}

void FileUsageModel::rebuildQuery()
{
    if (!m_complete) {
        return;
    }
    delete m_source;
    m_source = nullptr;
    if (m_limit > 0) {
        // over-fetch: deleted files are skipped
        auto query = KAStats::Query(UsedResources) | Agent::any() | Type::any() | Activity::current() | Url::file() | Limit(m_limit * 3);
        query = m_mode == u"frequent" ? query | HighScoredFirst : query | RecentlyUsedFirst;
        m_source = new KAStats::ResultModel(query, this);
        connect(m_source, &QAbstractItemModel::modelReset, this, &FileUsageModel::refresh);
        connect(m_source, &QAbstractItemModel::layoutChanged, this, &FileUsageModel::refresh);
        connect(m_source, &QAbstractItemModel::rowsInserted, this, &FileUsageModel::refresh);
        connect(m_source, &QAbstractItemModel::rowsRemoved, this, &FileUsageModel::refresh);
        connect(m_source, &QAbstractItemModel::rowsMoved, this, &FileUsageModel::refresh);
        connect(m_source, &QAbstractItemModel::dataChanged, this, &FileUsageModel::refresh);
    }
    refresh();
}

void FileUsageModel::refresh()
{
    QVariantList items;
    if (m_source) {
        for (int r = 0; r < m_source->rowCount() && items.size() < m_limit; ++r) {
            const QVariantMap item = itemFor(m_source->data(m_source->index(r, 0), KAStats::ResultModel::ResourceRole).toString());
            if (!item.isEmpty()) {
                items << item;
            }
        }
    }
    if (items != m_items) {
        m_items = items;
        Q_EMIT itemsChanged();
    }
}

QVariantMap FileUsageModel::itemFor(const QString &resource)
{
    QString path;
    if (resource.startsWith(u'/')) {
        path = resource;
    } else {
        const QUrl url(resource);
        if (!url.isLocalFile()) {
            return {};
        }
        path = url.toLocalFile();
    }
    const QFileInfo fi(path);
    if (!fi.exists()) {
        return {};
    }
    // app launchers are apps (they're in the app list), not documents
    if (fi.isFile() && fi.suffix() == u"desktop") {
        return {};
    }
    const bool dir = fi.isDir();
    return {
        {u"url"_s, QUrl::fromLocalFile(fi.absoluteFilePath()).toString()},
        {u"name"_s, fi.fileName().isEmpty() ? fi.absoluteFilePath() : fi.fileName()},   // "/" has no file name
        {u"iconName"_s, dir ? u"folder"_s : QMimeDatabase().mimeTypeForFile(fi).iconName()},
        {u"isDir"_s, dir},
    };
}
