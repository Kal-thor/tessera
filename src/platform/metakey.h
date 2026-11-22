// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QObject>
#include <QQmlEngine>

// "Meta key: Opens Tessera" (Settings → General), with Plasma's public APIs only: Meta moves from
// Plasma's "Activate Application Launcher" action (which opens the first launcher Plasma created,
// whatever the panel order) to this widget's own global shortcut (Applet::globalShortcut, the
// "Keyboard Shortcut" setting every widget has). Off gives it back; Alt+F1 stays with Plasma.
class MetaKey : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    explicit MetaKey(QObject *parent = nullptr);
    // `applet`: the widget (Plasmoid in QML)
    Q_INVOKABLE bool opensTessera(QObject *applet) const;
    // false if Plasma's launcher action wasn't found (nothing is changed then)
    Q_INVOKABLE bool setOpensTessera(QObject *applet, bool on);
};
