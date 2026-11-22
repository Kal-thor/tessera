// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "kickofffavoritesreader.h"
#include "kickofffavorites.h"

#include <KConfig>
#include <KConfigGroup>
#include <KService>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QRegularExpression>
#include <PlasmaActivities/Stats/Query>
#include <PlasmaActivities/Stats/ResultSet>
#include <PlasmaActivities/Stats/Terms>
#include <QFileInfo>

namespace KAStats = KActivities::Stats;
using namespace KAStats::Terms;
using namespace Qt::StringLiterals;

KickoffFavoritesReader::KickoffFavoritesReader(QObject *parent)
    : QObject(parent)
{
}

// The current activity, asked synchronously: Consumer and Activity::current() fill it in
// asynchronously, so a fresh reader would miss favourites linked to this activity.
static QString currentActivity()
{
    QDBusMessage call = QDBusMessage::createMethodCall(u"org.kde.ActivityManager"_s, u"/ActivityManager/Activities"_s,
                                                       u"org.kde.ActivityManager.Activities"_s, u"CurrentActivity"_s);
    const QDBusMessage reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 2000);
    const QString id = reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty() ? reply.arguments().first().toString() : QString();
    static const QRegularExpression re(u"^[A-Za-z0-9-]{1,64}$"_s);
    return re.match(id).hasMatch() ? id : QString();
}

QVariantMap KickoffFavoritesReader::read() const
{
    const QString activity = currentActivity();
    QStringList scopes{u":global"_s};
    if (!activity.isEmpty()) scopes << activity;
    const auto query = KAStats::Query(LinkedResources)
        | Agent{u"org.kde.plasma.favorites.applications"_s, u"org.kde.plasma.favorites.documents"_s}
        | Type::any() | Activity(scopes) | Limit(Tessera::KickoffFavorites::MaxItems * 2);
    QStringList linked;
    for (const KAStats::ResultSet::Result &r : KAStats::ResultSet(query)) linked << r.resource();

    // Kickoff's order: this activity's list first, then the global one, then other instances
    KConfig stats(u"kactivitymanagerd-statsrc"_s, KConfig::SimpleConfig);
    QStringList groups = stats.groupList().filter(u"Favorites-org.kde.plasma.kick"_s);
    auto rank = [&](const QString &g) {
        if (!activity.isEmpty() && g.endsWith(u'-' + activity)) return 0;
        return g.endsWith(u"-global"_s) ? 1 : 2;
    };
    std::stable_sort(groups.begin(), groups.end(), [&](const QString &a, const QString &b) { return rank(a) < rank(b); });
    QStringList ordering;
    for (const QString &g : std::as_const(groups)) {
        ordering << KConfigGroup(&stats, g).readEntry("ordering", QStringList());
        if (ordering.size() > 1000) break;
    }

    QVariantList items;
    int notInstalled = 0;
    for (const auto &i : Tessera::KickoffFavorites::ordered(linked, ordering)) {
        if (!i.app.isEmpty()) {
            const KService::Ptr s = KService::serviceByStorageId(i.app);
            if (!s || !s->isValid() || s->noDisplay()) { ++notInstalled; continue; }
            items << QVariantMap{{u"app"_s, s->storageId()}};
        } else {
            if (!QFileInfo::exists(i.url.toLocalFile())) { ++notInstalled; continue; }
            items << QVariantMap{{u"url"_s, i.url.toString()}};
        }
    }
    return {{u"items"_s, items}, {u"notInstalled"_s, notInstalled}};
}
