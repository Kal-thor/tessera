// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "pinservice.h"

#include <KLocalizedString>
#include "tilemodel.h"

#include <QDBusConnection>
#include <QDBusError>
#include <QUrl>

using namespace Qt::StringLiterals;

PinService::PinService(QObject *parent)
    : QObject(parent)
{
}

PinService *PinService::instance()
{
    static PinService *s = [] {
        auto *p = new PinService;
        QDBusConnection::sessionBus().registerObject(u"/Tessera"_s, p, QDBusConnection::ExportScriptableSlots);
        return p;
    }();
    return s;
}

void PinService::markActive(TileModel *model)
{
    m_models.removeAll(model);
    m_models.removeAll(nullptr);
    m_models << model;
}

void PinService::forget(TileModel *model)
{
    m_models.removeAll(model);
}

TileModel *PinService::target() const
{
    for (auto it = m_models.crbegin(); it != m_models.crend(); ++it) {
        if (*it) return *it;
    }
    return nullptr;
}

QStringList PinService::Pin(const QStringList &urls)
{
    auto fail = [this](const QString &why) {
        if (calledFromDBus()) sendErrorReply(QDBusError::Failed, why);
        return QStringList();
    };
    TileModel *model = target();
    if (!model) return fail(i18nc("@info", "Open Tessera once first, so it knows which menu to pin to."));
    QList<QUrl> list;
    for (const QString &u : urls.mid(0, 50)) list << QUrl(u);
    const QStringList ids = model->pinDropped({}, list, false);
    if (ids.isEmpty()) return fail(i18nc("@info", "Nothing could be pinned (not an app, file, folder or web address)."));
    return ids;
}

