// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Reads Kickoff's favourites for importing: Plasma activity "linked resources" (public
// PlasmaActivitiesStats; current activity + global), in the order Kickoff shows them
// (kactivitymanagerd-statsrc, read only). Nothing of Kickoff's is changed.
class KickoffFavoritesReader : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    explicit KickoffFavoritesReader(QObject *parent = nullptr);
    // { items: [{ app } | { url }], notInstalled: n } — apps that are no longer installed and
    // files that no longer exist are left out and counted
    Q_INVOKABLE QVariantMap read() const;
};
