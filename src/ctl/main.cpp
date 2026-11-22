// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
// tessera-ctl: pin to Tessera and feed live tiles from scripts. Talks to Tessera over D-Bus.
#include "ctlargs.h"

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QTextStream>

using namespace Qt::StringLiterals;

static int call(const QString &path, const QString &iface, const QString &method, const QVariantList &args, QDBusMessage *reply = nullptr)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"io.github.kal_thor.Tessera"_s, path, iface, method);
    msg.setArguments(args);
    const QDBusMessage r = QDBusConnection::sessionBus().call(msg, QDBus::Block, 15000);
    if (r.type() == QDBusMessage::ErrorMessage) {
        QString why = r.errorMessage();
        if (r.errorName() == u"org.freedesktop.DBus.Error.ServiceUnknown"_s) why = u"Tessera isn't running (is the widget in a panel?)"_s;
        QTextStream(stderr) << "tessera-ctl: " << why << Qt::endl;
        return 1;
    }
    if (reply) *reply = r;
    return 0;
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    app.setApplicationName(u"tessera-ctl"_s);
    app.setApplicationVersion(u"1"_s);
    QCommandLineParser p;
    p.setApplicationDescription(u"Pin to Tessera and feed its live tiles.\n\n"
                                "Commands:\n"
                                "  pin <file|folder|url|app-id>...  pin to the most recently opened Tessera\n"
                                "  push-feed <id> <file|->          send a live tile feed (docs/LIVE-TILES.md)\n"
                                "  clear-feed <id>                  remove a live tile feed\n"
                                "  feeds                            list the live tile feeds"_s);
    p.addHelpOption();
    p.addVersionOption();
    p.addPositionalArgument(u"command"_s, u"pin, push-feed, clear-feed or feeds"_s);
    p.process(app);
    const QStringList args = p.positionalArguments();
    if (args.isEmpty()) p.showHelp(2);
    const QString cmd = args.first();
    QTextStream out(stdout), err(stderr);
    const QString live = u"io.github.kal_thor.Tessera.LiveTiles"_s;

    if (cmd == u"pin"_s) {
        QString why;
        const QList<QUrl> urls = Tessera::Ctl::pinUrls(args.mid(1), QDir::currentPath(), &why);
        if (urls.isEmpty()) {
            err << "tessera-ctl: " << why << Qt::endl;
            return 2;
        }
        QStringList s;
        for (const QUrl &u : urls) s << u.toString(QUrl::FullyEncoded);
        QDBusMessage r;
        if (int rc = call(u"/Tessera"_s, u"io.github.kal_thor.Tessera"_s, u"Pin"_s, {s}, &r)) return rc;
        out << "pinned " << r.arguments().value(0).toStringList().size() << Qt::endl;
        return 0;
    }
    if (cmd == u"push-feed"_s && args.size() == 3) {
        QFile f;
        if (args[2] == u"-"_s) {
            if (!f.open(stdin, QIODevice::ReadOnly)) return 2;
        } else {
            f.setFileName(args[2]);
            if (!f.open(QIODevice::ReadOnly)) {
                err << "tessera-ctl: " << f.errorString() << Qt::endl;
                return 2;
            }
        }
        const QByteArray json = f.read(64 * 1024 + 1);
        if (json.size() > 64 * 1024) {
            err << "tessera-ctl: feeds are limited to 64 KiB" << Qt::endl;
            return 2;
        }
        return call(u"/LiveTiles"_s, live, u"PushFeed"_s, {args[1], QString::fromUtf8(json)});
    }
    if (cmd == u"clear-feed"_s && args.size() == 2) return call(u"/LiveTiles"_s, live, u"ClearFeed"_s, {args[1]});
    if (cmd == u"feeds"_s) {
        QDBusMessage r;
        if (int rc = call(u"/LiveTiles"_s, live, u"Feeds"_s, {}, &r)) return rc;
        for (const QString &id : r.arguments().value(0).toStringList()) out << id << Qt::endl;
        return 0;
    }
    p.showHelp(2);
}
