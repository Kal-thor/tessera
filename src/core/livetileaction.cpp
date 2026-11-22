// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "livetileaction.h"

#include <QRegularExpression>
#include <QStringList>

using namespace Qt::StringLiterals;

namespace Tessera {

LiveTileTarget liveTileTarget(const QString &feed, const std::function<bool(const QString &)> &installed)
{
    struct Choice {
        QStringList apps;
        QString install;
    };
    static const QHash<QString, Choice> choices{
        {u"tessera.clock"_s, {{u"org.kde.kclock.desktop"_s, u"org.gnome.clocks.desktop"_s}, u"appstream://org.kde.kclock"_s}},
        {u"tessera.weather"_s, {{u"org.kde.kweather.desktop"_s, u"org.gnome.Weather.desktop"_s}, u"appstream://org.kde.kweather"_s}},
        {u"tessera.calendar"_s, {{u"org.kde.merkuro.calendar.desktop"_s, u"org.kde.korganizer.desktop"_s, u"org.gnome.Calendar.desktop"_s},
                                 u"appstream://org.kde.merkuro.calendar"_s}},
    };
    if (feed == u"tessera.media") return {LiveTileTarget::Player, {}};
    const auto it = choices.constFind(feed);
    if (it == choices.cend()) return {};
    for (const QString &app : it->apps)
        if (installed(app)) return {LiveTileTarget::App, app};
    return {LiveTileTarget::Install, it->install};
}

QString playerLaunchId(const QString &reply)
{
    if (!reply.startsWith(u"launch:")) return {};
    static const QRegularExpression ok(u"^[A-Za-z0-9._-]{1,200}$"_s);
    QString id = reply.mid(7);
    if (!ok.match(id).hasMatch() || id.startsWith(u'.')) return {};
    if (!id.endsWith(u".desktop")) id += u".desktop"_s;
    return id;
}
}
