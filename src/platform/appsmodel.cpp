// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "appsmodel.h"
#include "sectionkey.h"
#include "services/statestore.h"

#include <KApplicationTrader>
#include <KLocalizedString>
#include <KServiceGroup>
#include <KSycoca>
#include <QCollator>
#include <QDateTime>
#include <QtConcurrent>

using namespace Qt::StringLiterals;

static QList<AppEntry> buildApps();

// every app below a menu group (sub-menus included)
static void collect(const KServiceGroup::Ptr &group, QStringList &apps, int depth)
{
    if (!group || !group->isValid() || depth > 8) return;
    const KServiceGroup::List entries = group->entries(false, true, false, false);
    for (const KSycocaEntry::Ptr &e : entries) {
        if (e->isType(KST_KService)) {
            apps << static_cast<KService *>(e.data())->storageId();
        } else if (e->isType(KST_KServiceGroup)) {
            collect(KServiceGroup::Ptr(static_cast<KServiceGroup *>(e.data())), apps, depth + 1);
        }
    }
}

static QList<Tessera::MenuGroup> buildGroups()
{
    QList<Tessera::MenuGroup> out;
    const KServiceGroup::Ptr root = KServiceGroup::root();
    if (!root || !root->isValid()) return out;
    const KServiceGroup::List entries = root->entries(false, true, false, false);
    for (const KSycocaEntry::Ptr &e : entries) {
        if (!e->isType(KST_KServiceGroup)) continue;
        const KServiceGroup::Ptr g(static_cast<KServiceGroup *>(e.data()));
        if (g->noDisplay()) continue;
        Tessera::MenuGroup mg{g->relPath(), g->caption(), g->icon(), {}};
        collect(g, mg.apps, 0);
        out << mg;
    }
    return out;
}

static AppsModel::Built build()
{
    return {buildApps(), buildGroups()};
}

static QList<AppEntry> buildApps()
{
    // Runs on a worker thread. KSycoca gives each thread its own instance.
    const KService::List services = KApplicationTrader::query([](const KService::Ptr &s) {
        return !s->noDisplay() && s->showInCurrentDesktop() && s->showOnCurrentPlatform() && !s->exec().isEmpty();
    });
    QList<AppEntry> out;
    out.reserve(services.size());
    QSet<QString> seen;
    for (const KService::Ptr &s : services) {
        if (seen.contains(s->storageId())) {
            continue;
        }
        seen.insert(s->storageId());
        AppEntry e;
        e.storageId = s->storageId();
        e.name = s->name();
        e.genericName = s->genericName();
        e.comment = s->comment();
        e.icon = s->icon();
        e.entryPath = s->entryPath();
        e.keywords = s->keywords();
        e.section = Tessera::sectionKey(e.name);
        out.append(std::move(e));
    }
    QCollator coll;
    coll.setNumericMode(true);
    coll.setCaseSensitivity(Qt::CaseInsensitive);
    auto rank = [](const QString &s) { return s == u"#" ? 1 : s == u"&" ? 2 : 0; };
    std::sort(out.begin(), out.end(), [&](const AppEntry &a, const AppEntry &b) {
        if (a.section != b.section) {
            const int ra = rank(a.section), rb = rank(b.section);
            return ra != rb ? ra < rb : a.section < b.section;
        }
        return coll.compare(a.name, b.name) < 0;
    });
    return out;
}

AppsModel::AppsModel(QObject *parent)
    : QAbstractListModel(parent)
{
    connect(&m_watcher, &QFutureWatcherBase::finished, this, [this] {
        applyResult(m_watcher.result());
    });
    connect(KSycoca::self(), &KSycoca::databaseChanged, this, &AppsModel::reload);
    reload();
}

void AppsModel::reload()
{
    if (m_watcher.isRunning()) {
        m_reloadPending = true;
        return;
    }
    if (!m_loading) {
        m_loading = true;
        Q_EMIT loadingChanged();
    }
    m_watcher.setFuture(QtConcurrent::run(build));
}

void AppsModel::applyResult(Built built)
{
    QList<AppEntry> apps = std::move(built.apps);
    QStringList ids;
    ids.reserve(apps.size());
    for (const auto &a : std::as_const(apps)) {
        ids << a.storageId;
    }
    const auto firstSeen = StateStore::instance().touchFirstSeen(ids, QDateTime::currentSecsSinceEpoch());
    for (auto &a : apps) {
        a.firstSeen = firstSeen.value(a.storageId);
    }

    const int oldCount = count();
    beginResetModel();
    m_apps = std::move(apps);
    m_index.clear();
    QStringList sections;
    for (int i = 0; i < m_apps.size(); ++i) {
        m_index.insert(m_apps[i].storageId, i);
        if (sections.isEmpty() || sections.last() != m_apps[i].section) {
            sections << m_apps[i].section;
        }
    }
    endResetModel();
    QStringList listed;
    listed.reserve(m_apps.size());
    for (const AppEntry &a : std::as_const(m_apps)) listed << a.storageId;
    m_categories = Tessera::appCategories(built.groups, listed, i18nc("@title app category", "Lost & Found"));

    if (count() != oldCount) {
        Q_EMIT countChanged();
    }
    if (sections != m_sections) {
        m_sections = sections;
        Q_EMIT sectionsChanged();
    }
    Q_EMIT recentlyAddedChanged();
    Q_EMIT appsChanged();

    if (m_reloadPending) {
        m_reloadPending = false;
        reload();
    } else if (m_loading) {
        m_loading = false;
        Q_EMIT loadingChanged();
    }
}

bool AppsModel::isNew(const AppEntry &e) const
{
    return e.firstSeen > 0 && QDateTime::currentSecsSinceEpoch() - e.firstSeen < qint64(m_newDays) * 86400;
}

void AppsModel::setNewDays(int days)
{
    days = std::clamp(days, 0, 365);
    if (days == m_newDays) {
        return;
    }
    m_newDays = days;
    Q_EMIT newDaysChanged();
    Q_EMIT recentlyAddedChanged();
    if (!m_apps.isEmpty()) {
        Q_EMIT dataChanged(index(0), index(count() - 1), {IsNewRole});
    }
}

int AppsModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : count();
}

QVariant AppsModel::data(const QModelIndex &idx, int role) const
{
    if (!checkIndex(idx, CheckIndexOption::IndexIsValid)) {
        return {};
    }
    const AppEntry &e = m_apps.at(idx.row());
    switch (role) {
    case Qt::DisplayRole:
    case NameRole:
        return e.name;
    case StorageIdRole:
        return e.storageId;
    case GenericNameRole:
        return e.genericName;
    case CommentRole:
        return e.comment;
    case Qt::DecorationRole:
    case IconRole:
        return e.icon;
    case SectionRole:
        return e.section;
    case IsNewRole:
        return isNew(e);
    case EntryPathRole:
        return e.entryPath;
    }
    return {};
}

QHash<int, QByteArray> AppsModel::roleNames() const
{
    return {
        {StorageIdRole, "storageId"},
        {NameRole, "name"},
        {GenericNameRole, "genericName"},
        {CommentRole, "comment"},
        {IconRole, "iconName"},
        {SectionRole, "section"},
        {IsNewRole, "isNew"},
        {EntryPathRole, "entryPath"},
    };
}

int AppsModel::indexOfSection(const QString &section) const
{
    for (int i = 0; i < m_apps.size(); ++i) {
        if (m_apps[i].section == section) {
            return i;
        }
    }
    return -1;
}

int AppsModel::indexOfStorageId(const QString &storageId) const
{
    return m_index.value(storageId, -1);
}

QVariantMap AppsModel::get(int row) const
{
    if (row < 0 || row >= m_apps.size()) {
        return {};
    }
    const AppEntry &e = m_apps.at(row);
    return {
        {QStringLiteral("storageId"), e.storageId},
        {QStringLiteral("name"), e.name},
        {QStringLiteral("genericName"), e.genericName},
        {QStringLiteral("comment"), e.comment},
        {QStringLiteral("iconName"), e.icon},
        {QStringLiteral("section"), e.section},
        {QStringLiteral("isNew"), isNew(e)},
    };
}

QVariantList AppsModel::recentlyAdded() const
{
    QList<const AppEntry *> fresh;
    for (const auto &e : m_apps) {
        if (isNew(e)) {
            fresh << &e;
        }
    }
    std::sort(fresh.begin(), fresh.end(), [](auto a, auto b) {
        return a->firstSeen > b->firstSeen;
    });
    QVariantList out;
    for (int i = 0; i < fresh.size() && i < 3; ++i) {
        out << get(m_index.value(fresh[i]->storageId));
    }
    return out;
}

QVariantList AppsModel::categories() const
{
    QVariantList out;
    for (const auto &c : m_categories)
        out << QVariantMap{{u"id"_s, c.id}, {u"name"_s, c.name}, {u"icon"_s, c.icon}, {u"count"_s, int(c.apps.size())}};
    return out;
}

QVariantList AppsModel::appsIn(const QString &categoryId) const
{
    QVariantList out;
    for (const auto &c : m_categories) {
        if (c.id != categoryId) continue;
        for (const QString &id : c.apps) {
            const int row = m_index.value(id, -1);
            if (row < 0) continue;
            const AppEntry &e = m_apps[row];
            out << QVariantMap{{u"storageId"_s, e.storageId}, {u"name"_s, e.name}, {u"iconName"_s, e.icon},
                               {u"genericName"_s, e.genericName}, {u"comment"_s, e.comment}, {u"isNew"_s, isNew(e)}};
        }
    }
    return out;
}
