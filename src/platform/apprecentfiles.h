// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QObject>
#include <QQmlParserStatus>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

namespace KActivities::Stats { class ResultModel; }

// The files one app opened recently (public PlasmaActivitiesStats, current activity), for
// its right-click menu, like Kickoff's. Only existing local files; app launchers skipped.
class AppRecentFiles : public QObject, public QQmlParserStatus
{
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT
    Q_PROPERTY(QString storageId READ storageId WRITE setStorageId NOTIFY storageIdChanged)
    Q_PROPERTY(int limit READ limit WRITE setLimit NOTIFY limitChanged)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)   // { url, name, iconName, isDir }
public:
    explicit AppRecentFiles(QObject *parent = nullptr);
    ~AppRecentFiles() override;
    QString storageId() const { return m_storageId; }
    void setStorageId(const QString &id);
    int limit() const { return m_limit; }
    void setLimit(int limit);
    QVariantList items() const { return m_items; }
    // removes this app's files from the activity history (what Kickoff's "Forget" does)
    Q_INVOKABLE void forget();

    void classBegin() override {}
    void componentComplete() override;

Q_SIGNALS:
    void storageIdChanged();
    void limitChanged();
    void itemsChanged();

private:
    QStringList agents() const;
    void rebuildQuery();
    void refresh();
    KActivities::Stats::ResultModel *m_source = nullptr;
    QString m_storageId;
    QVariantList m_items;
    int m_limit = 5;
    bool m_complete = false;
};
