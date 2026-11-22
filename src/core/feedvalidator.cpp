// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "feedvalidator.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace Tessera
{

static const QSet<QString> &templates()
{
    static const QSet<QString> t{u"text"_s, u"counter"_s, u"image"_s, u"peek"_s, u"list"_s, u"glance"_s};
    return t;
}

bool isValidFeedId(const QString &id)
{
    static const QRegularExpression re(u"^[A-Za-z0-9._-]{1,128}$"_s);
    return re.match(id).hasMatch() && id != u"."_s && id != u".."_s;
}

QString feedIdForApp(const QString &storageId)
{
    QString id = storageId;
    if (id.endsWith(u".desktop"_s)) id.chop(8);
    return isValidFeedId(id) ? id : QString();
}

// Plain text: control characters become spaces, whitespace collapsed at the ends, capped.
static QString cleanText(const QJsonValue &v, int max)
{
    if (!v.isString()) return {};
    QString s = v.toString();
    for (QChar &c : s) {
        if (c.category() == QChar::Other_Control || c.category() == QChar::Other_Format) c = u' ';
    }
    s = s.trimmed();
    if (s.size() > max) s.truncate(max);
    return s;
}

static int depthOf(const QJsonValue &v, int limit)
{
    if (limit < 0) return 0;
    int d = 0;
    if (v.isArray()) {
        for (const QJsonValue &c : v.toArray()) d = std::max(d, depthOf(c, limit - 1));
        return d + 1;
    }
    if (v.isObject()) {
        const QJsonObject o = v.toObject();
        for (auto it = o.begin(); it != o.end(); ++it) d = std::max(d, depthOf(it.value(), limit - 1));
        return d + 1;
    }
    return 0;
}

static int clampInt(const QJsonValue &v, int lo, int hi, int fallback)
{
    if (!v.isDouble()) return fallback;
    const double d = v.toDouble();
    if (!std::isfinite(d)) return fallback;
    return int(std::clamp(d, double(lo), double(hi)));
}

static QString cleanImage(const QJsonValue &v)
{
    if (!v.isString()) return {};
    const QString p = v.toString();
    if (p.size() > 4096 || !QDir::isAbsolutePath(p) || p.contains(u"/../"_s) || p.endsWith(u"/.."_s)) return {};   // absolute: never a URL
    const QFileInfo fi(p);
    if (!fi.isFile() || fi.size() > MaxFeedImageBytes) return {};
    return QDir::cleanPath(p);
}

QVariantMap FeedFrame::toVariant() const
{
    return {{u"title"_s, title}, {u"count"_s, count}, {u"text"_s, text}, {u"image"_s, image}, {u"icon"_s, icon}};
}

QVariantMap FeedSnapshot::toVariant() const
{
    QVariantList fs;
    for (const FeedFrame &f : frames) fs << f.toVariant();
    return {{u"id"_s, id}, {u"template"_s, templ}, {u"badge"_s, badge}, {u"flipInterval"_s, flipInterval},
            {u"accent"_s, accent}, {u"frames"_s, fs}};
}

bool validateFeed(const QByteArray &json, const QString &expectedId, FeedSnapshot *out, QString *error)
{
    auto fail = [&](const QString &why) {
        if (error) *error = why;
        return false;
    };
    if (json.size() > MaxFeedBytes) return fail(u"larger than 64 KiB"_s);
    QJsonParseError pe;
    const QJsonDocument doc = QJsonDocument::fromJson(json, &pe);
    if (pe.error != QJsonParseError::NoError) return fail(u"parse error: "_s + pe.errorString());
    if (!doc.isObject()) return fail(u"not a JSON object"_s);
    const QJsonObject o = doc.object();
    if (depthOf(o, MaxFeedDepth + 1) > MaxFeedDepth) return fail(u"nested too deep"_s);
    if (o.value(u"format"_s).toString() != u"tessera-feed"_s) return fail(u"format must be \"tessera-feed\""_s);
    if (!o.value(u"version"_s).isDouble() || o.value(u"version"_s).toDouble() != 1) return fail(u"unsupported version (this Tessera reads 1)"_s);
    const QString id = o.value(u"id"_s).toString();
    if (!isValidFeedId(id)) return fail(u"invalid id"_s);
    if (!expectedId.isEmpty() && id != expectedId) return fail(u"id doesn't match \"%1\""_s.arg(expectedId));
    const QString templ = o.value(u"template"_s).toString();
    if (!templates().contains(templ)) return fail(u"unknown template"_s);

    FeedSnapshot s;
    s.id = id;
    s.templ = templ;
    static const QSet<QString> known{u"format"_s, u"version"_s, u"id"_s, u"template"_s, u"ttl"_s, u"badge"_s,
                                     u"frames"_s, u"flipInterval"_s, u"accentOverride"_s};
    for (auto it = o.begin(); it != o.end(); ++it) {
        if (!known.contains(it.key())) s.warnings << u"unknown key \"%1\" dropped"_s.arg(it.key().left(40));
    }
    s.ttl = clampInt(o.value(u"ttl"_s), 60, 7 * 86400, 86400);
    s.flipInterval = clampInt(o.value(u"flipInterval"_s), 5, 300, 8);
    s.badge = o.contains(u"badge"_s) ? clampInt(o.value(u"badge"_s), 0, 999, -1) : -1;
    static const QRegularExpression colour(u"^#[0-9a-fA-F]{6}$"_s);
    const QString accent = o.value(u"accentOverride"_s).toString();
    if (colour.match(accent).hasMatch()) s.accent = accent.toLower();

    if (!o.value(u"frames"_s).isArray()) return fail(u"frames must be an array"_s);
    const QJsonArray frames = o.value(u"frames"_s).toArray();
    static const QSet<QString> frameKeys{u"title"_s, u"count"_s, u"text"_s, u"image"_s, u"icon"_s};
    static const QRegularExpression iconName(u"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$"_s);
    for (const QJsonValue &fv : frames) {
        if (s.frames.size() == MaxFrames) {
            s.warnings << u"more than %1 frames: the rest dropped"_s.arg(MaxFrames);
            break;
        }
        if (!fv.isObject()) continue;
        const QJsonObject fo = fv.toObject();
        for (auto it = fo.begin(); it != fo.end(); ++it) {
            if (!frameKeys.contains(it.key())) s.warnings << u"unknown frame key \"%1\" dropped"_s.arg(it.key().left(40));
        }
        FeedFrame f;
        f.title = cleanText(fo.value(u"title"_s), MaxTitle);
        f.count = fo.contains(u"count"_s) ? clampInt(fo.value(u"count"_s), 0, 99999, -1) : -1;
        for (const QJsonValue &l : fo.value(u"text"_s).toArray()) {
            if (f.text.size() == MaxLines) break;
            const QString line = cleanText(l, MaxText);
            if (!line.isEmpty()) f.text << line;
        }
        f.image = cleanImage(fo.value(u"image"_s));
        if (fo.contains(u"image"_s) && f.image.isEmpty()) s.warnings << u"image dropped (absolute local file up to 2 MiB only)"_s;
        const QString icon = fo.value(u"icon"_s).toString();
        if (iconName.match(icon).hasMatch()) {
            f.icon = icon;
        } else if (fo.contains(u"icon"_s)) {
            s.warnings << u"icon dropped (theme icon names only)"_s;
        }
        if (f.title.isEmpty() && f.count < 0 && f.text.isEmpty() && f.image.isEmpty() && f.icon.isEmpty()) continue;
        s.frames << f;
    }
    if (s.frames.isEmpty()) return fail(u"no usable frame"_s);
    *out = s;
    return true;
}

} // namespace Tessera
