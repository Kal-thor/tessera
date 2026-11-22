// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QString>
#include <QUrl>

namespace Tessera
{
// App id to pin for a dropped/searched .desktop file. Installed apps (also via
// symlinks or copies, like desktop icons) resolve to their storage id; other
// launchers keep their path; anything that isn't an application gives "".
QString storageIdForDesktopFile(const QUrl &url);
}
