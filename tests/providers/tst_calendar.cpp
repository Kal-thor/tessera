// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "calendar.h"
#include "feedvalidator.h"

#include <QTest>

using namespace Qt::StringLiterals;
using namespace Tessera;

// Monday 2026-11-02, 09:00 in New York
static const QTimeZone NY(QByteArrayLiteral("America/New_York"));
static QDateTime ny(int d, int h, int m = 0) { return QDateTime(QDate(2026, 11, d), QTime(h, m), NY); }

static QByteArray ics(const QByteArray &events, const QByteArray &extra = {})
{
    return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//test//EN\r\n" + extra + events + "END:VCALENDAR\r\n";
}

class TestCalendar : public QObject
{
    Q_OBJECT

    static QList<Calendar::Occurrence> upcoming(const QByteArray &data, const QDateTime &now = ny(2, 9))
    {
        QString err;
        auto cal = Calendar::parse(data, &err);
        if (!cal) qWarning() << err;
        return Calendar::upcoming({cal}, now, 7, 20);
    }
    static QStringList titles(const QList<Calendar::Occurrence> &os)
    {
        QStringList t;
        for (const auto &o : os) t << o.summary;
        return t;
    }

private Q_SLOTS:
    void single()
    {
        const auto os = upcoming(ics("BEGIN:VEVENT\r\nUID:1\r\nDTSTART:20261102T190000Z\r\nDTEND:20261102T200000Z\r\n"
                                     "SUMMARY:Dentist\r\nLOCATION:Main St 5\r\nEND:VEVENT\r\n"));
        QCOMPARE(os.size(), 1);
        QCOMPARE(os[0].summary, u"Dentist"_s);
        QCOMPARE(os[0].location, u"Main St 5"_s);
        QCOMPARE(os[0].start, ny(2, 14));    // 19:00 UTC = 2 PM in New York
        QCOMPARE(os[0].end, ny(2, 15));
        QVERIFY(!os[0].allDay);
    }

    void pastAndFarAwayLeftOut()
    {
        const auto os = upcoming(ics("BEGIN:VEVENT\r\nUID:a\r\nDTSTART:20261101T150000Z\r\nDTEND:20261101T160000Z\r\nSUMMARY:Yesterday\r\nEND:VEVENT\r\n"
                                     "BEGIN:VEVENT\r\nUID:b\r\nDTSTART:20261120T150000Z\r\nDTEND:20261120T160000Z\r\nSUMMARY:Later\r\nEND:VEVENT\r\n"
                                     "BEGIN:VEVENT\r\nUID:c\r\nDTSTART:20261102T100000Z\r\nDTEND:20261102T110000Z\r\nSUMMARY:Ended at 6\r\nEND:VEVENT\r\n"));
        QVERIFY(os.isEmpty());
    }

    void inProgressIncluded()
    {
        const auto os = upcoming(ics("BEGIN:VEVENT\r\nUID:a\r\nDTSTART:20261102T133000Z\r\nDTEND:20261102T150000Z\r\nSUMMARY:Workshop\r\nEND:VEVENT\r\n"));
        QCOMPARE(titles(os), QStringList{u"Workshop"_s});   // 8:30–10:00, it's 9:00
        QVERIFY(os[0].start < ny(2, 9));
    }

    void weeklyWithExceptionsAndAMovedOne()
    {
        // weekly standup Mon/Wed/Fri 9:30 NY; Wednesday is cancelled (EXDATE); Friday moved to 11:00
        const QByteArray data = ics(
            "BEGIN:VEVENT\r\nUID:standup\r\nDTSTART;TZID=America/New_York:20261026T093000\r\nDTEND;TZID=America/New_York:20261026T094500\r\n"
            "RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR\r\nEXDATE;TZID=America/New_York:20261104T093000\r\nSUMMARY:Standup\r\nEND:VEVENT\r\n"
            "BEGIN:VEVENT\r\nUID:standup\r\nRECURRENCE-ID;TZID=America/New_York:20261106T093000\r\n"
            "DTSTART;TZID=America/New_York:20261106T110000\r\nDTEND;TZID=America/New_York:20261106T111500\r\nSUMMARY:Standup (moved)\r\nEND:VEVENT\r\n");
        const auto os = upcoming(data);
        QStringList got;
        for (const auto &o : os) got << o.start.toTimeZone(NY).toString(u"ddd HH:mm"_s) + u' ' + o.summary;
        QCOMPARE(got, (QStringList{u"Mon 09:30 Standup"_s, u"Fri 11:00 Standup (moved)"_s, u"Mon 09:30 Standup"_s}));
    }

    void allDayAndMultiDay()
    {
        const auto os = upcoming(ics("BEGIN:VEVENT\r\nUID:a\r\nDTSTART;VALUE=DATE:20261103\r\nDTEND;VALUE=DATE:20261104\r\nSUMMARY:Election Day\r\nEND:VEVENT\r\n"
                                     "BEGIN:VEVENT\r\nUID:b\r\nDTSTART;VALUE=DATE:20261101\r\nDTEND;VALUE=DATE:20261104\r\nSUMMARY:Conference\r\nEND:VEVENT\r\n"));
        QCOMPARE(titles(os), (QStringList{u"Conference"_s, u"Election Day"_s}));   // the running one first
        QVERIFY(os[0].allDay && os[1].allDay);
        QCOMPARE(os[1].start.date(), QDate(2026, 11, 3));
        QCOMPARE(os[0].end.date(), QDate(2026, 11, 3));    // last day, inclusive
    }

    void outlookTimeZone()
    {
        // Outlook: Windows zone names with a VTIMEZONE block
        const QByteArray tz = "BEGIN:VTIMEZONE\r\nTZID:Pacific Standard Time\r\n"
                              "BEGIN:STANDARD\r\nDTSTART:16011104T020000\r\nRRULE:FREQ=YEARLY;BYDAY=1SU;BYMONTH=11\r\nTZOFFSETFROM:-0700\r\nTZOFFSETTO:-0800\r\nEND:STANDARD\r\n"
                              "BEGIN:DAYLIGHT\r\nDTSTART:16010311T020000\r\nRRULE:FREQ=YEARLY;BYDAY=2SU;BYMONTH=3\r\nTZOFFSETFROM:-0800\r\nTZOFFSETTO:-0700\r\nEND:DAYLIGHT\r\nEND:VTIMEZONE\r\n";
        const auto os = upcoming(ics("BEGIN:VEVENT\r\nUID:o\r\nDTSTART;TZID=Pacific Standard Time:20261102T090000\r\n"
                                     "DTEND;TZID=Pacific Standard Time:20261102T100000\r\nSUMMARY:West coast call\r\nEND:VEVENT\r\n", tz));
        QCOMPARE(os.size(), 1);
        QCOMPARE(os[0].start, ny(2, 12));    // 9 AM Pacific = noon New York
    }

    void cancelledLeftOut()
    {
        const auto os = upcoming(ics("BEGIN:VEVENT\r\nUID:a\r\nDTSTART:20261102T190000Z\r\nDTEND:20261102T200000Z\r\nSTATUS:CANCELLED\r\nSUMMARY:Off\r\nEND:VEVENT\r\n"
                                     "BEGIN:VEVENT\r\nUID:b\r\nDTSTART:20261102T190000Z\r\nSUMMARY:No end\r\nEND:VEVENT\r\n"));
        QCOMPARE(titles(os), QStringList{u"No end"_s});
    }

    void severalCalendarsMerged()
    {
        auto a = Calendar::parse(ics("BEGIN:VEVENT\r\nUID:1\r\nDTSTART:20261103T150000Z\r\nDTEND:20261103T160000Z\r\nSUMMARY:B\r\nEND:VEVENT\r\n"), nullptr);
        auto b = Calendar::parse(ics("BEGIN:VEVENT\r\nUID:1\r\nDTSTART:20261102T150000Z\r\nDTEND:20261102T160000Z\r\nSUMMARY:A\r\nEND:VEVENT\r\n"), nullptr);
        QCOMPARE(titles(Calendar::upcoming({a, b, nullptr}, ny(2, 9), 7, 20)), (QStringList{u"A"_s, u"B"_s}));
    }

    void broken()
    {
        QString err;
        QVERIFY(!Calendar::parse("not a calendar", &err));
        QVERIFY(!err.isEmpty());
        QVERIFY(!Calendar::parse(QByteArray(), &err));
        QVERIFY(!Calendar::parse("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:garbage\r\nEND:VEVENT\r\n", &err));   // truncated
    }

    // (the US locale puts a narrow no-break space before AM/PM, so "2:00" and "PM" never
    // land on different lines)
    void feedNext()
    {
        const QLocale us(u"en_US"_s);
        QList<Calendar::Occurrence> os{
            {u"Dentist"_s, u"Main St 5"_s, ny(2, 14), ny(2, 15), false},
            {u"Election Day"_s, {}, QDateTime(QDate(2026, 11, 3), QTime(0, 0), NY), QDateTime(QDate(2026, 11, 3), QTime(0, 0), NY), true},
            {u"Standup"_s, {}, ny(4, 9, 30), ny(4, 9, 45), false},
        };
        FeedSnapshot s;
        QString err;
        QVERIFY2(validateFeed(Calendar::feed(os, ny(2, 9), us, NY), u"tessera.calendar"_s, &s, &err), qPrintable(err));
        QCOMPARE(s.frames.size(), 2);
        QCOMPARE(s.frames[0].title, u"Dentist"_s);
        QCOMPARE(s.frames[0].icon, u"view-calendar"_s);
        QCOMPARE(s.frames[0].text.value(0), u"Today, 2:00\u202FPM – 3:00\u202FPM"_s);
        QCOMPARE(s.frames[0].text.value(1), u"Main St 5"_s);
        QCOMPARE(s.frames[1].title, u"Coming up"_s);
        QCOMPARE(s.frames[1].text, (QStringList{u"Today 2:00\u202FPM  Dentist"_s, u"Tomorrow  Election Day"_s, u"Wed 9:30\u202FAM  Standup"_s}));
        QCOMPARE(s.badge, -1);
    }
    void feedWording_data()
    {
        QTest::addColumn<QDateTime>("start");
        QTest::addColumn<QDateTime>("end");
        QTest::addColumn<bool>("allDay");
        QTest::addColumn<QString>("when");
        QTest::newRow("now") << ny(2, 8, 30) << ny(2, 10) << false << u"Now, until 10:00\u202FAM"_s;
        QTest::newRow("tomorrow") << ny(3, 9) << ny(3, 9, 30) << false << u"Tomorrow, 9:00\u202FAM – 9:30\u202FAM"_s;
        QTest::newRow("later this week") << ny(5, 13) << ny(5, 14) << false << u"Thursday, 1:00\u202FPM – 2:00\u202FPM"_s;
        QTest::newRow("all day today") << QDateTime(QDate(2026, 11, 2), QTime(0, 0), NY) << QDateTime(QDate(2026, 11, 2), QTime(0, 0), NY) << true << u"Today, all day"_s;
        QTest::newRow("several days") << QDateTime(QDate(2026, 11, 1), QTime(0, 0), NY) << QDateTime(QDate(2026, 11, 3), QTime(0, 0), NY) << true << u"Until Tuesday"_s;
        QTest::newRow("past midnight") << ny(2, 22) << ny(3, 1) << false << u"Today, 10:00\u202FPM – 1:00\u202FAM"_s;
    }
    void feedWording()
    {
        QFETCH(QDateTime, start);
        QFETCH(QDateTime, end);
        QFETCH(bool, allDay);
        QFETCH(QString, when);
        FeedSnapshot s;
        QVERIFY(validateFeed(Calendar::feed({{u"X"_s, {}, start, end, allDay}}, ny(2, 9), QLocale(u"en_US"_s), NY), u"tessera.calendar"_s, &s, nullptr));
        QCOMPARE(s.frames[0].text.value(0), when);
    }
    void feedEmpty()
    {
        FeedSnapshot s;
        QVERIFY(validateFeed(Calendar::feed({}, ny(2, 9), QLocale(u"en_US"_s), NY), u"tessera.calendar"_s, &s, nullptr));
        QCOMPARE(s.frames.size(), 1);
        QCOMPARE(s.frames[0].text.value(0), u"No events in the next 7 days"_s);
    }

    void messageFeed()
    {
        const QByteArray json = Calendar::messageFeed(u"No calendars set up in KDE"_s);
        FeedSnapshot snap;
        QString error;
        QVERIFY2(validateFeed(json, u"tessera.calendar"_s, &snap, &error), qPrintable(error));
        QVERIFY(json.contains("No calendars set up in KDE"));
        QVERIFY(Calendar::messageFeed(QString(5000, u'x')).size() < 2000);   // capped
    }

    void sources()
    {
        QCOMPARE(Calendar::sourceUrl(u"webcal://calendar.google.com/x/basic.ics"_s), QUrl(u"https://calendar.google.com/x/basic.ics"_s));
        QCOMPARE(Calendar::sourceUrl(u"https://cloud.example/remote.php/dav/x?export"_s), QUrl(u"https://cloud.example/remote.php/dav/x?export"_s));
        QCOMPARE(Calendar::sourceUrl(u"/home/user/cal.ics"_s), QUrl::fromLocalFile(u"/home/user/cal.ics"_s));
        QCOMPARE(Calendar::sourceUrl(u"file:///home/user/cal.ics"_s), QUrl::fromLocalFile(u"/home/user/cal.ics"_s));
        QVERIFY(!Calendar::sourceUrl(u"ftp://x/y.ics"_s).isValid());
        QVERIFY(!Calendar::sourceUrl(u"relative.ics"_s).isValid());
        QVERIFY(!Calendar::sourceUrl(u"javascript:alert(1)"_s).isValid());
        QVERIFY(!Calendar::sourceUrl(QString()).isValid());
        // what's shown in settings: the host, never the secret path
        QCOMPARE(Calendar::displayName(u"https://calendar.google.com/calendar/ical/abc%40group/private-SECRET/basic.ics"_s), u"calendar.google.com"_s);
        QCOMPARE(Calendar::displayName(u"/home/user/Work.ics"_s), u"Work.ics"_s);
    }
};

QTEST_GUILESS_MAIN(TestCalendar)
#include "tst_calendar.moc"
