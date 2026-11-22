// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QByteArray>
#include <QList>
#include <QString>
#include <QUrl>
#include <QVariantMap>

namespace Tessera::Media
{

// What's playing, from an MPRIS player.
struct Track {
    QVariantMap metadata;   // org.mpris.MediaPlayer2.Player Metadata
    QString status;         // Playing | Paused | Stopped
    QString player;         // Identity ("Elisa")
    QString artPath;        // local cover file, if any (already resolved/downloaded)
};

struct PlayerState {
    QString service;
    QString status;
    qint64 changed = 0;     // when the status last changed (ms)
};

// The tessera.media feed; empty = nothing to show (clear the tile).
QByteArray feed(const Track &track);
// The player the tile follows: playing > paused; newest change wins. Empty = none.
QString pickPlayer(const QList<PlayerState> &players);

QString localArt(const QUrl &artUrl);           // file:// → path, else empty
bool needsDownload(const QUrl &artUrl);         // http(s) only
QString cachePath(const QString &cacheDir, const QUrl &artUrl);

} // namespace Tessera::Media
