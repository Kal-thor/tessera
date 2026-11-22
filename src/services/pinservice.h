// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QDBusContext>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QStringList>

class TileModel;

// Pins from outside the menu (Dolphin/desktop service menu, tessera-ctl) over D-Bus:
// io.github.kal_thor.Tessera /Tessera io.github.kal_thor.Tessera.Pin(as urls) → as tile ids.
// They go to the Tessera opened most recently (each menu has its own layout).
class PinService : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.kal_thor.Tessera")
public:
    static PinService *instance();
    void markActive(TileModel *model);   // the menu was opened
    void forget(TileModel *model);
    TileModel *target() const;
public Q_SLOTS:
    Q_SCRIPTABLE QStringList Pin(const QStringList &urls);
    Q_SCRIPTABLE QString Version() { return QStringLiteral("1"); }

private:
    explicit PinService(QObject *parent = nullptr);
    QList<QPointer<TileModel>> m_models;   // most recent last
};
