// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QList>
#include <QLocale>
#include <QString>
#include <QTimeZone>
#include <QUrl>

#include <KCalendarCore/Calendar>

#include "calendarsource.h"

namespace Tessera::Calendar
{

// One event occurrence in the window shown on the tile.
struct Occurrence {
    QString summary;
    QString location;
    QDateTime start;
    QDateTime end;      // all-day: the last day (inclusive)
    bool allDay = false;
};

// iCalendar data → a calendar (nullptr on error, with a reason).
KCalendarCore::Calendar::Ptr parse(const QByteArray &ics, QString *error);
// Occurrences that haven't ended yet and start within `days` days, soonest first (events
// already running come first). Recurrences, exceptions and moved occurrences included;
// cancelled events left out.
QList<Occurrence> upcoming(const QList<KCalendarCore::Calendar::Ptr> &calendars, const QDateTime &now, int days, int max);
// The tessera.calendar feed: the next event, then a "Coming up" list.
QByteArray feed(const QList<Occurrence> &occurrences, const QDateTime &now, const QLocale &locale, const QTimeZone &zone);
// A tessera.calendar feed with one message instead of events (no source set up, loading, …).
QByteArray messageFeed(const QString &text);

} // namespace Tessera::Calendar
