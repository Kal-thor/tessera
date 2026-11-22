// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "apprecentfiles.h"
#include "fileusagemodel.h"
#include "recentagents.h"

#include <KService>
#include <KShell>
#include <PlasmaActivities/Stats/Cleaning>
#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultModel>
#include <PlasmaActivities/Stats/Terms>
#include <QStandardPaths>

#include <algorithm>

namespace KAStats = KActivities::Stats;
using namespace KAStats::Terms;
using namespace Qt::StringLiterals;

AppRecentFiles::AppRecentFiles(QObject *parent)
    : QObject(parent)
{
}

AppRecentFiles::~AppRecentFiles() = default;

void AppRecentFiles::setStorageId(const QString &id)
{
    if (id == m_storageId) return;
    m_storageId = id;
    Q_EMIT storageIdChanged();
    rebuildQuery();
}

void AppRecentFiles::setLimit(int limit)
{
    limit = std::clamp(limit, 0, 15);
    if (limit == m_limit) return;
    m_limit = limit;
    Q_EMIT limitChanged();
    rebuildQuery();
}

void AppRecentFiles::componentComplete()
{
    m_complete = true;
    rebuildQuery();
}

QStringList AppRecentFiles::agents() const
{
    const KService::Ptr service = KService::serviceByStorageId(m_storageId);
    if (!service || !service->isValid()) return {};
    QString program;
    const QStringList exec = KShell::splitArgs(service->exec());
    if (!exec.isEmpty()) {
        program = exec.first();
        if (!program.startsWith(u'/')) program = QStandardPaths::findExecutable(program);
    }
    return Tessera::RecentAgents::agentsFor(service->storageId(), program);
}

void AppRecentFiles::rebuildQuery()
{
    if (!m_complete) return;
    delete m_source;
    m_source = nullptr;
    const QStringList agentList = m_limit > 0 ? agents() : QStringList();
    if (!agentList.isEmpty()) {
        // over-fetch: deleted files are skipped
        const auto query = KAStats::Query(UsedResources) | RecentlyUsedFirst | Agent(agentList) | Type::any()
            | Activity::current() | Url::file() | Limit(m_limit * 3);
        m_source = new KAStats::ResultModel(query, this);
        connect(m_source, &QAbstractItemModel::modelReset, this, &AppRecentFiles::refresh);
        connect(m_source, &QAbstractItemModel::layoutChanged, this, &AppRecentFiles::refresh);
        connect(m_source, &QAbstractItemModel::rowsInserted, this, &AppRecentFiles::refresh);
        connect(m_source, &QAbstractItemModel::rowsRemoved, this, &AppRecentFiles::refresh);
        connect(m_source, &QAbstractItemModel::rowsMoved, this, &AppRecentFiles::refresh);
        connect(m_source, &QAbstractItemModel::dataChanged, this, &AppRecentFiles::refresh);
    }
    refresh();
}

void AppRecentFiles::refresh()
{
    QVariantList items;
    if (m_source) {
        for (int r = 0; r < m_source->rowCount() && items.size() < m_limit; ++r) {
            const QVariantMap item = FileUsageModel::itemFor(m_source->data(m_source->index(r, 0), KAStats::ResultModel::ResourceRole).toString());
            if (!item.isEmpty()) items << item;
        }
    }
    if (items != m_items) {
        m_items = items;
        Q_EMIT itemsChanged();
    }
}

void AppRecentFiles::forget()
{
    const QStringList agentList = agents();
    if (agentList.isEmpty()) return;
    KAStats::forgetResources(KAStats::Query(UsedResources) | Agent(agentList) | Type::any() | Activity::current() | Url::file());
    // the result model updates by itself; clear now so the menu doesn't show stale rows
    if (!m_items.isEmpty()) {
        m_items.clear();
        Q_EMIT itemsChanged();
    }
}
