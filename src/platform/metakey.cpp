// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "metakey.h"
#include "metakeys.h"

#include <KGlobalAccel>
#include <Plasma/Applet>
#include <Plasma/Containment>
#include <Plasma/Corona>
#include <QAction>

using namespace Qt::StringLiterals;

namespace {
QAction *launcherAction(Plasma::Applet *applet)
{
    Plasma::Containment *c = applet ? applet->containment() : nullptr;
    Plasma::Corona *corona = c ? c->corona() : nullptr;
    // plasma-workspace's shell action behind "Activate Application Launcher" (Meta, Alt+F1)
    return corona ? corona->action(u"activate application launcher"_s) : nullptr;
}
}

MetaKey::MetaKey(QObject *parent)
    : QObject(parent)
{
}

bool MetaKey::opensTessera(QObject *object) const
{
    auto *applet = qobject_cast<Plasma::Applet *>(object);
    return applet && applet->globalShortcut() == Tessera::metaKey();
}

bool MetaKey::setOpensTessera(QObject *object, bool on)
{
    auto *applet = qobject_cast<Plasma::Applet *>(object);
    QAction *launcher = launcherAction(applet);
    if (!applet || !launcher) return false;
    const QList<QKeySequence> keys = KGlobalAccel::self()->shortcut(launcher);
    if (on) {
        KGlobalAccel::self()->setShortcut(launcher, Tessera::withoutMeta(keys), KGlobalAccel::NoAutoloading);
        applet->setGlobalShortcut(Tessera::metaKey());
        return applet->globalShortcut() == Tessera::metaKey();
    }
    if (applet->globalShortcut() == Tessera::metaKey()) applet->setGlobalShortcut(QKeySequence());
    // give it back unless someone else has taken it meanwhile
    if (KGlobalAccel::isGlobalShortcutAvailable(Tessera::metaKey()))
        KGlobalAccel::self()->setShortcut(launcher, Tessera::withMeta(keys), KGlobalAccel::NoAutoloading);
    return true;
}
