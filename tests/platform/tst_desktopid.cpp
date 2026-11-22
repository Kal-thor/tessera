// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "desktopid.h"

#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

using namespace Qt::StringLiterals;

// Needs an installed Konsole (/usr/share/applications/org.kde.konsole.desktop).
class TestDesktopId : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase()
    {
        if (!QFile::exists(u"/usr/share/applications/org.kde.konsole.desktop"_s)) QSKIP("Konsole not installed");
    }
    void installedFile()
    {
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl::fromLocalFile(u"/usr/share/applications/org.kde.konsole.desktop"_s)),
                 u"org.kde.konsole.desktop"_s);
    }
    void symlinkToInstalledFile()   // what desktop icons usually are
    {
        QTemporaryDir dir;
        const QString link = dir.filePath(u"konsole-link.desktop"_s);
        QVERIFY(QFile::link(u"/usr/share/applications/org.kde.konsole.desktop"_s, link));
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl::fromLocalFile(link)), u"org.kde.konsole.desktop"_s);
    }
    void copyOfInstalledFile()      // same app, not a link: matched by file name
    {
        QTemporaryDir dir;
        const QString copy = dir.filePath(u"org.kde.konsole.desktop"_s);
        QVERIFY(QFile::copy(u"/usr/share/applications/org.kde.konsole.desktop"_s, copy));
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl::fromLocalFile(copy)), u"org.kde.konsole.desktop"_s);
    }
    void customLauncherKeepsItsPath()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(u"my-tool.desktop"_s);
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("[Desktop Entry]\nType=Application\nName=My tool\nExec=true\n");
        f.close();
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl::fromLocalFile(path)), path);
    }
    void notAnApp()
    {
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl(u"https://kde.org/x.desktop"_s)), QString());
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl::fromLocalFile(u"/etc/hostname"_s)), QString());
        QTemporaryDir dir;
        const QString link = dir.filePath(u"link.desktop"_s);
        QFile f(link);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("[Desktop Entry]\nType=Link\nURL=https://kde.org\nName=KDE\n");
        f.close();
        QCOMPARE(Tessera::storageIdForDesktopFile(QUrl::fromLocalFile(link)), QString());
    }
};

QTEST_GUILESS_MAIN(TestDesktopId)
#include "tst_desktopid.moc"
