// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "calendarsource.h"

#include <QDir>
#include <QFileInfo>

using namespace Qt::StringLiterals;

namespace Tessera::Calendar
{

QUrl sourceUrl(const QString &source)
{
    const QString s = source.trimmed();
    if (s.isEmpty() || s.size() > 4096) return {};
    if (QDir::isAbsolutePath(s)) return QUrl::fromLocalFile(QDir::cleanPath(s));
    QUrl u(s, QUrl::StrictMode);
    if (!u.isValid()) return {};
    if (u.scheme() == u"webcal"_s || u.scheme() == u"webcals"_s) u.setScheme(u"https"_s);
    if (u.scheme() == u"file"_s && QDir::isAbsolutePath(u.toLocalFile())) return QUrl::fromLocalFile(QDir::cleanPath(u.toLocalFile()));
    if ((u.scheme() == u"https"_s || u.scheme() == u"http"_s) && !u.host().isEmpty()) return u;
    return {};
}

QString displayName(const QString &source)
{
    const QUrl u = sourceUrl(source);
    if (!u.isValid()) return {};
    return u.isLocalFile() ? QFileInfo(u.toLocalFile()).fileName() : u.host();
}

} // namespace Tessera::Calendar
