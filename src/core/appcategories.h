// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>

namespace Tessera {

// A top-level menu category (Development, Games, …) as the system menu defines it.
struct MenuGroup {
    QString id;         // the menu's relative path ("Development/")
    QString name;
    QString icon;
    QStringList apps;   // storage ids anywhere below it
};

struct AppCategory {
    QString id;
    QString name;
    QString icon;
    QStringList apps;   // only apps that are in the app list, in its order
    bool operator==(const AppCategory &) const = default;
};

// Categories for the app list, like Kickoff: menu groups with at least one listed app,
// ordered by name, then "Lost & Found" (id "lost") for listed apps no group has.
// `listed` is the app list in display order; `lostName` the translated title.
QList<AppCategory> appCategories(const QList<MenuGroup> &groups, const QStringList &listed, const QString &lostName);
}
