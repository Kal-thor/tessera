// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QApplication>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "fileusagemodel.h"
#include "placessource.h"

using namespace Qt::StringLiterals;

class TestPlacesSource : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);   // its own user-places.xbel, not the user's
    }

    void defaultPlacesAreGrouped()
    {
        PlacesSource s;
        const auto places = s.places();
        QVERIFY2(!places.isEmpty(), "KDE creates default places (Home, Desktop, …)");
        bool home = false;
        for (const QVariant &v : places) {
            const QVariantMap m = v.toMap();
            QVERIFY(!m.value(u"name"_s).toString().isEmpty());
            QVERIFY(!m.value(u"iconName"_s).toString().isEmpty());
            QCOMPARE(m.value(u"group"_s).toString(), u"places"_s);
            if (QUrl(m.value(u"url"_s).toString()) == QUrl::fromLocalFile(QDir::homePath()))
                home = true;
        }
        QVERIFY(home);
        // "Network" (remote:/) is a network location, not a place
        bool network = false;
        for (const QVariant &v : s.network()) {
            QCOMPARE(v.toMap().value(u"group"_s).toString(), u"network"_s);
            if (v.toMap().value(u"url"_s).toString().startsWith(u"remote:"_s)) network = true;
        }
        QVERIFY(network);
        for (const QVariant &v : s.devices())
            QCOMPARE(v.toMap().value(u"group"_s).toString(), u"devices"_s);
        // recent/search/tags shortcuts aren't shown (recent files have their own section)
        for (const QVariant &v : places)
            QVERIFY(!v.toMap().value(u"url"_s).toString().startsWith(u"recentlyused:"_s));
    }

    void addedBookmarkShowsUpLive()
    {
        PlacesSource s;
        QSignalSpy spy(&s, &PlacesSource::changed);
        const int before = s.network().size();
        s.addTestPlace(u"Team share"_s, QUrl(u"smb://nas/team"_s));
        QVERIFY(spy.count() > 0);
        QCOMPARE(s.network().size(), before + 1);
        s.removeTestPlace(QUrl(u"smb://nas/team"_s));
        QCOMPARE(s.network().size(), before);
    }

    void favouritesAreValidated()
    {
        QStringList in{u"file:///home/x/a.txt"_s, u"file:///home/x/a.txt"_s, u"not a url"_s, u""_s,
                       u"javascript:alert(1)"_s, u"smb://nas/team"_s, u"https://"_s + QString(3000, u'a')};
        for (int i = 0; i < 80; ++i) in << u"file:///tmp/f%1"_s.arg(i);
        const QStringList out = PlacesSource::sanitizeFavorites(in);
        QCOMPARE(out.value(0), u"file:///home/x/a.txt"_s);
        QCOMPARE(out.value(1), u"smb://nas/team"_s);
        QVERIFY(!out.contains(u"javascript:alert(1)"_s));
        QCOMPARE(out.size(), 50);
    }

    void describeNamesAnyUrl()
    {
        PlacesSource s;
        QTemporaryDir dir;
        QFile f(dir.filePath(u"notes.txt"_s));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.close();
        const QVariantMap file = s.describe(QUrl::fromLocalFile(f.fileName()).toString());
        QCOMPARE(file.value(u"name"_s).toString(), u"notes.txt"_s);
        QCOMPARE(file.value(u"iconName"_s).toString(), u"text-plain"_s);
        QVERIFY(file.value(u"exists"_s).toBool());
        const QVariantMap home = s.describe(QUrl::fromLocalFile(QDir::homePath()).toString());
        QCOMPARE(home.value(u"iconName"_s).toString(), u"user-home"_s);    // the place's own name/icon
        const QVariantMap gone = s.describe(QUrl::fromLocalFile(dir.filePath(u"gone"_s)).toString());
        QVERIFY(!gone.value(u"exists"_s).toBool());
    }

    void usageItemsSkipMissingFiles()
    {
        QTemporaryDir dir;
        QDir().mkpath(dir.filePath(u"Folder"_s));
        QFile f(dir.filePath(u"report.pdf"_s));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.close();
        const QVariantMap file = FileUsageModel::itemFor(f.fileName());
        QCOMPARE(file.value(u"name"_s).toString(), u"report.pdf"_s);
        QCOMPARE(file.value(u"iconName"_s).toString(), u"application-pdf"_s);
        QCOMPARE(file.value(u"url"_s).toString(), QUrl::fromLocalFile(f.fileName()).toString());
        const QVariantMap folder = FileUsageModel::itemFor(QUrl::fromLocalFile(dir.filePath(u"Folder"_s)).toString());
        QVERIFY(folder.value(u"isDir"_s).toBool());
        QCOMPARE(folder.value(u"iconName"_s).toString(), u"folder"_s);
        QVERIFY(FileUsageModel::itemFor(dir.filePath(u"missing.txt"_s)).isEmpty());
        QCOMPARE(FileUsageModel::itemFor(u"file:///"_s).value(u"name"_s).toString(), u"/"_s);   // the root has no file name
        QVERIFY(FileUsageModel::itemFor(u"applications:org.kde.kate.desktop"_s).isEmpty());
        // app launchers belong to the app list, not to recent files
        QFile launcher(dir.filePath(u"org.kde.konsole.desktop"_s));
        QVERIFY(launcher.open(QIODevice::WriteOnly));
        launcher.write("[Desktop Entry]\nType=Application\nName=Konsole\nExec=konsole\n");
        launcher.close();
        QVERIFY(FileUsageModel::itemFor(launcher.fileName()).isEmpty());
    }

    void usageModeValidated()
    {
        FileUsageModel m;
        m.setMode(u"frequent"_s);
        QCOMPARE(m.mode(), u"frequent"_s);
        m.setMode(u"bogus"_s);
        QCOMPARE(m.mode(), u"recent"_s);
        m.setLimit(1000);
        QCOMPARE(m.limit(), 30);
    }
};

QTEST_MAIN(TestPlacesSource)
#include "tst_placessource.moc"
