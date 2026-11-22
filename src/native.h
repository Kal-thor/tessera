// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QObject>
#include <QtQml/qqmlregistration.h>

// Version handshake between the QML package (possibly from the KDE Store)
// and this compiled module (from a distro/AUR package).
class Native : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(int apiVersion READ apiVersion CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString pluginId READ pluginId CONSTANT)
public:
    using QObject::QObject;
    int apiVersion() const;
    QString version() const;
    QString pluginId() const;
};
