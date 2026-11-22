// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "weather.h"

#include <KLocalizedString>

#include <QCoreApplication>
#include <QDate>
#include <QJsonArray>
#include <QJsonDocument>
#include <QUrlQuery>

#include <cmath>

using namespace Qt::StringLiterals;

namespace Tessera::Weather
{


Units defaultUnits(const QLocale &locale)
{
    return locale.measurementSystem() == QLocale::ImperialUSSystem ? Units::Imperial : Units::Metric;
}

QUrl forecastUrl(const Place &place, Units units)
{
    QUrl u(u"https://api.open-meteo.com/v1/forecast"_s);
    QUrlQuery q;
    q.addQueryItem(u"latitude"_s, QString::number(place.latitude, 'f', 2));
    q.addQueryItem(u"longitude"_s, QString::number(place.longitude, 'f', 2));
    q.addQueryItem(u"current"_s, u"temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day"_s);
    q.addQueryItem(u"daily"_s, u"weather_code,temperature_2m_max,temperature_2m_min"_s);
    q.addQueryItem(u"timezone"_s, u"auto"_s);
    q.addQueryItem(u"forecast_days"_s, u"4"_s);
    if (units == Units::Imperial) {
        q.addQueryItem(u"temperature_unit"_s, u"fahrenheit"_s);
        q.addQueryItem(u"wind_speed_unit"_s, u"mph"_s);
    }
    u.setQuery(q);
    return u;
}

QUrl geocodingUrl(const QString &query, const QLocale &locale)
{
    QUrl u(u"https://geocoding-api.open-meteo.com/v1/search"_s);
    QUrlQuery q;
    q.addQueryItem(u"name"_s, QString::fromLatin1(QUrl::toPercentEncoding(query.left(100))));
    q.addQueryItem(u"count"_s, u"8"_s);
    q.addQueryItem(u"language"_s, locale.name().section(u'_', 0, 0));
    q.addQueryItem(u"format"_s, u"json"_s);
    u.setQuery(q);
    return u;
}

QList<Place> parsePlaces(const QByteArray &json)
{
    QList<Place> out;
    const QJsonArray results = QJsonDocument::fromJson(json).object().value(u"results"_s).toArray();
    for (const QJsonValue &v : results) {
        const QJsonObject o = v.toObject();
        if (!o.value(u"latitude"_s).isDouble() || !o.value(u"longitude"_s).isDouble()) continue;
        Place p;
        p.name = o.value(u"name"_s).toString().left(100);
        p.latitude = o.value(u"latitude"_s).toDouble();
        p.longitude = o.value(u"longitude"_s).toDouble();
        QStringList parts{p.name};
        for (const char *k : {"admin1", "country"}) {
            const QString s = o.value(QLatin1String(k)).toString().left(100);
            if (!s.isEmpty() && !parts.contains(s)) parts << s;
        }
        p.label = parts.join(u", "_s);
        if (p.isValid()) out << p;
        if (out.size() == 10) break;
    }
    return out;
}

Condition condition(int code, bool day)
{
    const QString night = day ? QString() : u"-night"_s;
    switch (code) {
    case 0: return {i18n("Clear"), u"weather-clear"_s + night};
    case 1: return {i18n("Mostly clear"), u"weather-few-clouds"_s + night};
    case 2: return {i18n("Partly cloudy"), u"weather-few-clouds"_s + night};
    case 3: return {i18n("Overcast"), u"weather-overcast"_s};
    case 45: case 48: return {i18n("Fog"), u"weather-fog"_s};
    case 51: case 53: case 55: return {i18n("Drizzle"), u"weather-showers-scattered"_s};
    case 56: case 57: return {i18n("Freezing drizzle"), u"weather-freezing-rain"_s};
    case 61: return {i18n("Light rain"), u"weather-showers-scattered"_s};
    case 63: return {i18n("Rain"), u"weather-showers"_s};
    case 65: return {i18n("Heavy rain"), u"weather-showers"_s};
    case 66: case 67: return {i18n("Freezing rain"), u"weather-freezing-rain"_s};
    case 71: return {i18n("Light snow"), u"weather-snow-scattered"_s};
    case 73: case 75: case 77: return {i18n("Snow"), u"weather-snow"_s};
    case 80: case 81: case 82: return {i18n("Rain showers"), u"weather-showers"_s};
    case 85: case 86: return {i18n("Snow showers"), u"weather-snow"_s};
    case 95: return {i18n("Thunderstorm"), u"weather-storm"_s};
    case 96: case 99: return {i18n("Thunderstorm with hail"), u"weather-storm"_s};
    default: return {i18n("Unknown"), u"weather-none-available"_s};
    }
}

static QString degrees(double v)
{
    long r = std::lround(v);
    if (r == 0) r = 0;   // no "-0°"
    return QString::number(r) + u"°"_s;
}

QByteArray feed(const QJsonObject &forecast, const Place &place, const QLocale &locale)
{
    const QJsonObject cur = forecast.value(u"current"_s).toObject();
    if (!cur.value(u"temperature_2m"_s).isDouble() || !cur.value(u"weather_code"_s).isDouble()) return {};
    const bool day = cur.value(u"is_day"_s).toInt(1) != 0;
    const Condition now = condition(cur.value(u"weather_code"_s).toInt(), day);

    // condition, place, then high/low: when the tile has room for one line only, the
    // captions are joined and the end is cut off, so the place goes before the numbers
    QStringList nowLines{now.text, place.name};
    const QJsonObject daily = forecast.value(u"daily"_s).toObject();
    const QJsonArray dates = daily.value(u"time"_s).toArray();
    const QJsonArray codes = daily.value(u"weather_code"_s).toArray();
    const QJsonArray highs = daily.value(u"temperature_2m_max"_s).toArray();
    const QJsonArray lows = daily.value(u"temperature_2m_min"_s).toArray();
    const int days = std::min({dates.size(), codes.size(), highs.size(), lows.size()});
    auto validDay = [&](int i) { return highs.at(i).isDouble() && lows.at(i).isDouble() && codes.at(i).isDouble(); };
    if (days > 0 && validDay(0)) {
        //: today's high and low temperature
        nowLines << i18n("H %1  L %2", degrees(highs.at(0).toDouble()), degrees(lows.at(0).toDouble()));
    }

    QJsonArray frames;
    frames << QJsonObject{{u"title"_s, degrees(cur.value(u"temperature_2m"_s).toDouble())},
                          {u"icon"_s, now.icon},
                          {u"text"_s, QJsonArray::fromStringList(nowLines)}};
    // the next three days
    QStringList next;
    QString nextIcon;
    for (int i = 1; i < days && next.size() < 3; ++i) {
        if (!validDay(i)) continue;
        const QDate d = QDate::fromString(dates.at(i).toString(), Qt::ISODate);
        if (!d.isValid()) continue;
        const Condition c = condition(codes.at(i).toInt(), true);
        if (nextIcon.isEmpty()) nextIcon = c.icon;
        next << u"%1  %2 / %3  %4"_s.arg(locale.dayName(d.dayOfWeek(), QLocale::ShortFormat), degrees(highs.at(i).toDouble()),
                                         degrees(lows.at(i).toDouble()), c.text);
    }
    if (!next.isEmpty()) {
        frames << QJsonObject{{u"title"_s, i18n("Next days")}, {u"icon"_s, nextIcon}, {u"text"_s, QJsonArray::fromStringList(next)}};
    }
    return QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, u"tessera.weather"_s},
                                     {u"template"_s, u"glance"_s}, {u"ttl"_s, 4 * 3600}, {u"flipInterval"_s, 10},
                                     {u"frames"_s, frames}})
        .toJson(QJsonDocument::Compact);
}

} // namespace Tessera::Weather
