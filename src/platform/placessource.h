// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QObject>
#include <QPersistentModelIndex>
#include <QUrl>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class KFilePlacesModel;

// The places panel's places, network locations and drives: Dolphin's list
// (KFilePlacesModel, public KIO API), so bookmarks added in Dolphin show up here.
class PlacesSource : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QVariantList places READ places NOTIFY changed)
    Q_PROPERTY(QVariantList network READ network NOTIFY changed)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
public:
    explicit PlacesSource(QObject *parent = nullptr);
    ~PlacesSource() override;

    QVariantList places() const { return m_places; }
    QVariantList network() const { return m_network; }
    QVariantList devices() const { return m_devices; }

    // Opens an entry (mounting a drive first if needed). Returns false for unknown ids.
    Q_INVOKABLE bool open(int id);
    Q_INVOKABLE bool eject(int id);   // safely remove / eject a drive
    // name, iconName, exists for any URL (favourites); places keep their own name and icon
    Q_INVOKABLE QVariantMap describe(const QString &url) const;
    // unique, valid, at most 50, no script-like schemes
    Q_INVOKABLE static QStringList sanitizeFavorites(const QStringList &urls);

    // tests only: add/remove a place without touching the user's list
    void addTestPlace(const QString &name, const QUrl &url);
    void removeTestPlace(const QUrl &url);

Q_SIGNALS:
    void changed();
    void openRequested(const QUrl &url);   // emitted after a successful open (for tests and closing)

private:
    void rebuild();
    void openUrl(const QUrl &url);

    KFilePlacesModel *m_model = nullptr;
    QList<QPersistentModelIndex> m_entries;   // id → model row
    QVariantList m_places, m_network, m_devices;
    QPersistentModelIndex m_pendingOpen;
};
