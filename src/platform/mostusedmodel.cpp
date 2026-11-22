// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "mostusedmodel.h"

#include <KService>
#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultModel>
#include <PlasmaActivities/Stats/Terms>

namespace KAStats = KActivities::Stats;
using namespace KAStats::Terms;

MostUsedModel::MostUsedModel(QObject *parent)
    : QObject(parent)
{
}

MostUsedModel::~MostUsedModel() = default;

void MostUsedModel::setLimit(int limit)
{
    limit = std::clamp(limit, 0, 30);
    if (limit == m_limit) {
        return;
    }
    m_limit = limit;
    Q_EMIT limitChanged();
    rebuildQuery();
}

void MostUsedModel::componentComplete()
{
    m_complete = true;
    rebuildQuery();
}

void MostUsedModel::rebuildQuery()
{
    if (!m_complete) {
        return;
    }
    delete m_source;
    m_source = nullptr;
    if (m_limit > 0) {
        // Over-fetch: some resources may point at uninstalled apps.
        auto query = KAStats::Query(UsedResources) | HighScoredFirst | Agent::any() | Type::any() | Activity::current()
            | Url::startsWith(QStringLiteral("applications:")) | Limit(m_limit * 2);
        m_source = new KAStats::ResultModel(query, this);
        connect(m_source, &QAbstractItemModel::modelReset, this, &MostUsedModel::refresh);
        connect(m_source, &QAbstractItemModel::layoutChanged, this, &MostUsedModel::refresh);
        connect(m_source, &QAbstractItemModel::rowsInserted, this, &MostUsedModel::refresh);
        connect(m_source, &QAbstractItemModel::rowsRemoved, this, &MostUsedModel::refresh);
        connect(m_source, &QAbstractItemModel::rowsMoved, this, &MostUsedModel::refresh);
        connect(m_source, &QAbstractItemModel::dataChanged, this, &MostUsedModel::refresh);
    }
    refresh();
}

void MostUsedModel::refresh()
{
    QVariantList items;
    if (m_source) {
        for (int r = 0; r < m_source->rowCount() && items.size() < m_limit; ++r) {
            QString res = m_source->data(m_source->index(r, 0), KAStats::ResultModel::ResourceRole).toString();
            if (!res.startsWith(u"applications:")) {
                continue;
            }
            res = res.mid(int(qstrlen("applications:")));
            const KService::Ptr s = KService::serviceByStorageId(res);
            if (!s || !s->isValid() || s->noDisplay()) {
                continue;
            }
            items << QVariantMap{
                {QStringLiteral("storageId"), s->storageId()},
                {QStringLiteral("name"), s->name()},
                {QStringLiteral("iconName"), s->icon()},
                {QStringLiteral("genericName"), s->genericName()},
                {QStringLiteral("comment"), s->comment()},
            };
        }
    }
    if (items != m_items) {
        m_items = items;
        Q_EMIT itemsChanged();
    }
}
