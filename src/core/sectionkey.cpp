// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "sectionkey.h"

#include <QMutex>
#include <memory>
#include <unicode/translit.h>
#include <unicode/unistr.h>

namespace Tessera
{
namespace
{
QString transliterateFirst(const QString &s)
{
    static QMutex mutex;
    static std::unique_ptr<icu::Transliterator> tr;
    static bool tried = false;
    QMutexLocker lock(&mutex);
    if (!tried) {
        tried = true;
        UErrorCode status = U_ZERO_ERROR;
        tr.reset(icu::Transliterator::createInstance("Any-Latin; Latin-ASCII; Upper", UTRANS_FORWARD, status));
        if (U_FAILURE(status)) {
            tr.reset();
        }
    }
    if (!tr) {
        return s;
    }
    icu::UnicodeString u(reinterpret_cast<const UChar *>(s.utf16()), s.size());
    tr->transliterate(u);
    return QString(reinterpret_cast<const QChar *>(u.getBuffer()), u.length());
}
}

QString sectionKey(const QString &name)
{
    const QString trimmed = name.trimmed();
    if (trimmed.isEmpty()) {
        return QStringLiteral("&");
    }
    // Use the first grapheme-ish unit (handles surrogate pairs).
    const int len = trimmed.at(0).isHighSurrogate() && trimmed.size() > 1 ? 2 : 1;
    QString first = trimmed.left(len);
    QChar c = first.at(0);
    if (c.isDigit()) {
        return QStringLiteral("#");
    }
    if (c.unicode() < 128) {
        return c.isLetter() ? QString(c.toUpper()) : QStringLiteral("&");
    }
    const QString t = transliterateFirst(first);
    for (const QChar ch : t) {
        if (ch.unicode() < 128 && ch.isLetter()) {
            return QString(ch.toUpper());
        }
        if (ch.isDigit()) {
            return QStringLiteral("#");
        }
    }
    return QStringLiteral("&");
}
}
