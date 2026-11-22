// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTest>

#include "layoutstore.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

class TestLayoutStore : public QObject
{
    Q_OBJECT
    static std::shared_ptr<LayoutStore> loaded(const QString &id)
    {
        auto s = LayoutStore::forId(id);
        if (!s->isLoaded()) {
            QSignalSpy spy(s.get(), &LayoutStore::loaded);
            spy.wait(3000);
        }
        return s;
    }
private Q_SLOTS:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);    // never the user's real layouts
        QDir(LayoutStore::directory()).removeRecursively();
        LayoutStore::setStarterProvider([] {
            LayoutDocument d;
            d.pinApp(u"starter.desktop"_s);
            return d;
        });
    }
    void cleanupTestCase() { QDir(LayoutStore::directory()).removeRecursively(); }

    void freshLayoutGetsTheStarter()
    {
        auto s = loaded(u"fresh-1"_s);
        QCOMPARE(s->document().tileCount(), 1);
        QCOMPARE(s->document().groups.first().tiles.first().app, u"starter.desktop"_s);
        s->flush();
        QVERIFY2(QFile::exists(s->path()), "saved, so it's only a first run once");
    }

    void existingLayoutIsLeftAlone()
    {
        QDir().mkpath(LayoutStore::directory());
        LayoutDocument mine;
        mine.pinApp(u"mine.desktop"_s);
        QFile f(LayoutStore::directory() + u"/mine-1.json"_s);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(mine.toJson());
        f.close();
        auto s = loaded(u"mine-1"_s);
        QCOMPARE(s->document().tileCount(), 1);
        QCOMPARE(s->document().groups.first().tiles.first().app, u"mine.desktop"_s);
    }

    void unusableFileIsNotAFirstRun()
    {
        // a damaged file (no backups) must not be replaced by the starter: it's kept for inspection
        QFile f(LayoutStore::directory() + u"/broken-1.json"_s);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("{ not json");
        f.close();
        auto s = loaded(u"broken-1"_s);
        QCOMPARE(s->document().tileCount(), 0);
    }

    void replaceSwapsAndSaves()
    {
        auto s = loaded(u"fresh-2"_s);
        LayoutDocument other;
        other.pinApp(u"a.desktop"_s);
        other.pinApp(u"b.desktop"_s);
        QSignalSpy changed(s.get(), &LayoutStore::changed);
        s->replace(other);
        QCOMPARE(changed.count(), 1);
        QCOMPARE(s->document().tileCount(), 2);
        QFile f(s->path());
        QVERIFY(f.open(QIODevice::ReadOnly));
        LayoutDocument onDisk;
        QCOMPARE(LayoutDocument::fromJson(f.readAll(), &onDisk), LayoutDocument::LoadResult::Ok);
        QCOMPARE(onDisk.tileCount(), 2);
    }

    // Ctrl+Z / Ctrl+Shift+Z: every layout change can be undone and redone (this session)
    void undoRedo()
    {
        auto s = loaded(u"undo-1"_s);
        s->replace(LayoutDocument());                 // a known start (itself undoable)
        const auto empty = s->document().groups;
        QSignalSpy undoState(s.get(), &LayoutStore::undoChanged);
        s->mutate([](LayoutDocument &d) { d.pinApp(u"a.desktop"_s); return true; });
        const auto one = s->document().groups;
        s->mutate([](LayoutDocument &d) { d.pinApp(u"b.desktop"_s); return true; });
        const auto two = s->document().groups;
        QVERIFY(s->canUndo());
        QVERIFY(!s->canRedo());
        QVERIFY(undoState.count() > 0);
        QVERIFY(s->undo());
        QCOMPARE(s->document().groups, one);
        QVERIFY(s->canRedo());
        QVERIFY(s->undo());
        QCOMPARE(s->document().groups, empty);
        QVERIFY(s->redo());
        QCOMPARE(s->document().groups, one);
        // a new change drops what could be redone
        s->mutate([](LayoutDocument &d) { d.pinApp(u"c.desktop"_s); return true; });
        QVERIFY(!s->canRedo());
        QVERIFY(!s->redo());
        // a change that changes nothing isn't a step
        const int before = s->undoCount();
        s->mutate([](LayoutDocument &) { return true; });
        s->mutate([](LayoutDocument &) { return false; });
        QCOMPARE(s->undoCount(), before);
        // undo is saved like any change
        s->flush();
        QVERIFY(s->undo());
        s->flush();
        QFile f(s->path());
        QVERIFY(f.open(QIODevice::ReadOnly));
        LayoutDocument onDisk;
        QCOMPARE(LayoutDocument::fromJson(f.readAll(), &onDisk), LayoutDocument::LoadResult::Ok);
        QCOMPARE(onDisk.groups, one);
        Q_UNUSED(two);
    }
    void startOverCanBeUndone()
    {
        auto s = loaded(u"undo-2"_s);
        s->mutate([](LayoutDocument &d) { d.pinApp(u"mine.desktop"_s); return true; });
        const auto mine = s->document().groups;
        s->replace(LayoutDocument());                 // Start over / restore a backup
        QVERIFY(s->undo());
        QCOMPARE(s->document().groups, mine);
    }
    void undoIsCapped()
    {
        auto s = loaded(u"undo-3"_s);
        for (int i = 0; i < LayoutStore::MaxUndo + 20; ++i)
            s->mutate([i](LayoutDocument &d) { d.pinApp(u"app%1.desktop"_s.arg(i)); return true; });
        QCOMPARE(s->undoCount(), LayoutStore::MaxUndo);
        int n = 0;
        while (s->undo()) ++n;
        QCOMPARE(n, LayoutStore::MaxUndo);
    }
};

QTEST_GUILESS_MAIN(TestLayoutStore)
#include "tst_layoutstore.moc"
