// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "ctlargs.h"

#include <QDir>
#include <QFileInfo>
#include <QSaveFile>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace Tessera::Ctl
{

QList<QUrl> pinUrls(const QStringList &args, const QString &cwd, QString *error)
{
    QList<QUrl> out;
    if (args.isEmpty()) {
        if (error) *error = u"nothing to pin"_s;
        return {};
    }
    static const QRegularExpression appId(u"^[A-Za-z0-9][A-Za-z0-9._-]{0,200}$"_s);
    for (const QString &a : args) {
        const QFileInfo fi(QDir(cwd), a);
        if (fi.exists()) {
            out << QUrl::fromLocalFile(fi.absoluteFilePath());
            continue;
        }
        const QUrl u(a, QUrl::StrictMode);
        if (u.isValid() && (u.scheme() == u"https"_s || u.scheme() == u"http"_s || u.scheme() == u"file"_s) && (u.isLocalFile() || !u.host().isEmpty())) {
            out << u;
            continue;
        }
        if (u.isValid() && u.scheme() == u"applications"_s && appId.match(u.path()).hasMatch()) {
            out << u;
            continue;
        }
        if (appId.match(a).hasMatch() && a.contains(u'.')) {
            out << QUrl(u"applications:"_s + (a.endsWith(u".desktop"_s) ? a : a + u".desktop"_s));
            continue;
        }
        if (error) *error = u"\"%1\" isn't a file, a web address or an app id"_s.arg(a);
        return {};
    }
    return out;
}

bool writePinServiceMenu(const QString &dir, const QString &label)
{
    if (label != u"start"_s && label != u"tessera"_s) return false;
    const QByteArray name = label == u"start"_s ? "Pin to Start" : "Pin to Tessera";
    const QByteArray content = "[Desktop Entry]\n"
                               "Type=Service\n"
                               "MimeType=all/all;\n"
                               "Actions=pinToStart;\n"
                               "X-KDE-Priority=TopLevel\n"
                               "\n"
                               "[Desktop Action pinToStart]\n"
                               "Name=" + name + "\n"
                               "Icon=pin\n"
                               "Exec=tessera-ctl pin %U\n";
    const QString path = dir + u"/tessera-pin.desktop"_s;
    QFile existing(path);
    if (existing.open(QIODevice::ReadOnly) && existing.read(4096) == content) return true;
    existing.close();
    if (!QDir().mkpath(dir)) return false;
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly) || f.write(content) != content.size() || !f.commit()) return false;
    return QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner | QFile::ReadGroup | QFile::ExeGroup
                                           | QFile::ReadOther | QFile::ExeOther);
}

} // namespace Tessera::Ctl
