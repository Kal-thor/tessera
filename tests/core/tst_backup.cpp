// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QJsonDocument>
#include <QJsonObject>
#include <QTest>

#include "backup.h"
#include "starterlayout.h"
#include "tilelayout.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

class TestBackup : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void roundTrip()
    {
        LayoutDocument d;
        const QString a = d.pinApp(u"org.kde.kate.desktop"_s);
        d.pinLive(u"tessera.clock"_s, TileSize::Wide);
        d.setTileColor(a, u"clearmatte"_s);
        const QVariantMap settings{{u"tileColor"_s, u"clear"_s}, {u"tileScale"_s, 80}, {u"launcherFloat"_s, true},
                                   {u"placesFavorites"_s, QStringList{u"file:///home/user/Downloads"_s}},
                                   {u"glassClarity"_s, 30.0}, {u"layoutId"_s, u"abc"_s}};
        const QByteArray bytes = Backup::serialize(d, settings);
        Backup::Contents c;
        QString error;
        QVERIFY2(Backup::parse(bytes, &c, &error), qPrintable(error));
        QCOMPARE(c.layout.groups, d.groups);
        QCOMPARE(c.settings.value(u"tileColor"_s).toString(), u"clear"_s);
        QCOMPARE(c.settings.value(u"tileScale"_s).toInt(), 80);
        QCOMPARE(c.settings.value(u"launcherFloat"_s).toBool(), true);
        QCOMPARE(c.settings.value(u"placesFavorites"_s).toStringList(), QStringList{u"file:///home/user/Downloads"_s});
        QVERIFY2(!c.settings.contains(u"layoutId"_s), "the widget's own layout id isn't carried over");
        QVERIFY(QJsonDocument::fromJson(bytes).object().value(u"format").toString() == u"tessera-backup");
    }

    void rejectsBadFiles_data()
    {
        QTest::addColumn<QByteArray>("data");
        QTest::newRow("empty") << QByteArray();
        QTest::newRow("not json") << QByteArray("hello");
        QTest::newRow("array") << QByteArray("[]");
        QTest::newRow("wrong format") << QByteArray(R"x({"format":"tessera-layout","version":1,"layout":{}})x");
        QTest::newRow("no version") << QByteArray(R"x({"format":"tessera-backup","layout":{}})x");
        QTest::newRow("newer") << QByteArray(R"x({"format":"tessera-backup","version":99,"layout":{}})x");
        QTest::newRow("no layout") << QByteArray(R"x({"format":"tessera-backup","version":1})x");
        QTest::newRow("bad layout") << QByteArray(R"x({"format":"tessera-backup","version":1,"layout":{"format":"x","groups":7}})x");
        QTest::newRow("too large") << QByteArray(Backup::MaxBytes + 1, ' ');
    }
    void rejectsBadFiles()
    {
        QFETCH(QByteArray, data);
        Backup::Contents c;
        QString error;
        QVERIFY(!Backup::parse(data, &c, &error));
        QVERIFY(!error.isEmpty());
    }

    void settingsAreCleaned()
    {
        QVariantMap in{{u"ok"_s, u"x"_s}, {u"bad key!"_s, 1}, {u"_lead"_s, 1}, {u"map"_s, QVariantMap{{u"a"_s, 1}}},
                       {u"huge"_s, QString(Backup::MaxString + 1, u'a')}, {u"mixed"_s, QVariantList{u"a"_s, 3}},
                       {u"list"_s, QVariantList{u"a"_s, u"b"_s}}};
        for (int i = 0; i < 400; ++i) in.insert(u"z%1"_s.arg(i, 3, 10, QLatin1Char('0')), i);
        const QVariantMap out = Backup::cleanSettings(in);
        QVERIFY(out.contains(u"ok"_s));
        QCOMPARE(out.value(u"list"_s).toStringList(), (QStringList{u"a"_s, u"b"_s}));
        for (const QString &k : {u"bad key!"_s, u"_lead"_s, u"map"_s, u"huge"_s, u"mixed"_s}) QVERIFY2(!out.contains(k), qPrintable(k));
        QVERIFY(out.size() <= Backup::MaxSettings);
    }

    void starterUsesWhatIsInstalled()
    {
        const QStringList have{u"org.kde.dolphin.desktop"_s, u"org.kde.kate.desktop"_s, u"chromium.desktop"_s, u"firefox.desktop"_s,
                               u"mpv.desktop"_s, u"vlc.desktop"_s, u"systemsettings.desktop"_s};
        const LayoutDocument d = starterLayout([&](const QString &id) { return have.contains(id); });
        QStringList titles;
        for (const Group &g : d.groups) titles << g.title;
        QCOMPARE(titles, (QStringList{u"Productivity"_s, u"Web"_s, u"Media"_s}));
        auto keys = [](const Group &g) { QStringList k; for (const Tile &t : g.tiles) k << (t.type == u"live" ? t.feed : t.app); return k; };
        QCOMPARE(keys(d.groups[0]), (QStringList{u"tessera.clock"_s, u"tessera.weather"_s, u"org.kde.dolphin.desktop"_s,
                                                 u"org.kde.kate.desktop"_s, u"systemsettings.desktop"_s}));
        QCOMPARE(keys(d.groups[1]), QStringList{u"firefox.desktop"_s});          // first preference wins, once
        QCOMPARE(keys(d.groups[2]), (QStringList{u"tessera.media"_s, u"vlc.desktop"_s}));   // vlc is listed before mpv
        QCOMPARE(d.groups[0].tiles[0].size, TileSize::Wide);
        QCOMPARE(d.groups[2].tiles[0].size, TileSize::Medium);
        QCOMPARE(d.groups[0].column, 0);
        QCOMPARE(d.groups[1].column, 1);
        // valid placement once arranged, like any layout
        LayoutDocument copy = d;
        for (Group &g : copy.groups) { arrangeGroup(g, false, false); QVERIFY(isValidPlacement(g.tiles, g.width)); }
        // and it survives a save/load
        LayoutDocument back;
        QCOMPARE(LayoutDocument::fromJson(d.toJson(), &back), LayoutDocument::LoadResult::Ok);
    }

    void starterWithNothingInstalled()
    {
        const LayoutDocument d = starterLayout([](const QString &) { return false; });
        QCOMPARE(d.groups.size(), 2);                        // Web had only apps: gone
        QCOMPARE(d.groups[0].title, u"Productivity"_s);      // clock + weather
        QCOMPARE(d.groups[1].title, u"Media"_s);             // the media tile
    }
};

QTEST_GUILESS_MAIN(TestBackup)
#include "tst_backup.moc"
