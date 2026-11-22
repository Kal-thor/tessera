// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "launcherbadges.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusServiceWatcher>

using namespace Qt::StringLiterals;

LauncherBadges::LauncherBadges(QObject *parent)
    : QObject(parent)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    m_watcher = new QDBusServiceWatcher(this);
    m_watcher->setConnection(bus);
    m_watcher->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &service) {
        m_watcher->removeWatchedService(service);
        if (m_store.senderGone(service)) {
            ++m_revision;
            Q_EMIT changed();
        }
    });
    bus.connect(QString(), QString(), u"com.canonical.Unity.LauncherEntry"_s, u"Update"_s, this,
                SLOT(onUpdate(QString, QVariantMap)));
}

void LauncherBadges::onUpdate(const QString &appUri, const QVariantMap &properties)
{
    const QString sender = calledFromDBus() ? message().service() : QString();
    if (!sender.isEmpty() && !m_watcher->watchedServices().contains(sender) && m_watcher->watchedServices().size() < Tessera::BadgeStore::MaxApps)
        m_watcher->addWatchedService(sender);
    if (m_store.update(sender, appUri, properties)) {
        ++m_revision;
        Q_EMIT changed();
    }
}

QVariantMap LauncherBadges::badgeFor(const QString &storageId) const
{
    return m_store.badgeFor(storageId);
}
