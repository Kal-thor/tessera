// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QString>

namespace Tessera
{
// Section header ("A".."Z", "#" for digits, "&" for symbols) for an app name.
// Non-Latin scripts are transliterated so e.g. "Ж…" files under "Z" and
// "微信" under "W", matching the A–Z jump grid.
QString sectionKey(const QString &name);
}
