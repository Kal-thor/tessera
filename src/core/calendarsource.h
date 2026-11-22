// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QString>
#include <QUrl>

namespace Tessera::Calendar
{
// A calendar source from the settings: an https/http/webcal link or a local .ics file.
// Invalid = rejected (empty QUrl). webcal:// becomes https://.
QUrl sourceUrl(const QString &source);
// What the settings list shows: the host or file name (private links stay private).
QString displayName(const QString &source);
} // namespace Tessera::Calendar
