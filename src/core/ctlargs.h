// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QList>
#include <QString>
#include <QStringList>
#include <QUrl>

namespace Tessera
{
// A URL a "url" tile may hold: a local file, http(s), or a KIO network location
// (smb, sftp, nfs, ftp, webdav, …) with a host. Never javascript:, data: and the like.
bool isPinnableUrl(const QUrl &url);
// A KIO network location (not http(s) or a local file) that isPinnableUrl accepts.
bool isNetworkUrl(const QUrl &url);
} // namespace Tessera

namespace Tessera::Ctl
{
// tessera-ctl pin arguments → URLs Tessera understands: existing paths (relative to `cwd`)
// become file URLs, http(s)/file and network (smb://, sftp://, …) URLs stay, app ids
// become applications:<id>.desktop.
// Any argument that's none of these makes the whole call fail with a reason.
QList<QUrl> pinUrls(const QStringList &args, const QString &cwd, QString *error);
// The Dolphin/desktop right-click entry (KIO service menu) in `dir`: label "start" →
// "Pin to Start", "tessera" → "Pin to Tessera". Written only when it changes; executable,
// as KIO requires for menus outside the system folders. False for any other label.
bool writePinServiceMenu(const QString &dir, const QString &label);
} // namespace Tessera::Ctl
