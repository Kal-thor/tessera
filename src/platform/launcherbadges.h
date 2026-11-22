// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QDBusContext>
#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include "badgestore.h"

class QDBusServiceWatcher;

// Unread counts and progress that apps publish for their launchers (the Unity LauncherEntry
// D-Bus signal, a public protocol also read by Plasma's task manager). Listens on the session
// bus; badges go away when the app that set them leaves the bus.
class LauncherBadges : public QObject, protected QDBusContext
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // bumps on every visible change, for QML bindings over badgeFor()
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit LauncherBadges(QObject *parent = nullptr);
    int revision() const { return m_revision; }
    // { count, countVisible, progress, progressVisible, urgent }, or {} for none
    Q_INVOKABLE QVariantMap badgeFor(const QString &storageId) const;

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void onUpdate(const QString &appUri, const QVariantMap &properties);

private:
    Tessera::BadgeStore m_store;
    QDBusServiceWatcher *m_watcher = nullptr;
    int m_revision = 0;
};
