// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include <QTest>

#include "livetileaction.h"

using namespace Tessera;
using namespace Qt::StringLiterals;

class TestLiveTileAction : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void installedAppWins()
    {
        const QStringList have{u"org.gnome.clocks.desktop"_s, u"org.kde.kclock.desktop"_s, u"org.gnome.Weather.desktop"_s};
        auto inst = [&](const QString &id) { return have.contains(id); };
        auto t = liveTileTarget(u"tessera.clock"_s, inst);
        QCOMPARE(t.kind, LiveTileTarget::App);
        QCOMPARE(t.id, u"org.kde.kclock.desktop"_s);              // KDE's first
        t = liveTileTarget(u"tessera.weather"_s, inst);
        QCOMPARE(t.id, u"org.gnome.Weather.desktop"_s);           // else another one
    }
    void missingAppOffersInstall()
    {
        auto none = [](const QString &) { return false; };
        QCOMPARE(liveTileTarget(u"tessera.clock"_s, none).kind, LiveTileTarget::Install);
        QCOMPARE(liveTileTarget(u"tessera.clock"_s, none).id, u"appstream://org.kde.kclock"_s);
        QCOMPARE(liveTileTarget(u"tessera.weather"_s, none).id, u"appstream://org.kde.kweather"_s);
        QCOMPARE(liveTileTarget(u"tessera.calendar"_s, none).id, u"appstream://org.kde.merkuro.calendar"_s);
    }
    void mediaAndOthers()
    {
        auto all = [](const QString &) { return true; };
        QCOMPARE(liveTileTarget(u"tessera.media"_s, all).kind, LiveTileTarget::Player);
        QCOMPARE(liveTileTarget(u"user.script"_s, all).kind, LiveTileTarget::None);
        QCOMPARE(liveTileTarget(QString(), all).kind, LiveTileTarget::None);
    }
    void playerReply()
    {
        QCOMPARE(playerLaunchId(u"raised"_s), QString());
        QCOMPARE(playerLaunchId(u"none"_s), QString());
        QCOMPARE(playerLaunchId(u"launch:org.kde.elisa"_s), u"org.kde.elisa.desktop"_s);
        QCOMPARE(playerLaunchId(u"launch:spotify.desktop"_s), u"spotify.desktop"_s);
        QCOMPARE(playerLaunchId(u"launch:../../bin/sh"_s), QString());
        QCOMPARE(playerLaunchId(u"launch:/usr/bin/x"_s), QString());
        QCOMPARE(playerLaunchId(u"launch:"_s), QString());
        QCOMPARE(playerLaunchId(u"launch:"_s + QString(300, u'a')), QString());
    }
};

QTEST_GUILESS_MAIN(TestLiveTileAction)
#include "tst_livetileaction.moc"
