// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QHash>
#include <QString>
#include <QVariantMap>

namespace Tessera {

// Launcher badges from the Unity LauncherEntry protocol (what Plasma's task manager also
// reads): apps send ("application://<id>.desktop", {count, count-visible, progress,
// progress-visible, urgent}) as partial updates. Values are validated and clamped; an app's
// badge goes away when the D-Bus sender that set it disappears.
class BadgeStore
{
public:
    static constexpr int MaxCount = 99999;
    static constexpr int MaxApps = 256;

    // true when something visible changed
    bool update(const QString &sender, const QString &appUri, const QVariantMap &properties);
    bool senderGone(const QString &sender);
    // { count, countVisible, progress, progressVisible, urgent }, empty when nothing shows
    QVariantMap badgeFor(const QString &storageId) const;
    int size() const { return int(m_entries.size()); }
    static QString storageIdFromUri(const QString &appUri);

private:
    struct Entry {
        QString sender;
        int count = 0;
        bool countVisible = false;
        double progress = 0;
        bool progressVisible = false;
        bool urgent = false;
        bool operator==(const Entry &) const = default;
    };
    QHash<QString, Entry> m_entries;
};
}
