// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QAbstractListModel>
#include <QFutureWatcher>
#include <QtQml/qqmlregistration.h>

#include "appcategories.h"

struct AppEntry {
    QString storageId;
    QString name;
    QString genericName;
    QString comment;
    QString icon;
    QString section;
    QString entryPath;
    QStringList keywords;
    qint64 firstSeen = 0;
};

// All launchable applications, A–Z, sectioned. Built off the GUI thread and
// rebuilt when KSycoca changes (apps installed/removed). Shared per engine.
class AppsModel : public QAbstractListModel
{
public:
    struct Built {
        QList<AppEntry> apps;
        QList<Tessera::MenuGroup> groups;
    };
private:
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(QStringList sections READ sections NOTIFY sectionsChanged)
    Q_PROPERTY(QVariantList recentlyAdded READ recentlyAdded NOTIFY recentlyAddedChanged)
    // the system menu's categories, like Kickoff: [{ id, name, icon, count }]
    Q_PROPERTY(QVariantList categories READ categories NOTIFY appsChanged)
    Q_PROPERTY(int newDays READ newDays WRITE setNewDays NOTIFY newDaysChanged)

public:
    enum Roles {
        StorageIdRole = Qt::UserRole + 1,
        NameRole,
        GenericNameRole,
        CommentRole,
        IconRole,
        SectionRole,
        IsNewRole,
        EntryPathRole,
    };
    Q_ENUM(Roles)

    explicit AppsModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool loading() const { return m_loading; }
    int count() const { return int(m_apps.size()); }
    QStringList sections() const { return m_sections; }
    QVariantList recentlyAdded() const;
    int newDays() const { return m_newDays; }
    void setNewDays(int days);

    QVariantList categories() const;
    // the apps of one category, in list order: [{ storageId, name, iconName, genericName, comment, isNew }]
    Q_INVOKABLE QVariantList appsIn(const QString &categoryId) const;
    Q_INVOKABLE int indexOfSection(const QString &section) const;
    Q_INVOKABLE int indexOfStorageId(const QString &storageId) const;
    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE bool isInstalled(const QString &storageId) const { return indexOfStorageId(storageId) >= 0; }
    Q_INVOKABLE void reload();

Q_SIGNALS:
    void loadingChanged();
    void countChanged();
    void sectionsChanged();
    void recentlyAddedChanged();
    void newDaysChanged();
    void appsChanged(); // after every (re)build

private:
    void applyResult(Built built);
    bool isNew(const AppEntry &e) const;

    QList<AppEntry> m_apps;
    QHash<QString, int> m_index;
    QStringList m_sections;
    QList<Tessera::AppCategory> m_categories;
    QFutureWatcher<Built> m_watcher;
    bool m_loading = false;
    bool m_reloadPending = false;
    int m_newDays = 7;
};
