// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "ctlargs.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;
using namespace Tessera;

class TestCtlArgs : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void pinTargets()
    {
        QTemporaryDir dir;
        QFile(dir.filePath(u"notes.txt"_s)).open(QIODevice::WriteOnly);
        QDir().mkpath(dir.filePath(u"Projects"_s));
        QString error;
        const QList<QUrl> urls = Ctl::pinUrls({u"notes.txt"_s, dir.filePath(u"Projects"_s), u"https://kde.org"_s,
                                               u"org.kde.kate.desktop"_s, u"org.kde.dolphin"_s,
                                               u"file:///etc/hostname"_s, u"applications:org.kde.konsole.desktop"_s},
                                              dir.path(), &error);
        QVERIFY2(error.isEmpty(), qPrintable(error));
        QCOMPARE(urls.value(0), QUrl::fromLocalFile(dir.filePath(u"notes.txt"_s)));      // relative to the working dir
        QCOMPARE(urls.value(1), QUrl::fromLocalFile(dir.filePath(u"Projects"_s)));
        QCOMPARE(urls.value(2), QUrl(u"https://kde.org"_s));
        QCOMPARE(urls.value(3), QUrl(u"applications:org.kde.kate.desktop"_s));            // an app id
        QCOMPARE(urls.value(4), QUrl(u"applications:org.kde.dolphin.desktop"_s));         // ".desktop" optional
        QCOMPARE(urls.value(5), QUrl(u"file:///etc/hostname"_s));
        QCOMPARE(urls.value(6), QUrl(u"applications:org.kde.konsole.desktop"_s));
    }
    void pinNetworkLocations()
    {
        // what Dolphin hands the service menu for a network share
        QString error;
        const QList<QUrl> urls = Ctl::pinUrls({u"smb://truenas.local/Raid"_s, u"sftp://kal@nas/home/kal/x.pdf"_s,
                                               u"nfs://nas/export"_s, u"webdavs://dav.example.org/files"_s},
                                              u"/tmp"_s, &error);
        QVERIFY2(error.isEmpty(), qPrintable(error));
        QCOMPARE(urls.size(), 4);
        QCOMPARE(urls.value(0), QUrl(u"smb://truenas.local/Raid"_s));
        QVERIFY(isNetworkUrl(urls.value(1)));
        QVERIFY(!isNetworkUrl(QUrl(u"https://kde.org"_s)));
        QVERIFY(!isPinnableUrl(QUrl(u"smb:///nohost"_s)));          // a server is required
        QVERIFY(!isPinnableUrl(QUrl(u"data:text/html,hi"_s)));
    }
    void serviceMenu()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(u"kio/servicemenus/tessera-pin.desktop"_s);
        QVERIFY(Ctl::writePinServiceMenu(dir.filePath(u"kio/servicemenus"_s), u"start"_s));
        QFile f(path);
        QVERIFY(f.open(QIODevice::ReadOnly));
        const QByteArray start = f.readAll();
        f.close();
        QVERIFY(start.contains("\nName=Pin to Start\n"));
        QVERIFY(start.contains("\nExec=tessera-ctl pin %U\n"));
        QVERIFY(QFileInfo(path).permissions() & QFile::ExeUser);   // KIO ignores non-executable user menus
        const QDateTime written = QFileInfo(path).lastModified();
        QTest::qWait(20);
        QVERIFY(Ctl::writePinServiceMenu(dir.filePath(u"kio/servicemenus"_s), u"start"_s));
        QCOMPARE(QFileInfo(path).lastModified(), written);          // unchanged → not rewritten
        QVERIFY(Ctl::writePinServiceMenu(dir.filePath(u"kio/servicemenus"_s), u"tessera"_s));
        QVERIFY(f.open(QIODevice::ReadOnly));
        QVERIFY(f.readAll().contains("\nName=Pin to Tessera\n"));
        f.close();
        QVERIFY(!Ctl::writePinServiceMenu(dir.filePath(u"kio/servicemenus"_s), u"Pin to Evil\nExec=rm"_s));   // only the two labels
        QVERIFY(f.open(QIODevice::ReadOnly));
        QVERIFY(f.readAll().contains("\nName=Pin to Tessera\n"));
    }
    void pinRejects()
    {
        QString error;
        QVERIFY(Ctl::pinUrls({}, u"/"_s, &error).isEmpty());
        QVERIFY(!error.isEmpty());
        error.clear();
        // something that's neither a file, a URL nor an app id
        QVERIFY(Ctl::pinUrls({u"no such thing here/x"_s}, u"/tmp"_s, &error).isEmpty());
        QVERIFY(error.contains(u"no such thing here/x"_s));
        error.clear();
        QVERIFY(Ctl::pinUrls({u"javascript:alert(1)"_s}, u"/tmp"_s, &error).isEmpty());
        QVERIFY(!error.isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestCtlArgs)
#include "tst_ctlargs.moc"
