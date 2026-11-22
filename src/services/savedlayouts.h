// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QObject>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Named saved layouts, for switching between setups: ~/.local/share/tessera/saved/<id>.json.
// Each file is an ordinary Tessera backup with a "name" (tiles, and settings when saved with
// them), so exporting one gives a backup and any backup can be imported. Everything read is
// validated like a backup; damaged or foreign files in the folder are skipped.
class SavedLayouts : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // bumps on every change, for QML bindings over list()
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    static constexpr int MaxLayouts = 100;
    static constexpr int MaxName = 80;

    explicit SavedLayouts(QObject *parent = nullptr);
    static QString directory();
    int revision() const { return m_revision; }

    // [{ id, name, created (ISO), hasSettings }], sorted by name ignoring case
    Q_INVOKABLE QVariantList list() const;
    Q_INVOKABLE bool exists(const QString &name) const;
    // "" on success, else a message for the user. The same name (ignoring case) is overwritten.
    Q_INVOKABLE QString save(const QString &name, const QString &layoutJson, const QVariantMap &settings);
    // { ok, error, name, layout: JSON string, settings: map }
    Q_INVOKABLE QVariantMap read(const QString &id) const;
    Q_INVOKABLE QString rename(const QString &id, const QString &name);
    Q_INVOKABLE bool remove(const QString &id);
    Q_INVOKABLE QString exportTo(const QString &id, const QUrl &file) const;
    // { ok, error, id }: any Tessera backup; named after the file when it has no name
    Q_INVOKABLE QVariantMap importFrom(const QUrl &file);

Q_SIGNALS:
    void changed();

private:
    struct Entry { QString id, name, created; bool hasSettings = false; };
    QList<Entry> entries() const;
    QString idForName(const QString &name) const;
    QString uniqueName(const QString &name) const;
    void bump();
    int m_revision = 0;
};
