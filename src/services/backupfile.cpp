// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "backupfile.h"
#include "backup.h"

#include <KLocalizedString>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QStandardPaths>

using namespace Tessera;
using namespace Qt::StringLiterals;

BackupFile::BackupFile(QObject *parent)
    : QObject(parent)
{
}

static LayoutDocument layoutFrom(const QString &json)
{
    LayoutDocument d;
    LayoutDocument::fromJson(json.toUtf8(), &d);
    return d;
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

QString BackupFile::write(const QUrl &file, const QString &layoutJson, const QVariantMap &settings)
{
    if (!file.isLocalFile()) return i18nc("@info", "Backups can only be saved to a local file.");
    return writeFile(file.toLocalFile(), Backup::serialize(layoutFrom(layoutJson), settings));
}

QVariantMap BackupFile::read(const QUrl &file) const
{
    auto fail = [](const QString &e) { return QVariantMap{{u"ok"_s, false}, {u"error"_s, e}}; };
    if (!file.isLocalFile()) return fail(i18nc("@info", "Backups can only be read from a local file."));
    QFile f(file.toLocalFile());
    if (f.size() > Backup::MaxBytes) return fail(i18nc("@info", "The file is too large to be a Tessera backup."));
    if (!f.open(QIODevice::ReadOnly)) return fail(i18nc("@info", "Couldn't open %1: %2", f.fileName(), f.errorString()));
    Backup::Contents c;
    QString error;
    if (!Backup::parse(f.read(Backup::MaxBytes + 1), &c, &error)) return fail(error);
    return {{u"ok"_s, true}, {u"layout"_s, QString::fromUtf8(c.layout.toJson())}, {u"settings"_s, c.settings}};
}

QUrl BackupFile::suggestedUrl() const
{
    return QUrl::fromLocalFile(QDir::homePath() + u"/tessera-backup-"_s + QDate::currentDate().toString(Qt::ISODate) + u".json"_s);
}

QString BackupFile::safetyDirectory()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/tessera/backups"_s;
}

QString BackupFile::writeSafetyCopy(const QString &layoutJson, const QVariantMap &settings)
{
    const QString dir = safetyDirectory();
    const QString path = dir + u"/before-change-"_s + QDateTime::currentDateTime().toString(u"yyyyMMdd-HHmmss-zzz"_s) + u".json"_s;
    const QString error = writeFile(path, Backup::serialize(layoutFrom(layoutJson), settings));
    if (!error.isEmpty()) return error;
    QStringList old = QDir(dir).entryList({u"before-change-*.json"_s}, QDir::Files, QDir::Name);
    while (old.size() > 10) QFile::remove(dir + u'/' + old.takeFirst());
    return {};
}
