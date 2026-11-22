// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

namespace KActivities { class Consumer; }

// Layouts per Activity: the current Activity (public PlasmaActivities) and the choice of
// layout for it (core ActivityLayouts). A new layout is created empty on disk.
class ActivityLayoutSource : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString currentActivity READ currentActivity NOTIFY currentActivityChanged)
public:
    explicit ActivityLayoutSource(QObject *parent = nullptr);
    QString currentActivity() const;
    // { layoutId, map, created }
    Q_INVOKABLE QVariantMap choose(const QStringList &map, const QString &currentLayoutId) const;

Q_SIGNALS:
    void currentActivityChanged();

private:
    KActivities::Consumer *m_consumer = nullptr;
};
