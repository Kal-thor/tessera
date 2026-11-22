// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "activitylayoutsource.h"
#include "activitylayouts.h"
#include "layoutdocument.h"
#include "layoutstore.h"

#include <PlasmaActivities/Consumer>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QUuid>

using namespace Qt::StringLiterals;

ActivityLayoutSource::ActivityLayoutSource(QObject *parent)
    : QObject(parent)
    , m_consumer(new KActivities::Consumer(this))
{
    connect(m_consumer, &KActivities::Consumer::currentActivityChanged, this, &ActivityLayoutSource::currentActivityChanged);
    connect(m_consumer, &KActivities::Consumer::serviceStatusChanged, this, &ActivityLayoutSource::currentActivityChanged);
}

QString ActivityLayoutSource::currentActivity() const
{
    return m_consumer->serviceStatus() == KActivities::Consumer::Running ? m_consumer->currentActivity() : QString();
}

QVariantMap ActivityLayoutSource::choose(const QStringList &map, const QString &currentLayoutId) const
{
    const auto c = Tessera::ActivityLayouts::choose(map, currentActivity(), currentLayoutId, [] {
        return QUuid::createUuid().toString(QUuid::WithoutBraces);
    });
    if (c.created) {
        // a new Activity starts with no tiles (not the first-run starter)
        const QString path = LayoutStore::directory() + u'/' + c.layoutId + u".json"_s;
        if (!QFile::exists(path)) {
            QDir().mkpath(LayoutStore::directory());
            QSaveFile f(path);
            if (f.open(QIODevice::WriteOnly)) {
                f.write(Tessera::LayoutDocument().toJson());
                f.commit();
            }
        }
    }
    return {{u"layoutId"_s, c.layoutId}, {u"map"_s, c.map}, {u"created"_s, c.created}};
}
