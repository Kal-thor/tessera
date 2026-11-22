// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QObject>
#include <QUrl>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Reads and writes Tessera backup files (layout + settings) for the QML side.
// Local files only; written atomically and readable only by the user.
class BackupFile : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    explicit BackupFile(QObject *parent = nullptr);
    // "" on success, else a message for the user
    Q_INVOKABLE QString write(const QUrl &file, const QString &layoutJson, const QVariantMap &settings);
    // { ok, error, layout: JSON string, settings: map }
    Q_INVOKABLE QVariantMap read(const QUrl &file) const;
    // ~/tessera-backup-YYYY-MM-DD.json
    Q_INVOKABLE QUrl suggestedUrl() const;
    // A safety copy before a restore or start-over replaces everything (keeps the last 10).
    Q_INVOKABLE QString writeSafetyCopy(const QString &layoutJson, const QVariantMap &settings);
    static QString safetyDirectory();
};
