// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "searchmodel.h"

#include <KRunner/Action>
#include <KRunner/QueryMatch>
#include <KService>
#include <QIcon>

SearchModel::SearchModel(QObject *parent)
    : KRunner::ResultsModel(parent)
{
    // Apps first, then the calculator and settings, as in the original.
    setFavoriteIds({QStringLiteral("krunner_services"),
                    QStringLiteral("calculator"),
                    QStringLiteral("krunner_systemsettings"),
                    QStringLiteral("baloosearch"),
                    QStringLiteral("krunner_placesrunner")});
}

bool SearchModel::runRow(int row)
{
    if (row < 0 || row >= rowCount()) {
        return false;
    }
    return run(index(row, 0));
}

QString SearchModel::categoryAt(int row) const
{
    return data(index(row, 0), CategoryRole).toString();
}

QVariantList SearchModel::actionsAt(int row) const
{
    QVariantList out;
    if (row < 0 || row >= rowCount()) return out;
    const auto match = data(index(row, 0), QueryMatchRole).value<KRunner::QueryMatch>();
    const auto actions = match.actions();
    for (const KRunner::Action &a : actions) {
        out << QVariantMap{{QStringLiteral("text"), a.text()}, {QStringLiteral("icon"), a.iconSource()}};
    }
    return out;
}

bool SearchModel::runActionAt(int row, int actionIndex)
{
    if (row < 0 || row >= rowCount()) return false;
    return runAction(index(row, 0), actionIndex);
}

QVariantMap SearchModel::pinTargetAt(int row) const
{
    if (row < 0 || row >= rowCount()) return {};
    const QModelIndex idx = index(row, 0);
    const auto match = data(idx, QueryMatchRole).value<KRunner::QueryMatch>();
    const QString title = data(idx, Qt::DisplayRole).toString();
    // Apps: the services runner sets data = applications:<storageId>
    const QUrl dataUrl = match.data().toUrl();
    if (dataUrl.scheme() == u"applications") {
        const KService::Ptr s = KService::serviceByStorageId(dataUrl.path());
        if (s && s->isValid()) {
            return {{QStringLiteral("kind"), QStringLiteral("app")}, {QStringLiteral("storageId"), s->storageId()},
                    {QStringLiteral("title"), s->name()}, {QStringLiteral("iconName"), s->icon()}};
        }
    }
    const auto urls = match.urls();
    for (const QUrl &u : urls) {
        if (u.isLocalFile() && u.toLocalFile().endsWith(QLatin1String(".desktop"))) {
            const KService s(u.toLocalFile());
            if (s.isValid() && s.isApplication() && !s.noDisplay()) {
                const KService::Ptr p = KService::serviceByMenuId(s.menuId());
                return {{QStringLiteral("kind"), QStringLiteral("app")}, {QStringLiteral("storageId"), p ? p->storageId() : s.storageId()},
                        {QStringLiteral("title"), s.name()}, {QStringLiteral("iconName"), s.icon()}};
            }
            continue; // e.g. settings modules: not pinnable as app tiles in v1
        }
        if (u.isValid() && (u.isLocalFile() || u.scheme() == u"http" || u.scheme() == u"https")) {
            return {{QStringLiteral("kind"), QStringLiteral("url")}, {QStringLiteral("url"), u},
                    {QStringLiteral("title"), title}, {QStringLiteral("iconName"), match.iconName()}};
        }
    }
    return {{QStringLiteral("kind"), QString()}};
}
