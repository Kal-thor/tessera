// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "livetilestore.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

class TestLiveTileStore : public QObject
{
    Q_OBJECT

    static QByteArray feed(const QString &id, const QString &title, int ttl = 3600)
    {
        return QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, id}, {u"template"_s, u"text"_s},
                                         {u"ttl"_s, ttl}, {u"frames"_s, QJsonArray{QJsonObject{{u"title"_s, title}}}}})
            .toJson();
    }
    static QString title(const LiveTileStore &s, const QString &id)
    {
        return s.feed(id).value(u"frames"_s).toList().value(0).toMap().value(u"title"_s).toString();
    }
    static bool writeFile(const QString &path, const QByteArray &data)
    {
        // like a well-behaved client: temp file + rename
        QFile f(path + u".tmp"_s);
        if (!f.open(QIODevice::WriteOnly)) return false;
        f.write(data);
        f.close();
        QFile::remove(path);
        return QFile::rename(path + u".tmp"_s, path);
    }

private Q_SLOTS:
    void pushAndClear()
    {
        LiveTileStore s;
        QSignalSpy changed(&s, &LiveTileStore::feedChanged);
        QString err;
        QVERIFY(s.push(u"com.example.mail"_s, feed(u"com.example.mail"_s, u"Inbox"_s), &err));
        QCOMPARE(changed.count(), 1);
        QCOMPARE(changed.first().first().toString(), u"com.example.mail"_s);
        QCOMPARE(title(s, u"com.example.mail"_s), u"Inbox"_s);
        QVERIFY(s.has(u"com.example.mail"_s));
        QVERIFY(s.clear(u"com.example.mail"_s));
        QVERIFY(!s.has(u"com.example.mail"_s));
        QVERIFY(s.feed(u"com.example.mail"_s).isEmpty());
        QVERIFY(!s.clear(u"com.example.mail"_s));
    }

    void invalidKeepsPrevious()
    {
        LiveTileStore s;
        QVERIFY(s.push(u"a"_s, feed(u"a"_s, u"Good"_s)));
        s.setRateLimitMs(0);
        QString err;
        QVERIFY(!s.push(u"a"_s, "{broken", &err));
        QVERIFY(!err.isEmpty());
        QVERIFY(!s.push(u"a"_s, feed(u"b"_s, u"Other id"_s), &err));        // id must match
        QCOMPARE(title(s, u"a"_s), u"Good"_s);
    }

    void rateLimitCoalesces()
    {
        LiveTileStore s;
        s.setRateLimitMs(300);
        QSignalSpy changed(&s, &LiveTileStore::feedChanged);
        QVERIFY(s.push(u"a"_s, feed(u"a"_s, u"1"_s)));
        QVERIFY(s.push(u"a"_s, feed(u"a"_s, u"2"_s)));   // accepted, applied later
        QVERIFY(s.push(u"a"_s, feed(u"a"_s, u"3"_s)));
        QCOMPARE(title(s, u"a"_s), u"1"_s);
        QCOMPARE(changed.count(), 1);
        QTRY_COMPARE(title(s, u"a"_s), u"3"_s);          // the latest one wins
        QCOMPARE(changed.count(), 2);
        // other feeds aren't held back
        QVERIFY(s.push(u"b"_s, feed(u"b"_s, u"B"_s)));
        QCOMPARE(title(s, u"b"_s), u"B"_s);
    }

    void feedLimit()
    {
        LiveTileStore s;
        for (int i = 0; i < LiveTileStore::MaxFeeds; ++i) QVERIFY(s.push(u"f%1"_s.arg(i), feed(u"f%1"_s.arg(i), u"x"_s)));
        QString err;
        QVERIFY(!s.push(u"one.more"_s, feed(u"one.more"_s, u"x"_s), &err));
        QVERIFY(err.contains(u"200"_s));
        s.setRateLimitMs(0);
        QVERIFY(s.push(u"f0"_s, feed(u"f0"_s, u"updated"_s)));     // existing ones still update
    }

    void expiry()
    {
        LiveTileStore s;
        QDateTime now = QDateTime::currentDateTimeUtc();
        s.setClock([&] { return now; });
        QVERIFY(s.push(u"a"_s, feed(u"a"_s, u"x"_s, 60)));
        QVERIFY(s.push(u"b"_s, feed(u"b"_s, u"y"_s, 3600)));
        QSignalSpy changed(&s, &LiveTileStore::feedChanged);
        now = now.addSecs(61);
        QVERIFY(s.feed(u"a"_s).isEmpty());   // hidden as soon as it's stale, before the sweep
        s.checkExpiry();
        QVERIFY(!s.has(u"a"_s));
        QVERIFY(s.has(u"b"_s));
        QCOMPARE(changed.count(), 1);
        QVERIFY(s.feed(u"a"_s).isEmpty());
    }

    void folder()
    {
        QTemporaryDir dir;
        LiveTileStore s;
        s.setRateLimitMs(0);
        QVERIFY(writeFile(dir.filePath(u"com.example.mail.json"_s), feed(u"com.example.mail"_s, u"From file"_s)));
        QVERIFY(writeFile(dir.filePath(u"wrong.json"_s), feed(u"com.example.other"_s, u"x"_s)));   // name/id mismatch
        QVERIFY(writeFile(dir.filePath(u"notes.txt"_s), "hello"));
        QVERIFY(writeFile(dir.filePath(u"big.json"_s), QByteArray(200 * 1024, ' ')));
        s.watchFolder(dir.path());
        QCOMPARE(title(s, u"com.example.mail"_s), u"From file"_s);       // existing files on start
        QCOMPARE(s.feedIds(), QStringList{u"com.example.mail"_s});
        // a new file
        QVERIFY(writeFile(dir.filePath(u"tessera.test.json"_s), feed(u"tessera.test"_s, u"New"_s)));
        QTRY_COMPARE(title(s, u"tessera.test"_s), u"New"_s);
        // an update
        QVERIFY(writeFile(dir.filePath(u"tessera.test.json"_s), feed(u"tessera.test"_s, u"Updated"_s)));
        QTRY_COMPARE(title(s, u"tessera.test"_s), u"Updated"_s);
        // in-place write (no rename)
        {
            QFile f(dir.filePath(u"tessera.test.json"_s));
            QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
            f.write(feed(u"tessera.test"_s, u"In place"_s));
        }
        QTRY_COMPARE(title(s, u"tessera.test"_s), u"In place"_s);
        // removed file clears the feed
        QFile::remove(dir.filePath(u"tessera.test.json"_s));
        QTRY_VERIFY(!s.has(u"tessera.test"_s));
        // a D-Bus feed isn't cleared by the folder
        QVERIFY(s.push(u"from.dbus"_s, feed(u"from.dbus"_s, u"bus"_s)));
        QVERIFY(writeFile(dir.filePath(u"x.json"_s), feed(u"x"_s, u"x"_s)));
        QTRY_VERIFY(s.has(u"x"_s));
        QVERIFY(s.has(u"from.dbus"_s));
    }

    void providerFeedsAreSubscribable()
    {
        // weather and media come from tessera-providers: Tessera only tracks who shows them
        LiveTileStore s;
        QSignalSpy subs(&s, &LiveTileStore::subscriptionsChanged);
        QSignalSpy wanted(&s, &LiveTileStore::providerFeedWanted);
        s.subscribe(u"tessera.weather"_s);
        s.subscribe(u"tessera.weather"_s);
        s.subscribe(u"com.example.mail"_s);                    // third-party feeds aren't tracked
        QCOMPARE(s.subscriptions(), QStringList{u"tessera.weather"_s});
        QCOMPARE(subs.count(), 1);
        QCOMPARE(wanted.count(), 1);                           // start the provider once
        QVERIFY(!s.has(u"tessera.weather"_s));                 // nothing until the provider pushes
        QVERIFY(s.push(u"tessera.weather"_s, feed(u"tessera.weather"_s, u"21°"_s)));   // providers push like anyone
        s.unsubscribe(u"tessera.weather"_s);
        QCOMPARE(s.subscriptions(), QStringList{u"tessera.weather"_s});
        s.unsubscribe(u"tessera.weather"_s);
        QVERIFY(s.subscriptions().isEmpty());
        QCOMPARE(subs.count(), 2);
        QVERIFY(s.has(u"tessera.weather"_s));                  // the data stays (ttl) for the next tile
        s.subscribe(u"tessera.clock"_s);
        QCOMPARE(s.subscriptions(), QStringList{u"tessera.clock"_s});
    }

    void weatherPlace()
    {
        LiveTileStore s;
        QSignalSpy changed(&s, &LiveTileStore::weatherPlaceChanged);
        QVERIFY(s.weatherPlace().isEmpty());
        s.setWeatherPlace(u"Berlin"_s, 52.52, 13.41, u"auto"_s);
        QCOMPARE(changed.count(), 1);
        s.setWeatherPlace(u"Berlin"_s, 52.52, 13.41, u"auto"_s);
        QCOMPARE(changed.count(), 1);                          // no change, no signal
        QCOMPARE(s.weatherPlace().value(u"name"_s).toString(), u"Berlin"_s);
        s.setWeatherPlace(u"Nowhere"_s, 123, 13.41, u"auto"_s); // invalid coordinates: no place
        QVERIFY(s.weatherPlace().isEmpty());
        s.setWeatherPlace(u"Berlin"_s, 52.52, 13.41, u"kelvin"_s);
        QCOMPARE(s.weatherPlace().value(u"units"_s).toString(), u"auto"_s);
    }

    void calendarSettings()
    {
        LiveTileStore s;
        QSignalSpy changed(&s, &LiveTileStore::calendarSettingsChanged);
        QCOMPARE(s.calendarSettings().value(u"backend"_s).toString(), u"ics"_s);
        s.setCalendarSettings(u"ics"_s, {u"webcal://example.com/a.ics"_s, u"  /home/user/b.ics "_s, u"ftp://x/y"_s,
                                         u"relative.ics"_s, u"webcal://example.com/a.ics"_s});
        QCOMPARE(s.calendarSettings().value(u"sources"_s).toStringList(),
                 (QStringList{u"webcal://example.com/a.ics"_s, u"/home/user/b.ics"_s}));   // invalid and duplicate dropped
        QCOMPARE(changed.count(), 1);
        s.setCalendarSettings(u"ics"_s, {u"webcal://example.com/a.ics"_s, u"/home/user/b.ics"_s});
        QCOMPARE(changed.count(), 1);
        s.setCalendarSettings(u"exchange"_s, {});
        QCOMPARE(s.calendarSettings().value(u"backend"_s).toString(), u"ics"_s);           // unknown → ics
        s.setCalendarSettings(u"akonadi"_s, {});
        QCOMPARE(s.calendarSettings().value(u"backend"_s).toString(), u"akonadi"_s);
        s.subscribe(u"tessera.calendar"_s);
        QCOMPARE(s.subscriptions(), QStringList{u"tessera.calendar"_s});
    }

    void clockDateWithoutWeekday_data()
    {
        QTest::addColumn<QString>("locale");
        for (const char *l : {"en_US", "en_GB", "de_DE", "fr_FR", "ja_JP", "ar_EG"}) QTest::newRow(l) << QString::fromLatin1(l);
    }
    void clockDateWithoutWeekday()
    {
        QFETCH(QString, locale);
        const QLocale l(locale);
        const QString s = LiveTileStore::dateWithoutWeekday(l, QDate(2026, 11, 2));
        qInfo().noquote() << locale << s;
        // (a one-character short name can be part of the date itself: Japanese 月 is also "month")
        const QString shortDay = l.dayName(1, QLocale::ShortFormat);
        QVERIFY2(!s.contains(l.dayName(1)) && (shortDay.size() < 2 || !s.contains(shortDay)), qPrintable(s));
        QVERIFY2(s.contains(l.monthName(11)) || s.contains(l.standaloneMonthName(11)), qPrintable(s));
        QVERIFY2(!s.startsWith(u',') && !s.startsWith(u' ') && !s.endsWith(u','), qPrintable(s));
    }

    void clockIsAFeed()
    {
        // the built-in clock goes through the same validator and store as any feed
        LiveTileStore s;
        QDateTime now = QDateTime(QDate(2026, 11, 2), QTime(9, 5), QTimeZone::LocalTime);
        s.setClock([&] { return now; });
        QVERIFY(!s.has(u"tessera.clock"_s));
        s.subscribe(u"tessera.clock"_s);
        QVERIFY(s.has(u"tessera.clock"_s));
        const QVariantMap f = s.feed(u"tessera.clock"_s);
        QCOMPARE(f.value(u"template"_s).toString(), u"glance"_s);
        const QVariantMap frame = f.value(u"frames"_s).toList().value(0).toMap();
        QCOMPARE(frame.value(u"title"_s).toString(), QLocale().toString(QTime(9, 5), QLocale::ShortFormat));
        const QString lines = frame.value(u"text"_s).toStringList().join(u' ');
        QVERIFY(lines.contains(QLocale().dayName(1)));
        QCOMPARE(lines.count(QLocale().dayName(1)), 1);                // the weekday once, not twice
        QVERIFY2(lines.contains(QLocale().monthName(11)), qPrintable(lines));
        now = now.addSecs(60);
        s.tickBuiltins();
        QCOMPARE(s.feed(u"tessera.clock"_s).value(u"frames"_s).toList().value(0).toMap().value(u"title"_s).toString(),
                 QLocale().toString(QTime(9, 6), QLocale::ShortFormat));
        s.unsubscribe(u"tessera.clock"_s);
        QVERIFY(!s.has(u"tessera.clock"_s));
        // nobody can push over a built-in
        QString err;
        QVERIFY(!s.push(u"tessera.clock"_s, feed(u"tessera.clock"_s, u"fake"_s), &err));
    }
};

QTEST_GUILESS_MAIN(TestLiveTileStore)
#include "tst_livetilestore.moc"
