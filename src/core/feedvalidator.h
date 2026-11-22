// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QByteArray>
#include <QList>
#include <QString>
#include <QStringList>
#include <QVariantMap>

namespace Tessera
{

// Live tile feeds: data only, rendered by fixed QML templates. Schema "tessera-feed" v1
// (docs/LIVE-TILES.md). Everything here is defensive: input comes from any process.

constexpr qsizetype MaxFeedBytes = 64 * 1024;
constexpr int MaxFeedDepth = 6;
constexpr int MaxFrames = 5;
constexpr int MaxLines = 5;
constexpr int MaxTitle = 60;
constexpr int MaxText = 200;
constexpr qint64 MaxFeedImageBytes = 2 * 1024 * 1024;

struct FeedFrame {
    QString title;
    int count = -1;     // -1 = none
    QStringList text;
    QString image;      // validated absolute local path, or empty
    QString icon;       // theme icon name (no paths), or empty
    QVariantMap toVariant() const;
};

struct FeedSnapshot {
    QString id;
    QString templ;      // text | counter | image | peek | list | glance
    int ttl = 86400;    // seconds the data stays valid
    int badge = -1;     // -1 = none
    int flipInterval = 8;
    QString accent;     // "#rrggbb" or empty
    QList<FeedFrame> frames;
    QStringList warnings; // dropped keys and values (logged once by the store)
    QVariantMap toVariant() const;
};

bool isValidFeedId(const QString &id);
// The feed an app tile shows: its storage id minus ".desktop" (empty if not a valid id).
QString feedIdForApp(const QString &storageId);
// Validates `json`. If `expectedId` isn't empty, the feed's id must match it (file name,
// D-Bus argument). On failure returns false with a short reason; `out` is untouched.
bool validateFeed(const QByteArray &json, const QString &expectedId, FeedSnapshot *out, QString *error);

} // namespace Tessera
