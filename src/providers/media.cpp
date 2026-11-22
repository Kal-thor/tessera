// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "media.h"

#include <KLocalizedString>

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

using namespace Qt::StringLiterals;

namespace Tessera::Media
{


static QString str(const QVariant &v)
{
    if (v.metaType().id() == QMetaType::QStringList) return v.toStringList().join(u", "_s);
    if (v.metaType().id() == QMetaType::QString) return v.toString();
    return {};
}

QByteArray feed(const Track &t)
{
    if (t.status != u"Playing"_s && t.status != u"Paused"_s) return {};
    QString title = str(t.metadata.value(u"xesam:title"_s)).trimmed();
    if (title.isEmpty()) {
        const QUrl url(str(t.metadata.value(u"xesam:url"_s)));
        title = url.fileName();
    }
    if (title.isEmpty()) title = t.player;
    if (title.isEmpty()) return {};

    QStringList lines;
    const QString artist = str(t.metadata.value(u"xesam:artist"_s)).trimmed();
    const QString album = str(t.metadata.value(u"xesam:album"_s)).trimmed();
    if (!artist.isEmpty()) lines << artist;
    if (!album.isEmpty()) lines << album;
    if (t.status == u"Paused"_s) {
        lines << (t.player.isEmpty() ? i18n("Paused") : i18n("Paused in %1", t.player));
    } else if (!t.player.isEmpty() && t.player != title) {
        lines << t.player;
    }
    const QString icon = t.status == u"Playing"_s ? u"media-playback-start"_s : u"media-playback-pause"_s;

    QJsonArray frames;
    if (!t.artPath.isEmpty()) frames << QJsonObject{{u"title"_s, title}, {u"image"_s, t.artPath}};
    frames << QJsonObject{{u"title"_s, title}, {u"icon"_s, icon}, {u"text"_s, QJsonArray::fromStringList(lines.mid(0, 5))}};
    return QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, u"tessera.media"_s},
                                     {u"template"_s, u"peek"_s}, {u"ttl"_s, 6 * 3600}, {u"flipInterval"_s, 8}, {u"frames"_s, frames}})
        .toJson(QJsonDocument::Compact);
}

QString pickPlayer(const QList<PlayerState> &players)
{
    auto rank = [](const QString &s) { return s == u"Playing"_s ? 2 : s == u"Paused"_s ? 1 : 0; };
    const PlayerState *best = nullptr;
    for (const PlayerState &p : players) {
        if (rank(p.status) == 0) continue;
        if (!best || rank(p.status) > rank(best->status) || (rank(p.status) == rank(best->status) && p.changed > best->changed)) best = &p;
    }
    return best ? best->service : QString();
}

QString localArt(const QUrl &artUrl)
{
    return artUrl.isLocalFile() ? artUrl.toLocalFile() : QString();
}

bool needsDownload(const QUrl &artUrl)
{
    return artUrl.scheme() == u"https"_s || artUrl.scheme() == u"http"_s;
}

QString cachePath(const QString &cacheDir, const QUrl &artUrl)
{
    const QByteArray hash = QCryptographicHash::hash(artUrl.toEncoded(), QCryptographicHash::Sha256).toHex().left(32);
    return cacheDir + u'/' + QString::fromLatin1(hash) + u".img"_s;
}

} // namespace Tessera::Media
