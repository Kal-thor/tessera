// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "backup.h"

#include <KLocalizedString>

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace Tessera::Backup {

// layoutId names this widget's layout file: it belongs to the widget, not to the backup
static const QStringList kNotCarried{u"layoutId"_s, u"activityLayouts"_s};

static bool validKey(const QString &k)
{
    static const QRegularExpression re(u"^[A-Za-z][A-Za-z0-9_]{0,63}$"_s);
    return re.match(k).hasMatch() && !kNotCarried.contains(k);
}

static bool cleanValue(const QVariant &v, QVariant *out)
{
    switch (v.typeId()) {
    case QMetaType::Bool:
        *out = v.toBool();
        return true;
    case QMetaType::Int:
    case QMetaType::LongLong:
    case QMetaType::UInt:
    case QMetaType::ULongLong:
    case QMetaType::Double: {
        const double d = v.toDouble();
        if (!std::isfinite(d)) return false;
        *out = d == std::floor(d) && std::abs(d) < 1e9 ? QVariant(qlonglong(d)) : QVariant(d);
        return true;
    }
    case QMetaType::QString:
        if (v.toString().size() > MaxString) return false;
        *out = v.toString();
        return true;
    case QMetaType::QStringList:
    case QMetaType::QVariantList: {
        const QVariantList list = v.toList();
        if (list.size() > MaxListItems) return false;
        QStringList strings;
        for (const QVariant &item : list) {
            if (item.typeId() != QMetaType::QString || item.toString().size() > MaxString) return false;
            strings << item.toString();
        }
        *out = strings;
        return true;
    }
    default:
        return false;
    }
}

QVariantMap cleanSettings(const QVariantMap &settings)
{
    QVariantMap out;
    for (auto it = settings.cbegin(); it != settings.cend() && out.size() < MaxSettings; ++it) {
        QVariant v;
        if (validKey(it.key()) && cleanValue(it.value(), &v)) out.insert(it.key(), v);
    }
    return out;
}

QByteArray serialize(const LayoutDocument &layout, const QVariantMap &settings, const QString &name)
{
    QJsonObject o;
    o.insert(u"format"_s, u"tessera-backup"_s);
    if (!name.trimmed().isEmpty()) o.insert(u"name"_s, name.trimmed().left(MaxName));
    o.insert(u"version"_s, Version);
    o.insert(u"created"_s, QDateTime::currentDateTimeUtc().toString(Qt::ISODate));
    o.insert(u"layout"_s, QJsonDocument::fromJson(layout.toJson()).object());
    o.insert(u"settings"_s, QJsonObject::fromVariantMap(cleanSettings(settings)));
    return QJsonDocument(o).toJson(QJsonDocument::Indented);
}

bool parse(const QByteArray &data, Contents *out, QString *error)
{
    auto fail = [&](const QString &e) { if (error) *error = e; return false; };
    if (data.size() > MaxBytes) return fail(i18nc("@info", "The file is too large to be a Tessera backup."));
    QJsonParseError pe;
    const QJsonDocument doc = QJsonDocument::fromJson(data, &pe);
    if (pe.error != QJsonParseError::NoError || !doc.isObject()) return fail(i18nc("@info", "The file isn't a Tessera backup (not valid JSON)."));
    const QJsonObject o = doc.object();
    if (o.value(u"format").toString() != u"tessera-backup") return fail(i18nc("@info", "The file isn't a Tessera backup."));
    const int version = o.value(u"version").toInt(0);
    if (version < 1) return fail(i18nc("@info", "The file isn't a Tessera backup (no version)."));
    if (version > Version) return fail(i18nc("@info", "This backup was made by a newer version of Tessera."));
    if (!o.value(u"layout").isObject()) return fail(i18nc("@info", "The backup has no layout."));
    LayoutDocument layout;
    QString layoutError;
    const auto r = LayoutDocument::fromJson(QJsonDocument(o.value(u"layout").toObject()).toJson(QJsonDocument::Compact), &layout, &layoutError);
    if (r == LayoutDocument::LoadResult::NewerVersion) return fail(i18nc("@info", "The layout in this backup was made by a newer version of Tessera."));
    if (r != LayoutDocument::LoadResult::Ok && r != LayoutDocument::LoadResult::Empty)
        return fail(i18nc("@info %1 what is wrong (technical)", "The layout in this backup is damaged: %1", layoutError));
    if (out) {
        out->layout = layout;
        out->settings = o.value(u"settings").isObject() ? cleanSettings(o.value(u"settings").toObject().toVariantMap()) : QVariantMap();
        // a name is only ever shown: plain text, one line, bounded
        out->name = o.value(u"name").toString().simplified().left(MaxName);
    }
    return true;
}
}
