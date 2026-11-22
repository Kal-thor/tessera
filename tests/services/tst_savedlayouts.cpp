// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "backup.h"
#include "layoutdocument.h"
#include "savedlayouts.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

// Named saved layouts: ~/.local/share/tessera/saved/*.json, each an ordinary Tessera backup
// file with a "name" (so exporting one gives a backup, and any backup can be imported).
class TestSavedLayouts : public QObject
{
    Q_OBJECT
    static QString layoutWith(const QString &app)
    {
        LayoutDocument d;
        d.pinApp(app);
        return QString::fromUtf8(d.toJson());
    }
    static QStringList names(const QVariantList &list)
    {
        QStringList out;
        for (const QVariant &v : list) out << v.toMap().value(u"name"_s).toString();
        return out;
    }
    static QString idOf(SavedLayouts &s, const QString &name)
    {
        for (const QVariant &v : s.list())
            if (v.toMap().value(u"name"_s).toString() == name) return v.toMap().value(u"id"_s).toString();
        return {};
    }
private Q_SLOTS:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }
    void init() { QDir(SavedLayouts::directory()).removeRecursively(); }
    void cleanupTestCase() { QDir(SavedLayouts::directory()).removeRecursively(); }

    void saveListRead()
    {
        SavedLayouts s;
        QSignalSpy changed(&s, &SavedLayouts::changed);
        QCOMPARE(s.list().size(), 0);
        QCOMPARE(s.save(u"Work"_s, layoutWith(u"a.desktop"_s), {}), QString());
        QCOMPARE(s.save(u"  gaming  "_s, layoutWith(u"b.desktop"_s), {{u"tileOpacity"_s, 0.5}}), QString());
        QVERIFY(changed.count() >= 2);
        const QVariantList list = s.list();
        QCOMPARE(names(list), (QStringList{u"gaming"_s, u"Work"_s}));        // trimmed, sorted ignoring case
        QCOMPARE(list[0].toMap().value(u"hasSettings"_s).toBool(), true);
        QCOMPARE(list[1].toMap().value(u"hasSettings"_s).toBool(), false);
        const QVariantMap r = s.read(idOf(s, u"Work"_s));
        QVERIFY(r.value(u"ok"_s).toBool());
        LayoutDocument d;
        LayoutDocument::fromJson(r.value(u"layout"_s).toString().toUtf8(), &d);
        QVERIFY(d.isPinned(u"a.desktop"_s));
        QCOMPARE(r.value(u"name"_s).toString(), u"Work"_s);
        // private: it can hold a calendar link
        const QString path = SavedLayouts::directory() + u'/' + idOf(s, u"Work"_s) + u".json"_s;
        QCOMPARE(QFile(path).permissions() & (QFileDevice::ReadGroup | QFileDevice::ReadOther), QFileDevice::Permissions());
        // and it's an ordinary backup file
        QFile f(path);
        QVERIFY(f.open(QIODevice::ReadOnly));
        QVERIFY(Backup::parse(f.readAll(), nullptr));
    }
    void sameNameOverwrites()
    {
        SavedLayouts s;
        s.save(u"Work"_s, layoutWith(u"a.desktop"_s), {});
        QVERIFY(s.exists(u"work"_s));
        QCOMPARE(s.save(u"WORK"_s, layoutWith(u"b.desktop"_s), {}), QString());
        QCOMPARE(s.list().size(), 1);
        LayoutDocument d;
        LayoutDocument::fromJson(s.read(s.list()[0].toMap().value(u"id"_s).toString()).value(u"layout"_s).toString().toUtf8(), &d);
        QVERIFY(d.isPinned(u"b.desktop"_s));
    }
    void badInput()
    {
        SavedLayouts s;
        QVERIFY(!s.save(u"   "_s, layoutWith(u"a.desktop"_s), {}).isEmpty());                // no name
        QVERIFY(!s.save(u"x"_s.repeated(SavedLayouts::MaxName + 1), layoutWith(u"a"_s), {}).isEmpty());
        QVERIFY(!s.save(u"Broken"_s, u"{not json"_s, {}).isEmpty());
        QCOMPARE(s.list().size(), 0);
        // ids are checked: a valid layout file just outside the folder stays out of reach
        QDir().mkpath(SavedLayouts::directory());
        const QString outside = SavedLayouts::directory() + u"/../outside.json"_s;
        {
            QFile o(outside);
            QVERIFY(o.open(QIODevice::WriteOnly));
            LayoutDocument d;
            o.write(Backup::serialize(d, {}, u"Outside"_s));
        }
        QVERIFY(!s.read(u"../outside"_s).value(u"ok"_s).toBool());
        QVERIFY(!s.rename(u"../outside"_s, u"New"_s).isEmpty());
        QVERIFY(!s.exportTo(u"../outside"_s, QUrl::fromLocalFile(SavedLayouts::directory() + u"/x.json"_s)).isEmpty());
        QVERIFY(!s.remove(u"../outside"_s));
        QVERIFY(QFile::exists(outside));
        QFile::remove(outside);
        // damaged / foreign / oversized files in the folder are skipped, never crash
        QDir().mkpath(SavedLayouts::directory());
        auto put = [](const QString &n, const QByteArray &data) {
            QFile f(SavedLayouts::directory() + u'/' + n);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(data);
        };
        put(u"junk.json"_s, "{ nope");
        put(u"other.json"_s, R"({"format":"something-else"})");
        put(u"big.json"_s, QByteArray(Backup::MaxBytes + 10, ' '));
        put(u"readme.txt"_s, "hello");
        QCOMPARE(s.list().size(), 0);
        QVERIFY(!s.read(u"junk"_s).value(u"ok"_s).toBool());
    }
    void capped()
    {
        SavedLayouts s;
        for (int i = 0; i < SavedLayouts::MaxLayouts; ++i)
            QCOMPARE(s.save(u"L%1"_s.arg(i), layoutWith(u"a.desktop"_s), {}), QString());
        QVERIFY(!s.save(u"one too many"_s, layoutWith(u"a.desktop"_s), {}).isEmpty());
        QCOMPARE(s.save(u"L3"_s, layoutWith(u"b.desktop"_s), {}), QString());          // overwriting is fine
    }
    void renameAndRemove()
    {
        SavedLayouts s;
        s.save(u"Work"_s, layoutWith(u"a.desktop"_s), {});
        s.save(u"Play"_s, layoutWith(u"b.desktop"_s), {});
        const QString id = idOf(s, u"Work"_s);
        QCOMPARE(s.rename(id, u"Office"_s), QString());
        QCOMPARE(names(s.list()), (QStringList{u"Office"_s, u"Play"_s}));
        QVERIFY(!s.rename(id, u"play"_s).isEmpty());          // taken by another one
        QVERIFY(!s.rename(id, u""_s).isEmpty());
        QCOMPARE(s.rename(id, u"office"_s), QString());        // its own name, other case: fine
        QVERIFY(s.remove(idOf(s, u"Play"_s)));
        QCOMPARE(names(s.list()), (QStringList{u"office"_s}));
    }
    void exportAndImport()
    {
        SavedLayouts s;
        s.save(u"Work"_s, layoutWith(u"a.desktop"_s), {{u"tileOpacity"_s, 0.5}});
        QTemporaryDir tmp;
        const QUrl out = QUrl::fromLocalFile(tmp.path() + u"/work.json"_s);
        QCOMPARE(s.exportTo(idOf(s, u"Work"_s), out), QString());
        QVERIFY(s.remove(idOf(s, u"Work"_s)));
        QVariantMap r = s.importFrom(out);
        QVERIFY2(r.value(u"ok"_s).toBool(), qPrintable(r.value(u"error"_s).toString()));
        QCOMPARE(names(s.list()), (QStringList{u"Work"_s}));
        QCOMPARE(s.read(idOf(s, u"Work"_s)).value(u"settings"_s).toMap().value(u"tileOpacity"_s).toDouble(), 0.5);
        // importing the same name again keeps both
        r = s.importFrom(out);
        QVERIFY(r.value(u"ok"_s).toBool());
        QCOMPARE(names(s.list()), (QStringList{u"Work"_s, u"Work (2)"_s}));
        // a plain backup without a name is named after its file
        QFile b(tmp.path() + u"/tessera-backup-2026-11-18.json"_s);
        QVERIFY(b.open(QIODevice::WriteOnly));
        LayoutDocument d;
        d.pinApp(u"c.desktop"_s);
        b.write(Backup::serialize(d, {}));
        b.close();
        QVERIFY(s.importFrom(QUrl::fromLocalFile(b.fileName())).value(u"ok"_s).toBool());
        QVERIFY(names(s.list()).contains(u"tessera-backup-2026-11-18"_s));
        // not a backup: refused
        QFile bad(tmp.path() + u"/bad.json"_s);
        QVERIFY(bad.open(QIODevice::WriteOnly));
        bad.write("{\"format\":\"tessera-backup\",\"version\":99}");
        bad.close();
        QVERIFY(!s.importFrom(QUrl::fromLocalFile(bad.fileName())).value(u"ok"_s).toBool());
        QVERIFY(!s.importFrom(QUrl(u"https://example.com/x.json"_s)).value(u"ok"_s).toBool());
    }
};

QTEST_GUILESS_MAIN(TestSavedLayouts)
#include "tst_savedlayouts.moc"
