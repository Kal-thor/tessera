// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "savedlayouts.h"
#include "backup.h"

#include <KLocalizedString>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

#include <algorithm>

using namespace Tessera;
using namespace Qt::StringLiterals;

SavedLayouts::SavedLayouts(QObject *parent)
    : QObject(parent)
{
}

QString SavedLayouts::directory()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/tessera/saved"_s;
}

static bool validId(const QString &id)
{
    static const QRegularExpression re(u"^[A-Za-z0-9_-]{1,64}$"_s);
    return re.match(id).hasMatch();
}

static QString pathOf(const QString &id)
{
    return SavedLayouts::directory() + u'/' + id + u".json"_s;
}

static bool readFile(const QString &path, Backup::Contents *out, QString *error, QString *created = nullptr)
{
    QFile f(path);
    if (f.size() > Backup::MaxBytes) {
        if (error) *error = i18nc("@info", "The file is too large to be a Tessera layout.");
        return false;
    }
    if (!f.open(QIODevice::ReadOnly)) {
        if (error) *error = i18nc("@info", "Couldn't open %1: %2", path, f.errorString());
        return false;
    }
    const QByteArray data = f.read(Backup::MaxBytes + 1);
    if (!Backup::parse(data, out, error)) return false;
    if (created) *created = QJsonDocument::fromJson(data).object().value(u"created").toString().left(40);
    return true;
}

static QString writeFile(const QString &path, const QByteArray &data)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return i18nc("@info", "Couldn't write %1: %2", path, f.errorString());
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);   // it can contain private calendar links
    f.write(data);
    if (!f.commit()) return i18nc("@info", "Couldn't write %1: %2", path, f.errorString());
    return {};
}

static QString cleanName(const QString &name)
{
    return name.simplified();
}

QList<SavedLayouts::Entry> SavedLayouts::entries() const
{
    QList<Entry> out;
    const QFileInfoList files = QDir(directory()).entryInfoList({u"*.json"_s}, QDir::Files, QDir::Name);
    for (const QFileInfo &fi : files) {
        if (out.size() >= MaxLayouts * 2) break;          // a flooded folder can't stall the menu
        const QString id = fi.completeBaseName();
        if (!validId(id)) continue;
        Backup::Contents c;
        QString created;
        if (!readFile(fi.absoluteFilePath(), &c, nullptr, &created) || c.name.isEmpty()) continue;
        out << Entry{id, c.name, created, !c.settings.isEmpty()};
    }
    std::sort(out.begin(), out.end(), [](const Entry &a, const Entry &b) {
        const int r = a.name.compare(b.name, Qt::CaseInsensitive);
        return r != 0 ? r < 0 : a.id < b.id;
    });
    return out;
}

QVariantList SavedLayouts::list() const
{
    QVariantList out;
    for (const Entry &e : entries())
        out << QVariantMap{{u"id"_s, e.id}, {u"name"_s, e.name}, {u"created"_s, e.created}, {u"hasSettings"_s, e.hasSettings}};
    return out;
}

QString SavedLayouts::idForName(const QString &name) const
{
    const QString n = cleanName(name);
    for (const Entry &e : entries())
        if (e.name.compare(n, Qt::CaseInsensitive) == 0) return e.id;
    return {};
}

bool SavedLayouts::exists(const QString &name) const
{
    return !idForName(name).isEmpty();
}

QString SavedLayouts::uniqueName(const QString &name) const
{
    QString n = cleanName(name).left(MaxName - 5);
    if (n.isEmpty()) n = i18nc("@item default name of a saved layout", "Layout");
    if (!exists(n)) return n;
    for (int i = 2; i < MaxLayouts + 2; ++i) {
        const QString candidate = u"%1 (%2)"_s.arg(n).arg(i);
        if (!exists(candidate)) return candidate;
    }
    return n;
}

void SavedLayouts::bump()
{
    ++m_revision;
    Q_EMIT changed();
}

QString SavedLayouts::save(const QString &name, const QString &layoutJson, const QVariantMap &settings)
{
    const QString n = cleanName(name);
    if (n.isEmpty()) return i18nc("@info", "Give the layout a name.");
    if (n.size() > MaxName) return i18nc("@info", "The name is too long.");
    LayoutDocument doc;
    QString layoutError;
    const auto r = LayoutDocument::fromJson(layoutJson.toUtf8(), &doc, &layoutError);
    if (r != LayoutDocument::LoadResult::Ok && r != LayoutDocument::LoadResult::Empty)
        return i18nc("@info", "The layout couldn't be saved: %1", layoutError);
    QString id = idForName(n);
    if (id.isEmpty()) {
        if (entries().size() >= MaxLayouts) return i18nc("@info", "You have %1 saved layouts already. Delete one first.", MaxLayouts);
        id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    }
    const QString error = writeFile(pathOf(id), Backup::serialize(doc, settings, n));
    if (error.isEmpty()) bump();
    return error;
}

QVariantMap SavedLayouts::read(const QString &id) const
{
    auto fail = [](const QString &e) { return QVariantMap{{u"ok"_s, false}, {u"error"_s, e}}; };
    if (!validId(id)) return fail(i18nc("@info", "There's no such saved layout."));
    Backup::Contents c;
    QString error;
    if (!readFile(pathOf(id), &c, &error)) return fail(error);
    return {{u"ok"_s, true}, {u"name"_s, c.name}, {u"layout"_s, QString::fromUtf8(c.layout.toJson())}, {u"settings"_s, c.settings}};
}

QString SavedLayouts::rename(const QString &id, const QString &name)
{
    const QString n = cleanName(name);
    if (n.isEmpty()) return i18nc("@info", "Give the layout a name.");
    if (n.size() > MaxName) return i18nc("@info", "The name is too long.");
    const QString other = idForName(n);
    if (!other.isEmpty() && other != id) return i18nc("@info", "There's already a layout called %1.", n);
    if (!validId(id)) return i18nc("@info", "There's no such saved layout.");
    Backup::Contents c;
    QString error;
    if (!readFile(pathOf(id), &c, &error)) return error;
    error = writeFile(pathOf(id), Backup::serialize(c.layout, c.settings, n));
    if (error.isEmpty()) bump();
    return error;
}

bool SavedLayouts::remove(const QString &id)
{
    if (!validId(id) || !QFile::remove(pathOf(id))) return false;
    bump();
    return true;
}

QString SavedLayouts::exportTo(const QString &id, const QUrl &file) const
{
    if (!file.isLocalFile()) return i18nc("@info", "Layouts can only be exported to a local file.");
    if (!validId(id)) return i18nc("@info", "There's no such saved layout.");
    Backup::Contents c;
    QString error;
    if (!readFile(pathOf(id), &c, &error)) return error;
    return writeFile(file.toLocalFile(), Backup::serialize(c.layout, c.settings, c.name));
}

QVariantMap SavedLayouts::importFrom(const QUrl &file)
{
    auto fail = [](const QString &e) { return QVariantMap{{u"ok"_s, false}, {u"error"_s, e}}; };
    if (!file.isLocalFile()) return fail(i18nc("@info", "Layouts can only be imported from a local file."));
    Backup::Contents c;
    QString error;
    if (!readFile(file.toLocalFile(), &c, &error)) return fail(error);
    if (entries().size() >= MaxLayouts) return fail(i18nc("@info", "You have %1 saved layouts already. Delete one first.", MaxLayouts));
    const QString name = uniqueName(c.name.isEmpty() ? QFileInfo(file.toLocalFile()).completeBaseName() : c.name);
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    error = writeFile(pathOf(id), Backup::serialize(c.layout, c.settings, name));
    if (!error.isEmpty()) return fail(error);
    bump();
    return {{u"ok"_s, true}, {u"id"_s, id}, {u"name"_s, name}};
}
