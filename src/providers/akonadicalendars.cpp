// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "akonadicalendars.h"

#include <Akonadi/Collection>
#include <Akonadi/EntityTreeModel>
#include <Akonadi/ETMCalendar>
#include <Akonadi/ServerManager>
#include <KCalendarCore/Event>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(lcAkonadi, "tessera.providers.akonadi", QtInfoMsg)

namespace Tessera
{

AkonadiCalendars::AkonadiCalendars(QObject *parent)
    : QObject(parent)
{
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(500);   // a sync brings many items one by one
    connect(&m_debounce, &QTimer::timeout, this, &AkonadiCalendars::changed);
    m_startTimeout.setSingleShot(true);
    m_startTimeout.setInterval(60 * 1000);
    connect(&m_startTimeout, &QTimer::timeout, this, [this] {
        if (!Akonadi::ServerManager::isRunning()) setState(State::Failed);
    });
}

AkonadiCalendars::~AkonadiCalendars() = default;

void AkonadiCalendars::start()
{
    if (m_state != State::Off && m_state != State::Failed) return;
    setState(State::Starting);
    // Akonadi's ServerManager is only touched here, never at start-up: creating it registers a
    // D-Bus name of its own, which stopped tessera-providers from taking its name (it quit).
    // Connected once (a lambda can't be a unique connection).
    if (!m_watching) {
        m_watching = true;
        connect(Akonadi::ServerManager::self(), &Akonadi::ServerManager::stateChanged, this, [this](Akonadi::ServerManager::State s) {
            if (m_state == State::Off) return;
            if (s == Akonadi::ServerManager::Running && !m_cal) createCalendar();
            else if (s == Akonadi::ServerManager::Broken) setState(State::Failed);
        });
    }
    if (Akonadi::ServerManager::isRunning()) {
        createCalendar();
    } else {
        qCInfo(lcAkonadi) << "starting Akonadi";
        Akonadi::ServerManager::start();
        m_startTimeout.start();
    }
}

void AkonadiCalendars::stop()
{
    m_cal.reset();
    m_startTimeout.stop();
    setState(State::Off);   // Akonadi itself keeps running: other apps may use it
}

void AkonadiCalendars::createCalendar()
{
    m_startTimeout.stop();
    m_cal.reset(new Akonadi::ETMCalendar(QStringList{KCalendarCore::Event::eventMimeType()}));
    m_cal->setCollectionFilteringEnabled(false);   // every calendar, not a chosen subset
    connect(m_cal.data(), &Akonadi::ETMCalendar::calendarChanged, this, [this] { m_debounce.start(); });
    // which calendars exist: known once the collection tree has been fetched
    auto update = [this] {
        if (!m_cal) return;
        int calendars = 0;
        QAbstractItemModel *model = m_cal->entityTreeModel();
        std::function<void(const QModelIndex &)> walk = [&](const QModelIndex &parent) {
            for (int r = 0; r < model->rowCount(parent); ++r) {
                const QModelIndex i = model->index(r, 0, parent);
                const auto c = i.data(Akonadi::EntityTreeModel::CollectionRole).value<Akonadi::Collection>();
                if (c.isValid() && c.contentMimeTypes().contains(KCalendarCore::Event::eventMimeType())) ++calendars;
                walk(i);
            }
        };
        walk({});
        setState(calendars ? State::Ready : State::NoCalendars);
        m_debounce.start();
    };
    connect(m_cal->entityTreeModel(), &Akonadi::EntityTreeModel::collectionTreeFetched, this, update);
    connect(m_cal.data(), &Akonadi::ETMCalendar::collectionsAdded, this, update);
    connect(m_cal.data(), &Akonadi::ETMCalendar::collectionsRemoved, this, update);
}

KCalendarCore::Calendar::Ptr AkonadiCalendars::calendar() const
{
    return m_cal;
}

void AkonadiCalendars::setState(State s)
{
    if (s == m_state) return;
    m_state = s;
    m_debounce.start();
}

} // namespace Tessera
