// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QObject>
#include <QTimer>

#include <KCalendarCore/Calendar>

namespace Akonadi
{
class ETMCalendar;
}

namespace Tessera
{

// The calendars set up in KDE's apps (Merkuro, KOrganizer, System Settings), through Akonadi.
// Only in tessera-providers. Akonadi::ETMCalendar is a KCalendarCore::Calendar, so the tile's
// own code (recurrences, wording) is used unchanged. Every calendar is included.
class AkonadiCalendars : public QObject
{
    Q_OBJECT
public:
    enum class State {
        Off,            // not started
        Starting,       // Akonadi starting, or calendars still loading
        NoCalendars,    // Akonadi runs but has no calendar set up
        Ready,
        Failed          // Akonadi couldn't start
    };
    explicit AkonadiCalendars(QObject *parent = nullptr);
    ~AkonadiCalendars() override;
    void start();
    void stop();
    State state() const { return m_state; }
    KCalendarCore::Calendar::Ptr calendar() const;
Q_SIGNALS:
    void changed();      // events or state changed (debounced)
private:
    void createCalendar();
    void setState(State s);
    QSharedPointer<Akonadi::ETMCalendar> m_cal;
    State m_state = State::Off;
    bool m_watching = false;
    QTimer m_debounce;
    QTimer m_startTimeout;
};

} // namespace Tessera
