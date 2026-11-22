// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QObject>
#include <QUrl>
#include <QtQml/qqmlregistration.h>

class UserInfo : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString fullName READ fullName CONSTANT)
    Q_PROPERTY(QString loginName READ loginName CONSTANT)
    Q_PROPERTY(QUrl avatar READ avatar NOTIFY avatarChanged)
public:
    explicit UserInfo(QObject *parent = nullptr);
    QString fullName() const;
    QString loginName() const;
    QUrl avatar() const;
    Q_INVOKABLE void refresh() { Q_EMIT avatarChanged(); }
Q_SIGNALS:
    void avatarChanged();
};
