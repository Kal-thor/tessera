// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "weather.h"
#include "feedvalidator.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTest>
#include <QUrlQuery>

using namespace Qt::StringLiterals;
using namespace Tessera;

class TestWeather : public QObject
{
    Q_OBJECT

    // trimmed real Open-Meteo answer (New York, 2026-11-02)
    static QJsonObject forecast(int code = 2, int isDay = 1)
    {
        return QJsonDocument::fromJson(QStringLiteral(R"({
          "timezone": "America/New_York",
          "current": {"time": "2026-11-02T12:15", "temperature_2m": 15.1, "apparent_temperature": 13.4,
                      "relative_humidity_2m": 61, "wind_speed_10m": 11.2, "weather_code": %1, "is_day": %2},
          "current_units": {"temperature_2m": "°C", "wind_speed_10m": "km/h"},
          "daily": {"time": ["2026-11-02", "2026-11-03", "2026-11-04", "2026-11-05"],
                    "weather_code": [2, 61, 71, 0],
                    "temperature_2m_max": [17.4, 12.0, 4.6, 9.9],
                    "temperature_2m_min": [8.2, 6.5, -1.2, 0.4]}
        })").arg(code).arg(isDay).toUtf8()).object();
    }
    static Place nyc() { return {u"New York"_s, u"New York, United States"_s, 40.71, -74.01}; }

private Q_SLOTS:
    void forecastUrl()
    {
        const QUrl u = Weather::forecastUrl(nyc(), Weather::Units::Metric);
        QCOMPARE(u.scheme(), u"https"_s);
        QCOMPARE(u.host(), u"api.open-meteo.com"_s);
        const QUrlQuery q(u);
        QCOMPARE(q.queryItemValue(u"latitude"_s), u"40.71"_s);
        QCOMPARE(q.queryItemValue(u"longitude"_s), u"-74.01"_s);
        QVERIFY(q.queryItemValue(u"current"_s).contains(u"weather_code"_s));
        QVERIFY(q.queryItemValue(u"daily"_s).contains(u"temperature_2m_max"_s));
        QCOMPARE(q.queryItemValue(u"timezone"_s), u"auto"_s);
        QVERIFY(!q.hasQueryItem(u"temperature_unit"_s));
        const QUrlQuery imp(Weather::forecastUrl(nyc(), Weather::Units::Imperial));
        QCOMPARE(imp.queryItemValue(u"temperature_unit"_s), u"fahrenheit"_s);
        QCOMPARE(imp.queryItemValue(u"wind_speed_unit"_s), u"mph"_s);
    }

    void unitsFromLocale()
    {
        QCOMPARE(Weather::defaultUnits(QLocale(u"en_US"_s)), Weather::Units::Imperial);
        QCOMPARE(Weather::defaultUnits(QLocale(u"en_GB"_s)), Weather::Units::Metric);
        QCOMPARE(Weather::defaultUnits(QLocale(u"de_DE"_s)), Weather::Units::Metric);
    }

    void codes_data()
    {
        QTest::addColumn<int>("code");
        QTest::addColumn<bool>("day");
        QTest::addColumn<QString>("icon");
        QTest::newRow("clear day") << 0 << true << u"weather-clear"_s;
        QTest::newRow("clear night") << 0 << false << u"weather-clear-night"_s;
        QTest::newRow("partly") << 2 << true << u"weather-few-clouds"_s;
        QTest::newRow("partly night") << 2 << false << u"weather-few-clouds-night"_s;
        QTest::newRow("overcast") << 3 << true << u"weather-overcast"_s;
        QTest::newRow("fog") << 45 << true << u"weather-fog"_s;
        QTest::newRow("drizzle") << 53 << true << u"weather-showers-scattered"_s;
        QTest::newRow("rain") << 63 << true << u"weather-showers"_s;
        QTest::newRow("freezing") << 67 << true << u"weather-freezing-rain"_s;
        QTest::newRow("snow") << 73 << true << u"weather-snow"_s;
        QTest::newRow("showers") << 81 << true << u"weather-showers"_s;
        QTest::newRow("storm") << 95 << true << u"weather-storm"_s;
        QTest::newRow("unknown") << 42 << true << u"weather-none-available"_s;
    }
    void codes()
    {
        QFETCH(int, code);
        QFETCH(bool, day);
        QFETCH(QString, icon);
        const Weather::Condition c = Weather::condition(code, day);
        QCOMPARE(c.icon, icon);
        QVERIFY(!c.text.isEmpty());
    }

    void feedFromForecast()
    {
        const QByteArray json = Weather::feed(forecast(), nyc(), QLocale(u"en_US"_s));
        FeedSnapshot s;
        QString err;
        QVERIFY2(validateFeed(json, u"tessera.weather"_s, &s, &err), qPrintable(err));   // what Tessera will accept
        QCOMPARE(s.templ, u"glance"_s);
        QVERIFY(s.ttl >= 3 * 3600);
        QVERIFY(s.frames.size() >= 2);
        const FeedFrame now = s.frames[0];
        QCOMPARE(now.title, u"15°"_s);                                   // rounded
        QCOMPARE(now.icon, u"weather-few-clouds"_s);
        QCOMPARE(now.text.value(0), u"Partly cloudy"_s);
        QVERIFY2(now.text.join(u' ').contains(u"17°"_s) && now.text.join(u' ').contains(u"8°"_s), qPrintable(now.text.join(u'|')));
        QCOMPARE(now.text.value(1), u"New York"_s);                     // the place before the numbers
        // the next days
        const FeedFrame days = s.frames[1];
        QVERIFY2(days.text.size() == 3, qPrintable(days.text.join(u'|')));
        QVERIFY2(days.text[0].startsWith(u"Tue"_s) && days.text[0].contains(u"12°"_s) && days.text[0].contains(u"7°"_s), qPrintable(days.text[0]));
        QVERIFY(days.text[1].contains(u"-1°"_s));
        QCOMPARE(days.icon, u"weather-showers-scattered"_s);             // tomorrow: light rain (61)
    }

    void negativeZeroAndRounding()
    {
        QJsonObject f = forecast();
        QJsonObject cur = f.value(u"current"_s).toObject();
        cur.insert(u"temperature_2m"_s, -0.4);
        f.insert(u"current"_s, cur);
        FeedSnapshot s;
        QVERIFY(validateFeed(Weather::feed(f, nyc(), QLocale(u"en_US"_s)), u"tessera.weather"_s, &s, nullptr));
        QCOMPARE(s.frames[0].title, u"0°"_s);                            // never "-0°"
    }

    void brokenForecast()
    {
        // anything unexpected: no feed rather than a wrong one
        QVERIFY(Weather::feed(QJsonObject(), nyc(), QLocale()).isEmpty());
        QJsonObject f = forecast();
        f.remove(u"current"_s);
        QVERIFY(Weather::feed(f, nyc(), QLocale()).isEmpty());
        f = forecast();
        QJsonObject cur = f.value(u"current"_s).toObject();
        cur.insert(u"temperature_2m"_s, u"hot"_s);
        f.insert(u"current"_s, cur);
        QVERIFY(Weather::feed(f, nyc(), QLocale()).isEmpty());
        // daily missing: the current frame alone is still fine
        f = forecast();
        f.remove(u"daily"_s);
        FeedSnapshot s;
        QVERIFY(validateFeed(Weather::feed(f, nyc(), QLocale(u"en_US"_s)), u"tessera.weather"_s, &s, nullptr));
        QCOMPARE(s.frames.size(), 1);
    }

    void geocoding()
    {
        const QUrl u = Weather::geocodingUrl(u"Berlin & co"_s, QLocale(u"de_DE"_s));
        QCOMPARE(u.host(), u"geocoding-api.open-meteo.com"_s);
        QCOMPARE(QUrlQuery(u).queryItemValue(u"name"_s, QUrl::FullyDecoded), u"Berlin & co"_s);
        QCOMPARE(QUrlQuery(u).queryItemValue(u"language"_s), u"de"_s);
        const QByteArray json = R"({"results":[
            {"name":"Berlin","latitude":52.52437,"longitude":13.41053,"country":"Germany","admin1":"Land Berlin"},
            {"name":"Berlin","latitude":44.46867,"longitude":-71.18508,"country":"United States","admin1":"New Hampshire"},
            {"name":"Broken","latitude":"x","longitude":1},
            {"name":"Far","latitude":95,"longitude":1}]})";
        const QList<Place> places = Weather::parsePlaces(json);
        QCOMPARE(places.size(), 2);
        QCOMPARE(places[0].name, u"Berlin"_s);
        QCOMPARE(places[0].label, u"Berlin, Land Berlin, Germany"_s);
        QCOMPARE(places[1].label, u"Berlin, New Hampshire, United States"_s);
        QVERIFY(qAbs(places[1].longitude + 71.18508) < 1e-6);
        QVERIFY(Weather::parsePlaces("{}").isEmpty());
        QVERIFY(Weather::parsePlaces("garbage").isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestWeather)
#include "tst_weather.moc"
