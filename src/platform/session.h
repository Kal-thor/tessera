// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QtQml/qqmlregistration.h>
#include <sessionmanagement.h>

// Lock / sleep / restart / shut down / log out / switch user.
// Thin wrapper over the public libkworkspace SessionManagement.
class Session : public SessionManagement
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    explicit Session(QObject *parent = nullptr)
        : SessionManagement(parent)
    {
    }
};
