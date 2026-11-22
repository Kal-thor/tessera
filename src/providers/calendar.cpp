// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "calendar.h"

#include <KLocalizedString>

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#include <KCalendarCore/Event>
#include <KCalendarCore/Exceptions>
#include <KCalendarCore/ICalFormat>
#include <KCalendarCore/MemoryCalendar>
#include <KCalendarCore/OccurrenceIterator>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace Tessera::Calendar
{


KCalendarCore::Calendar::Ptr parse(const QByteArray &ics, QString *error)
{
    auto fail = [&](const QString &why) {
        if (error) *error = why;
        return KCalendarCore::Calendar::Ptr();
    };
    if (ics.trimmed().isEmpty()) return fail(u"empty"_s);
    if (!ics.trimmed().startsWith("BEGIN:VCALENDAR")) return fail(u"not an iCalendar file"_s);
    KCalendarCore::MemoryCalendar::Ptr cal(new KCalendarCore::MemoryCalendar(QTimeZone::UTC));
    KCalendarCore::ICalFormat format;
    if (!format.fromRawString(cal, ics)) {
        const auto *e = format.exception();
        return fail(e ? u"couldn't read the calendar (error %1)"_s.arg(int(e->code())) : u"couldn't read the calendar"_s);
    }
    return cal;
}

QList<Occurrence> upcoming(const QList<KCalendarCore::Calendar::Ptr> &calendars, const QDateTime &now, int days, int max)
{
    QList<Occurrence> out;
    // look back a week too, so events that started earlier and still run are found
    const QDateTime from = now.addDays(-7);
    // through the end of the last day ("the next 7 days" from Monday includes next Monday)
    const QDateTime to = QDateTime(now.date().addDays(days + 1), QTime(0, 0), now.timeZone());
    for (const auto &cal : calendars) {
        if (!cal) continue;
        KCalendarCore::OccurrenceIterator it(*cal, from, to);
        while (it.hasNext()) {
            it.next();
            const KCalendarCore::Incidence::Ptr inc = it.incidence();
            if (!inc || inc->type() != KCalendarCore::IncidenceBase::TypeEvent) continue;
            if (inc->status() == KCalendarCore::Incidence::StatusCanceled) continue;
            Occurrence o;
            o.summary = inc->summary().simplified();
            o.location = inc->location().simplified();
            o.allDay = inc->allDay();
            o.start = it.occurrenceStartDate();
            o.end = it.occurrenceEndDate();
            if (!o.end.isValid() || o.end < o.start) o.end = o.start;
            if (o.allDay) {
                // dates, in the viewer's zone; the end is the last day (inclusive)
                o.start = QDateTime(o.start.date(), QTime(0, 0), now.timeZone());
                o.end = QDateTime(o.end.date(), QTime(0, 0), now.timeZone());
                if (o.end.date() < now.date()) continue;
            } else {
                const bool instant = o.end == o.start;
                if (instant ? o.start < now : o.end <= now) continue;
            }
            if (o.start > to) continue;
            out << o;
        }
    }
    std::stable_sort(out.begin(), out.end(), [](const Occurrence &a, const Occurrence &b) {
        if (a.start != b.start) return a.start < b.start;
        return a.allDay && !b.allDay;   // all-day first on the same day
    });
    if (out.size() > max) out.resize(max);
    return out;
}

static QString dayWord(const QDate &d, const QDate &today, const QLocale &l, QLocale::FormatType f)
{
    if (d == today) return i18n("Today");
    if (d == today.addDays(1)) return i18n("Tomorrow");
    return l.dayName(d.dayOfWeek(), f);
}

static QString when(const Occurrence &o, const QDateTime &now, const QLocale &l, const QTimeZone &zone)
{
    const QDate today = now.toTimeZone(zone).date();
    if (o.allDay) {
        if (o.start.date() <= today && o.end.date() > today) {
            //: an all-day event running over several days: "Until Tuesday"
            return i18n("Until %1", l.dayName(o.end.date().dayOfWeek(), QLocale::LongFormat));
        }
        //: e.g. "Today, all day"
        return i18n("%1, all day", dayWord(o.start.date(), today, l, QLocale::LongFormat));
    }
    const QDateTime s = o.start.toTimeZone(zone);
    const QDateTime e = o.end.toTimeZone(zone);
    const QString st = l.toString(s.time(), QLocale::ShortFormat);
    const QString et = l.toString(e.time(), QLocale::ShortFormat);
    if (o.start <= now && now < o.end) {
        //: an event happening now
        return i18n("Now, until %1", et);
    }
    const QString day = dayWord(s.date(), today, l, QLocale::LongFormat);
    if (o.end == o.start) return i18n("%1, %2", day, st);
    //: day, start – end
    return i18n("%1, %2 – %3", day, st, et);
}

QByteArray feed(const QList<Occurrence> &os, const QDateTime &now, const QLocale &l, const QTimeZone &zone)
{
    QJsonArray frames;
    const QString icon = u"view-calendar"_s;
    if (os.isEmpty()) {
        frames << QJsonObject{{u"title"_s, i18n("Calendar")}, {u"icon"_s, icon}, {u"text"_s, QJsonArray{i18n("No events in the next 7 days")}}};
    } else {
        const Occurrence &next = os.first();
        QJsonArray lines{when(next, now, l, zone)};
        if (!next.location.isEmpty()) lines << next.location;
        frames << QJsonObject{{u"title"_s, next.summary.isEmpty() ? i18n("(No title)") : next.summary}, {u"icon"_s, icon}, {u"text"_s, lines}};
        if (os.size() > 1) {
            const QDate today = now.toTimeZone(zone).date();
            QJsonArray list;
            for (const Occurrence &o : os) {
                if (list.size() == 5) break;
                const QDateTime s = o.start.toTimeZone(zone);
                QString head = dayWord(o.allDay ? o.start.date() : s.date(), today, l, QLocale::ShortFormat);
                if (o.allDay && o.start.date() < today) head = i18n("Today");
                if (!o.allDay) head += u' ' + l.toString(s.time(), QLocale::ShortFormat);
                list << QString(head + u"  "_s + (o.summary.isEmpty() ? i18n("(No title)") : o.summary));
            }
            frames << QJsonObject{{u"title"_s, i18n("Coming up")}, {u"icon"_s, icon}, {u"text"_s, list}};
        }
    }
    return QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, u"tessera.calendar"_s},
                                     {u"template"_s, u"text"_s}, {u"ttl"_s, 2 * 3600}, {u"flipInterval"_s, 10}, {u"frames"_s, frames}})
        .toJson(QJsonDocument::Compact);
}

QByteArray messageFeed(const QString &text)
{
    const QJsonObject frame{{u"title"_s, i18n("Calendar")}, {u"icon"_s, u"view-calendar"_s}, {u"text"_s, QJsonArray{text.left(300)}}};
    return QJsonDocument(QJsonObject{{u"format"_s, u"tessera-feed"_s}, {u"version"_s, 1}, {u"id"_s, u"tessera.calendar"_s},
                                     {u"template"_s, u"text"_s}, {u"ttl"_s, 3600}, {u"frames"_s, QJsonArray{frame}}})
        .toJson(QJsonDocument::Compact);
}

} // namespace Tessera::Calendar
