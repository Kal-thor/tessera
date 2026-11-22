// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "media.h"
#include "feedvalidator.h"

#include <QFile>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;
using namespace Tessera;

class TestMedia : public QObject
{
    Q_OBJECT

    static QVariantMap meta(const QString &title, const QStringList &artists, const QString &album = {}, const QString &art = {})
    {
        QVariantMap m{{u"xesam:title"_s, title}, {u"xesam:artist"_s, artists}};
        if (!album.isEmpty()) m.insert(u"xesam:album"_s, album);
        if (!art.isEmpty()) m.insert(u"mpris:artUrl"_s, art);
        return m;
    }
    static FeedSnapshot parse(const QByteArray &json)
    {
        FeedSnapshot s;
        QString err;
        if (!validateFeed(json, u"tessera.media"_s, &s, &err)) qWarning() << err << json;
        return s;
    }

private Q_SLOTS:
    void playingWithArt()
    {
        QTemporaryDir dir;
        const QString art = dir.filePath(u"cover.jpg"_s);
        QFile f(art);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("jpg");
        f.close();
        Media::Track t{meta(u"Clair de lune"_s, {u"Debussy"_s, u"Someone"_s}, u"Suite"_s), u"Playing"_s, u"Elisa"_s, art};
        const FeedSnapshot s = parse(Media::feed(t));
        QCOMPARE(s.templ, u"peek"_s);
        QCOMPARE(s.frames.size(), 2);
        QCOMPARE(s.frames[0].image, art);                          // the cover first
        QCOMPARE(s.frames[0].title, u"Clair de lune"_s);
        QCOMPARE(s.frames[1].title, u"Clair de lune"_s);
        QCOMPARE(s.frames[1].text, (QStringList{u"Debussy, Someone"_s, u"Suite"_s, u"Elisa"_s}));
        QCOMPARE(s.frames[1].icon, u"media-playback-start"_s);
    }
    void pausedWithoutArt()
    {
        Media::Track t{meta(u"Song"_s, {u"Band"_s}), u"Paused"_s, u"mpv"_s, {}};
        const FeedSnapshot s = parse(Media::feed(t));
        QCOMPARE(s.frames.size(), 1);
        QCOMPARE(s.frames[0].icon, u"media-playback-pause"_s);
        QVERIFY(s.frames[0].text.join(u' ').contains(u"Paused"_s));
    }
    void titleFallbacks()
    {
        // no title: the file name from xesam:url, then the player's name
        QVariantMap m{{u"xesam:url"_s, u"file:///home/user/Music/My%20Track.flac"_s}};
        QCOMPARE(parse(Media::feed({m, u"Playing"_s, u"mpv"_s, {}})).frames[0].title, u"My Track.flac"_s);
        QCOMPARE(parse(Media::feed({{}, u"Playing"_s, u"Chromium"_s, {}})).frames[0].title, u"Chromium"_s);
    }
    void nothingToShow()
    {
        QVERIFY(Media::feed({meta(u"x"_s, {}), u"Stopped"_s, u"Elisa"_s, {}}).isEmpty());   // stopped: clear the tile
        QVERIFY(Media::feed({{}, u"Playing"_s, QString(), {}}).isEmpty());                 // nothing at all
    }
    void strangeMetadata()
    {
        // artist as a plain string, numbers, huge strings: still a valid feed
        QVariantMap m{{u"xesam:title"_s, QString(5000, u'x')}, {u"xesam:artist"_s, u"Solo"_s}, {u"xesam:album"_s, 42}};
        const FeedSnapshot s = parse(Media::feed({m, u"Playing"_s, u"p"_s, {}}));
        QCOMPARE(s.frames.size(), 1);
        QCOMPARE(s.frames[0].title.size(), 60);
        QCOMPARE(s.frames[0].text.value(0), u"Solo"_s);
    }
    void pickPlayer()
    {
        // playing beats paused beats stopped; ties: the most recently changed
        const QList<Media::PlayerState> ps{{u"a"_s, u"Paused"_s, 5}, {u"b"_s, u"Playing"_s, 1}, {u"c"_s, u"Playing"_s, 3}, {u"d"_s, u"Stopped"_s, 9}};
        QCOMPARE(Media::pickPlayer(ps), u"c"_s);
        QCOMPARE(Media::pickPlayer({{u"a"_s, u"Paused"_s, 5}, {u"d"_s, u"Stopped"_s, 9}}), u"a"_s);
        QCOMPARE(Media::pickPlayer({{u"d"_s, u"Stopped"_s, 9}}), QString());
        QCOMPARE(Media::pickPlayer({}), QString());
    }
    void artLocations()
    {
        QCOMPARE(Media::localArt(QUrl(u"file:///tmp/cover.png"_s)), u"/tmp/cover.png"_s);
        QVERIFY(Media::localArt(QUrl(u"https://i.scdn.co/image/ab67"_s)).isEmpty());   // needs downloading
        QVERIFY(Media::needsDownload(QUrl(u"https://i.scdn.co/image/ab67"_s)));
        QVERIFY(Media::needsDownload(QUrl(u"http://example.com/a.jpg"_s)));
        QVERIFY(!Media::needsDownload(QUrl(u"file:///tmp/a.png"_s)));
        QVERIFY(!Media::needsDownload(QUrl(u"data:image/png;base64,AAAA"_s)));
        QVERIFY(!Media::needsDownload(QUrl(u"ftp://x/y"_s)));
        const QString a = Media::cachePath(u"/cache"_s, QUrl(u"https://x/1.jpg"_s));
        QVERIFY(a.startsWith(u"/cache/"_s));
        QVERIFY(a != Media::cachePath(u"/cache"_s, QUrl(u"https://x/2.jpg"_s)));
        QCOMPARE(a, Media::cachePath(u"/cache"_s, QUrl(u"https://x/1.jpg"_s)));
        QVERIFY(!a.mid(7).contains(u'/'));
    }
};

QTEST_GUILESS_MAIN(TestMedia)
#include "tst_media.moc"
