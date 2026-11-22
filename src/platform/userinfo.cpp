// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "userinfo.h"

#include <KUser>
#include <QFileInfo>

UserInfo::UserInfo(QObject *parent)
    : QObject(parent)
{
}

QString UserInfo::fullName() const
{
    KUser u;
    const QString full = u.property(KUser::FullName).toString();
    return full.isEmpty() ? u.loginName() : full;
}

QString UserInfo::loginName() const
{
    return KUser().loginName();
}

QUrl UserInfo::avatar() const
{
    KUser u;
    const QStringList candidates{
        u.faceIconPath(),
        QStringLiteral("/var/lib/AccountsService/icons/") + u.loginName(),
    };
    for (const QString &p : candidates) {
        if (!p.isEmpty() && QFileInfo(p).isReadable()) {
            return QUrl::fromLocalFile(p);
        }
    }
    return {};
}
