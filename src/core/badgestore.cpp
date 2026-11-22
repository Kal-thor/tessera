// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "badgestore.h"

#include <QRegularExpression>

#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

namespace Tessera {

QString BadgeStore::storageIdFromUri(const QString &appUri)
{
    static const QRegularExpression re(u"^application://([A-Za-z0-9_][A-Za-z0-9_.+-]{0,200})$"_s);
    const auto m = re.match(appUri);
    if (!m.hasMatch()) return {};   // no '/': only a lookup key, never a path
    QString id = m.captured(1);
    if (!id.endsWith(u".desktop"_s)) id += u".desktop"_s;
    return id;
}

static bool isNumber(const QVariant &v)
{
    switch (v.typeId()) {
    case QMetaType::Int: case QMetaType::UInt: case QMetaType::LongLong: case QMetaType::ULongLong:
    case QMetaType::Double: case QMetaType::Float: case QMetaType::Short: case QMetaType::UShort:
    case QMetaType::UChar: case QMetaType::Char:
        return true;
    default:
        return false;
    }
}

bool BadgeStore::update(const QString &sender, const QString &appUri, const QVariantMap &properties)
{
    const QString id = storageIdFromUri(appUri);
    if (id.isEmpty()) return false;
    const auto it = m_entries.constFind(id);
    if (it == m_entries.cend() && m_entries.size() >= MaxApps) return false;
    Entry e = it == m_entries.cend() ? Entry{} : *it;
    const Entry before = e;
    e.sender = sender;
    const QVariant count = properties.value(u"count"_s);
    if (isNumber(count)) {
        const double c = count.toDouble();
        e.count = std::isfinite(c) ? int(std::clamp(c, 0.0, double(MaxCount))) : 0;
    }
    const QVariant progress = properties.value(u"progress"_s);
    if (isNumber(progress)) {
        const double p = progress.toDouble();
        e.progress = std::isfinite(p) ? std::clamp(p, 0.0, 1.0) : 0.0;
    }
    auto flag = [&](const char16_t *key, bool *out) {
        const QVariant v = properties.value(QString::fromUtf16(key));
        if (v.typeId() == QMetaType::Bool) *out = v.toBool();
    };
    flag(u"count-visible", &e.countVisible);
    flag(u"progress-visible", &e.progressVisible);
    flag(u"urgent", &e.urgent);
    m_entries.insert(id, e);
    Entry a = before, b = e;
    a.sender.clear();
    b.sender.clear();
    return it == m_entries.cend() ? (e.countVisible || e.progressVisible || e.urgent) : !(a == b);
}

bool BadgeStore::senderGone(const QString &sender)
{
    bool removed = false;
    for (auto it = m_entries.begin(); it != m_entries.end();) {
        if (it->sender == sender) {
            it = m_entries.erase(it);
            removed = true;
        } else {
            ++it;
        }
    }
    return removed;
}

QVariantMap BadgeStore::badgeFor(const QString &storageId) const
{
    const auto it = m_entries.constFind(storageId);
    if (it == m_entries.cend()) return {};
    const bool showCount = it->countVisible && it->count > 0;
    if (!showCount && !it->progressVisible && !it->urgent) return {};
    return {{u"count"_s, it->count}, {u"countVisible"_s, showCount}, {u"progress"_s, it->progress},
            {u"progressVisible"_s, it->progressVisible}, {u"urgent"_s, it->urgent}};
}
}
