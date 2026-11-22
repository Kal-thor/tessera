// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QByteArray>
#include <QString>
#include <QVariantMap>

#include "layoutdocument.h"

namespace Tessera {

// One file with a layout and the applet settings ("tessera-backup", version 1).
// Reading validates everything: malformed or oversized input is rejected, never applied.
namespace Backup {
inline constexpr int Version = 1;
inline constexpr qint64 MaxBytes = LayoutDocument::MaxFileBytes + 1024 * 1024;
inline constexpr int MaxSettings = 200;
inline constexpr int MaxString = 16384;
inline constexpr int MaxListItems = 200;

struct Contents {
    LayoutDocument layout;
    QVariantMap settings;   // only strings, bools, numbers and string lists
    QString name;           // optional: a saved layout's name
};
inline constexpr int MaxName = 80;

QByteArray serialize(const LayoutDocument &layout, const QVariantMap &settings, const QString &name = QString());
bool parse(const QByteArray &data, Contents *out, QString *error = nullptr);
// the settings that are safe and meaningful to carry over (drops unknown types, bad keys)
QVariantMap cleanSettings(const QVariantMap &settings);
}
}
