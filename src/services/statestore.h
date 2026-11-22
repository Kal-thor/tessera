// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QHash>
#include <QString>
#include <QStringList>

// Small per-user state that is not part of a layout: first-seen timestamps
// used for "Recently added". Stored as versioned JSON, written atomically.
class StateStore
{
public:
    static StateStore &instance();

    // Records unknown ids as first seen `now`. On the very first run (no file)
    // everything is seeded as "old" (0) so the user isn't flooded with "New".
    // Returns the timestamps for `ids`.
    QHash<QString, qint64> touchFirstSeen(const QStringList &ids, qint64 now);

    static QString path();

private:
    StateStore();
    void load();
    void save();
    QHash<QString, qint64> m_firstSeen;
    bool m_existed = false;
    bool m_loaded = false;
};
