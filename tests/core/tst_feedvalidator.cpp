// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "feedvalidator.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;
using namespace Tessera;

class TestFeedValidator : public QObject
{
    Q_OBJECT

    static QByteArray feed(const QJsonObject &extra = {}, const QJsonArray &frames = {QJsonObject{{u"title"_s, u"Inbox"_s}}})
    {
        QJsonObject o{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, u"com.example.mail"_s},
                      {u"template"_s, u"text"_s}, {u"frames"_s, frames}};
        for (auto it = extra.begin(); it != extra.end(); ++it) o.insert(it.key(), it.value());
        return QJsonDocument(o).toJson();
    }
    static FeedSnapshot ok(const QByteArray &json, const QString &id = QString())
    {
        FeedSnapshot s;
        QString err;
        if (!validateFeed(json, id, &s, &err)) qWarning() << "rejected:" << err;
        return s;
    }
    static QString rejected(const QByteArray &json, const QString &id = QString())
    {
        FeedSnapshot s;
        QString err;
        return validateFeed(json, id, &s, &err) ? QString() : err;
    }

private Q_SLOTS:
    void validExample()
    {
        QTemporaryDir dir;
        const QString img = dir.filePath(u"a.png"_s);
        QFile f(img);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("png");
        f.close();
        const QByteArray json = feed({{u"template"_s, u"counter"_s}, {u"badge"_s, 3}, {u"ttl"_s, 3600}, {u"flipInterval"_s, 8},
                                      {u"accentOverride"_s, u"#2A6F97"_s}},
                                     {QJsonObject{{u"title"_s, u"Inbox"_s}, {u"count"_s, 3}, {u"text"_s, QJsonArray{u"Alice: Lunch?"_s, u"CI passed"_s}}},
                                      QJsonObject{{u"title"_s, u"Next"_s}, {u"text"_s, QJsonArray{u"Standup 09:30"_s}}, {u"image"_s, img}}});
        FeedSnapshot s;
        QString err;
        QVERIFY2(validateFeed(json, u"com.example.mail"_s, &s, &err), qPrintable(err));
        QCOMPARE(s.id, u"com.example.mail"_s);
        QCOMPARE(s.templ, u"counter"_s);
        QCOMPARE(s.badge, 3);
        QCOMPARE(s.ttl, 3600);
        QCOMPARE(s.flipInterval, 8);
        QCOMPARE(s.accent, u"#2a6f97"_s);
        QCOMPARE(s.frames.size(), 2);
        QCOMPARE(s.frames[0].count, 3);
        QCOMPARE(s.frames[0].text, (QStringList{u"Alice: Lunch?"_s, u"CI passed"_s}));
        QCOMPARE(s.frames[1].image, img);
        QVERIFY(s.warnings.isEmpty());
        const QVariantMap v = s.toVariant();
        QCOMPARE(v.value(u"template"_s).toString(), u"counter"_s);
        QCOMPARE(v.value(u"frames"_s).toList().size(), 2);
    }

    void rejects_data()
    {
        QTest::addColumn<QByteArray>("json");
        QTest::addColumn<QString>("expectedId");
        QTest::addColumn<QString>("why");
        QTest::newRow("empty") << QByteArray() << QString() << u"parse"_s;
        QTest::newRow("garbage") << QByteArray("{not json") << QString() << u"parse"_s;
        QTest::newRow("array") << QByteArray("[1,2]") << QString() << u"object"_s;
        QTest::newRow("too big") << (feed().chopped(2) + ", \"pad\": \"" + QByteArray(70 * 1024, 'x') + "\"}") << QString() << u"64 KiB"_s;
        QTest::newRow("wrong format") << feed({{u"format"_s, u"other"_s}}) << QString() << u"format"_s;
        QTest::newRow("newer version") << feed({{u"version"_s, 2}}) << QString() << u"version"_s;
        QTest::newRow("version string") << feed({{u"version"_s, u"1"_s}}) << QString() << u"version"_s;
        QTest::newRow("bad id") << feed({{u"id"_s, u"../../etc/passwd"_s}}) << QString() << u"id"_s;
        QTest::newRow("long id") << feed({{u"id"_s, QString(129, u'a')}}) << QString() << u"id"_s;
        QTest::newRow("id mismatch") << feed() << u"com.example.other"_s << u"id"_s;
        QTest::newRow("unknown template") << feed({{u"template"_s, u"qml"_s}}) << QString() << u"template"_s;
        QTest::newRow("no frames") << feed({}, {}) << QString() << u"frame"_s;
        QTest::newRow("frames not array") << feed({{u"frames"_s, u"x"_s}}) << QString() << u"frame"_s;
        QTest::newRow("only empty frames") << feed({}, {QJsonObject{}, 5, u"x"_s}) << QString() << u"frame"_s;
        // deep nesting
        QByteArray deep = "{\"format\":\"tessera-feed\",\"version\":1,\"id\":\"a\",\"template\":\"text\",\"frames\":[{\"title\":\"t\"}],\"x\":";
        for (int i = 0; i < 50; ++i) deep += "[";
        for (int i = 0; i < 50; ++i) deep += "]";
        deep += "}";
        QTest::newRow("deep") << deep << QString() << u"deep"_s;
    }
    void rejects()
    {
        QFETCH(QByteArray, json);
        QFETCH(QString, expectedId);
        QFETCH(QString, why);
        const QString err = rejected(json, expectedId);
        QVERIFY2(!err.isEmpty(), "accepted");
        QVERIFY2(err.contains(why, Qt::CaseInsensitive), qPrintable(err));
    }

    void cleansAndClamps()
    {
        QJsonArray lines;
        for (int i = 0; i < 8; ++i) lines << u"  line %1\t\u0007 "_s.arg(i);
        QJsonArray frames;
        for (int i = 0; i < 7; ++i) frames << QJsonObject{{u"title"_s, QString(100, u'T')}, {u"text"_s, lines}, {u"count"_s, -5 + i * 100000}};
        frames << QJsonObject{{u"text"_s, QJsonArray{QString(500, u'x'), 42, QJsonObject{}}}};
        const FeedSnapshot s = ok(feed({{u"badge"_s, 123456}, {u"ttl"_s, 1}, {u"flipInterval"_s, 1}, {u"accentOverride"_s, u"red"_s},
                                        {u"script"_s, u"rm -rf"_s}},
                                       frames));
        QCOMPARE(s.frames.size(), 5);                       // up to 5 frames
        QCOMPARE(s.frames[0].title.size(), 60);             // title capped
        QCOMPARE(s.frames[0].text.size(), 5);               // up to 5 lines
        QCOMPARE(s.frames[0].text[0], u"line 0"_s);         // trimmed, control chars gone
        QCOMPARE(s.frames[0].count, 0);                     // clamped
        QCOMPARE(s.frames[2].count, 99999);
        QCOMPARE(s.badge, 999);
        QCOMPARE(s.ttl, 60);
        QCOMPARE(s.flipInterval, 5);
        QVERIFY(s.accent.isEmpty());
        QVERIFY(s.warnings.join(u' ').contains(u"script"_s)); // unknown keys dropped with a warning
        QVERIFY(s.warnings.join(u' ').contains(u"frames"_s));
        const FeedSnapshot t = ok(feed({}, {QJsonObject{{u"text"_s, QJsonArray{QString(500, u'x'), 42}}}}));
        QCOMPARE(t.frames[0].text, QStringList{QString(200, u'x')}); // capped; non-strings dropped
        const FeedSnapshot d = ok(feed());
        QCOMPARE(d.ttl, 86400);                             // defaults
        QCOMPARE(d.flipInterval, 8);
        QCOMPARE(d.badge, -1);
        QCOMPARE(d.frames[0].count, -1);
        QCOMPARE(ok(feed({{u"ttl"_s, 99999999}})).ttl, 7 * 86400);
    }

    void imagePaths()
    {
        QTemporaryDir dir;
        auto write = [&](const QString &name, qint64 bytes) {
            QFile f(dir.filePath(name));
            f.open(QIODevice::WriteOnly);
            f.write(QByteArray(bytes, 'x'));
            return dir.filePath(name);
        };
        const QString good = write(u"ok.png"_s, 10);
        const QString huge = write(u"huge.png"_s, 3 * 1024 * 1024);
        const QStringList bad{u"https://example.com/a.png"_s, u"file:///tmp/a.png"_s, u"relative.png"_s, dir.path() + u"/../x.png"_s,
                              huge, dir.filePath(u"missing.png"_s), dir.path(), u"qrc:/x.png"_s};
        for (const QString &p : bad) {
            const FeedSnapshot s = ok(feed({}, {QJsonObject{{u"title"_s, u"t"_s}, {u"image"_s, p}}}));
            QVERIFY2(s.frames.size() == 1 && s.frames[0].image.isEmpty(), qPrintable(p));
        }
        QCOMPARE(ok(feed({}, {QJsonObject{{u"image"_s, good}}})).frames[0].image, good);
        const QString colon = write(u"12:30 cover.png"_s, 10);           // legitimate local name
        QCOMPARE(ok(feed({}, {QJsonObject{{u"image"_s, colon}}})).frames[0].image, colon);
        // a frame with only a bad image is empty → dropped
        QVERIFY(!rejected(feed({}, {QJsonObject{{u"image"_s, huge}}})).isEmpty());
    }

    void icons()
    {
        // theme icon names only: never a path or URL
        const QStringList good{u"weather-clear"_s, u"mail-unread"_s, u"org.kde.dolphin"_s};
        for (const QString &i : good) QCOMPARE(ok(feed({}, {QJsonObject{{u"title"_s, u"t"_s}, {u"icon"_s, i}}})).frames[0].icon, i);
        const QStringList bad{u"/usr/share/icons/x.png"_s, u"file:///x.png"_s, u"https://x/y.png"_s, u"../x"_s, u"a b"_s,
                              QString(65, u'a'), u"qrc:/x"_s, QString()};
        for (const QString &i : bad) {
            const FeedSnapshot s = ok(feed({}, {QJsonObject{{u"title"_s, u"t"_s}, {u"icon"_s, i}}}));
            QVERIFY2(s.frames[0].icon.isEmpty(), qPrintable(i));
        }
        QCOMPARE(ok(feed({}, {QJsonObject{{u"icon"_s, u"weather-clear"_s}}})).frames[0].icon, u"weather-clear"_s);  // an icon alone is a frame
        QCOMPARE(ok(feed({}, {QJsonObject{{u"title"_s, u"t"_s}, {u"icon"_s, u"x"_s}}})).toVariant()
                     .value(u"frames"_s).toList().value(0).toMap().value(u"icon"_s).toString(), u"x"_s);
    }

    void feedIds()
    {
        QVERIFY(isValidFeedId(u"org.kde.dolphin"_s));
        QVERIFY(isValidFeedId(u"tessera.weather"_s));
        QVERIFY(isValidFeedId(u"A-b_c.9"_s));
        QVERIFY(!isValidFeedId(QString()));
        QVERIFY(!isValidFeedId(u".."_s));
        QVERIFY(!isValidFeedId(u"a/b"_s));
        QVERIFY(!isValidFeedId(u"a b"_s));
        QVERIFY(!isValidFeedId(QString(129, u'a')));
        QCOMPARE(feedIdForApp(u"org.kde.dolphin.desktop"_s), u"org.kde.dolphin"_s);
        QCOMPARE(feedIdForApp(u"weird name.desktop"_s), QString());
    }

    void fuzz()
    {
        // random mutations of a valid feed: never crash, and anything accepted is within limits
        const QByteArray base = feed({{u"template"_s, u"list"_s}, {u"badge"_s, 2}},
                                     {QJsonObject{{u"title"_s, u"a"_s}, {u"text"_s, QJsonArray{u"x"_s, u"y"_s}}, {u"count"_s, 4}}});
        auto *rng = QRandomGenerator::global();
        int accepted = 0;
        for (int i = 0; i < 20000; ++i) {
            QByteArray m = base;
            const int edits = 1 + rng->bounded(6);
            for (int e = 0; e < edits; ++e) {
                const int pos = rng->bounded(int(m.size()));
                switch (rng->bounded(3)) {
                case 0: m[pos] = char(rng->bounded(256)); break;
                case 1: m.remove(pos, 1 + rng->bounded(4)); break;
                default: m.insert(pos, QByteArray(1 + rng->bounded(3), "[]{}\",:0a\\"[rng->bounded(10)])); break;
                }
                if (m.isEmpty()) break;
            }
            FeedSnapshot s;
            QString err;
            if (validateFeed(m, QString(), &s, &err)) {
                ++accepted;
                QVERIFY(!s.frames.isEmpty() && s.frames.size() <= 5);
                for (const FeedFrame &f : s.frames) {
                    QVERIFY(f.title.size() <= 60 && f.text.size() <= 5);
                    for (const QString &l : f.text) QVERIFY(l.size() <= 200);
                }
            } else {
                QVERIFY(!err.isEmpty());
            }
        }
        QVERIFY(accepted > 0);   // the mutator sometimes leaves it valid
    }
};

QTEST_GUILESS_MAIN(TestFeedValidator)
#include "tst_feedvalidator.moc"
