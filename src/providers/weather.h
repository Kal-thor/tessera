// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QList>
#include <QLocale>
#include <QString>
#include <QUrl>

namespace Tessera
{

struct Place {
    QString name;      // "Berlin"
    QString label;     // "Berlin, Land Berlin, Germany" (for the settings list)
    double latitude = 0;
    double longitude = 0;
    bool isValid() const { return latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180 && !name.isEmpty(); }
};

// Open-Meteo (no key). Pure functions: the provider does the networking.
namespace Weather
{
enum class Units { Metric, Imperial };
Units defaultUnits(const QLocale &locale);
QUrl forecastUrl(const Place &place, Units units);
QUrl geocodingUrl(const QString &query, const QLocale &locale);
QList<Place> parsePlaces(const QByteArray &json);

struct Condition {
    QString text;
    QString icon;   // freedesktop/Breeze weather-* names
};
Condition condition(int wmoCode, bool day);

// The tessera.weather feed (glance template) from a forecast answer; empty if the answer
// doesn't have what's needed.
QByteArray feed(const QJsonObject &forecast, const Place &place, const QLocale &locale);
} // namespace Weather

} // namespace Tessera
