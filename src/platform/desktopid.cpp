// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "desktopid.h"

#include <KService>
#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>

QString Tessera::storageIdForDesktopFile(const QUrl &url)
{
    if (!url.isLocalFile() || !url.toLocalFile().endsWith(QLatin1String(".desktop"))) return {};
    const QString path = url.toLocalFile();
    const KService service(path);
    if (!service.isValid() || !service.isApplication()) return {};

    // 1. The file (or what a symlink points to) is inside an applications directory:
    //    its menu id is the path relative to that directory, with "/" -> "-".
    const QString canonical = QFileInfo(path).canonicalFilePath();
    const auto appDirs = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    for (const QString &dir : appDirs) {
        const QString base = QFileInfo(dir).canonicalFilePath();
        if (base.isEmpty() || !canonical.startsWith(base + u'/')) continue;
        const QString menuId = canonical.mid(base.size() + 1).replace(u'/', u'-');
        const KService::Ptr s = KService::serviceByMenuId(menuId);
        if (s && QFileInfo(s->entryPath()).canonicalFilePath() == canonical) return s->storageId();
    }
    // 2. A copy of an installed app (same file name, same command).
    const KService::Ptr byName = KService::serviceByStorageId(QFileInfo(path).fileName());
    if (byName && byName->isApplication() && byName->exec() == service.exec()) return byName->storageId();
    // 3. A launcher that isn't installed: pin it by its path.
    return path;
}
