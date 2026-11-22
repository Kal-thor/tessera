// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "placessource.h"

#include <KFilePlacesModel>
#include <KIO/OpenUrlJob>
#include <KNotificationJobUiDelegate>
#include <QFileInfo>
#include <QMimeDatabase>

using namespace Qt::StringLiterals;

PlacesSource::PlacesSource(QObject *parent)
    : QObject(parent)
    , m_model(new KFilePlacesModel(this))
{
    connect(m_model, &QAbstractItemModel::modelReset, this, &PlacesSource::rebuild);
    connect(m_model, &QAbstractItemModel::layoutChanged, this, &PlacesSource::rebuild);
    connect(m_model, &QAbstractItemModel::rowsInserted, this, &PlacesSource::rebuild);
    connect(m_model, &QAbstractItemModel::rowsRemoved, this, &PlacesSource::rebuild);
    connect(m_model, &QAbstractItemModel::rowsMoved, this, &PlacesSource::rebuild);
    connect(m_model, &QAbstractItemModel::dataChanged, this, &PlacesSource::rebuild);
    connect(m_model, &KFilePlacesModel::setupDone, this, [this](const QModelIndex &index, bool ok) {
        if (ok && index == m_pendingOpen) {
            openUrl(m_model->url(index));
        }
        m_pendingOpen = QPersistentModelIndex();
    });
    rebuild();
}

PlacesSource::~PlacesSource() = default;

void PlacesSource::rebuild()
{
    m_entries.clear();
    m_places.clear();
    m_network.clear();
    m_devices.clear();
    for (int r = 0; r < m_model->rowCount(); ++r) {
        const QModelIndex i = m_model->index(r, 0);
        if (m_model->isHidden(i) || m_model->isGroupHidden(i)) {
            continue;
        }
        QString group;
        switch (m_model->groupType(i)) {
        case KFilePlacesModel::PlacesType: group = u"places"_s; break;
        case KFilePlacesModel::RemoteType: group = u"network"_s; break;
        case KFilePlacesModel::DevicesType:
        case KFilePlacesModel::RemovableDevicesType: group = u"devices"_s; break;
        default: continue;   // recently saved, search for, tags: not shown here
        }
        const int id = int(m_entries.size());
        m_entries << QPersistentModelIndex(i);
        const QString icon = m_model->data(i, KFilePlacesModel::IconNameRole).toString();
        const QVariantMap m{
            {u"id"_s, id},
            {u"name"_s, m_model->text(i)},
            {u"iconName"_s, icon.isEmpty() ? u"folder"_s : icon},
            {u"url"_s, m_model->url(i).toString()},
            {u"group"_s, group},
            {u"setupNeeded"_s, m_model->setupNeeded(i)},
            {u"canEject"_s, m_model->isDevice(i) && (m_model->isTeardownAllowed(i) || m_model->isEjectAllowed(i))
                                && !m_model->data(i, KFilePlacesModel::FixedDeviceRole).toBool()},
        };
        (group == u"places" ? m_places : group == u"network" ? m_network : m_devices) << m;
    }
    Q_EMIT changed();
}

bool PlacesSource::open(int id)
{
    if (id < 0 || id >= m_entries.size() || !m_entries[id].isValid()) {
        return false;
    }
    const QModelIndex i = m_entries[id];
    if (m_model->setupNeeded(i)) {
        m_pendingOpen = i;
        m_model->requestSetup(i);   // opens on setupDone
        return true;
    }
    openUrl(m_model->url(i));
    return true;
}

bool PlacesSource::eject(int id)
{
    if (id < 0 || id >= m_entries.size() || !m_entries[id].isValid()) {
        return false;
    }
    const QModelIndex i = m_entries[id];
    if (m_model->isEjectAllowed(i)) {
        m_model->requestEject(i);
    } else if (m_model->isTeardownAllowed(i)) {
        m_model->requestTeardown(i);
    } else {
        return false;
    }
    return true;
}

void PlacesSource::openUrl(const QUrl &url)
{
    if (!url.isValid()) {
        return;
    }
    auto *job = new KIO::OpenUrlJob(url);
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled));
    job->start();
    Q_EMIT openRequested(url);
}

QVariantMap PlacesSource::describe(const QString &text) const
{
    const QUrl url(text);
    const QUrl norm = url.adjusted(QUrl::StripTrailingSlash);
    for (const QPersistentModelIndex &i : m_entries) {
        if (i.isValid() && m_model->url(i).adjusted(QUrl::StripTrailingSlash) == norm) {
            return {{u"name"_s, m_model->text(i)},
                    {u"iconName"_s, m_model->data(i, KFilePlacesModel::IconNameRole).toString()},
                    {u"exists"_s, true}};
        }
    }
    if (url.isLocalFile()) {
        const QFileInfo fi(url.toLocalFile());
        const QString icon = fi.isDir() ? u"folder"_s : QMimeDatabase().mimeTypeForFile(fi).iconName();
        return {{u"name"_s, fi.fileName().isEmpty() ? fi.absoluteFilePath() : fi.fileName()},
                {u"iconName"_s, icon},
                {u"exists"_s, fi.exists()}};
    }
    const QString name = url.fileName().isEmpty() ? url.host() + url.path() : url.fileName();
    return {{u"name"_s, name.isEmpty() ? url.toDisplayString() : name}, {u"iconName"_s, u"folder-network"_s}, {u"exists"_s, true}};
}

QStringList PlacesSource::sanitizeFavorites(const QStringList &urls)
{
    static const QStringList blocked{u"javascript"_s, u"data"_s, u"about"_s};
    QStringList out;
    for (const QString &s : urls) {
        if (out.size() >= 50) {
            break;
        }
        if (s.isEmpty() || s.size() > 2048 || out.contains(s)) {
            continue;
        }
        const QUrl u(s, QUrl::StrictMode);
        if (!u.isValid() || u.scheme().isEmpty() || blocked.contains(u.scheme().toLower())) {
            continue;
        }
        out << s;
    }
    return out;
}

void PlacesSource::addTestPlace(const QString &name, const QUrl &url)
{
    m_model->addPlace(name, url, u"folder-network"_s);
}

void PlacesSource::removeTestPlace(const QUrl &url)
{
    for (int r = 0; r < m_model->rowCount(); ++r) {
        if (m_model->url(m_model->index(r, 0)) == url) {
            m_model->removePlace(m_model->index(r, 0));
            return;
        }
    }
}
