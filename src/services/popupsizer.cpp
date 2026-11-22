// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "popupsizer.h"

#include <QPointer>
#include <QQuickWindow>
#include <cmath>

PopupSizer::PopupSizer(QObject *parent)
    : QObject(parent)
{
    m_settle.setSingleShot(true);
    m_keepWidth.setSingleShot(true);
    m_keepWidth.setInterval(150);
    connect(&m_settle, &QTimer::timeout, this, &PopupSizer::snapNow);
    connect(this, &PopupSizer::specChanged, this, [this] {
        m_settle.setInterval(m_settleMs);
        // queued: the unit and the scale change together when the tile size changes, in
        // either order; the units must be read before both
        QMetaObject::invokeMethod(this, &PopupSizer::updateUnits, Qt::QueuedConnection);
    });
    m_settle.setInterval(m_settleMs);
    m_chromeHold.setSingleShot(true);
    m_chromeHold.setInterval(40);
    connect(&m_chromeHold, &QTimer::timeout, this, &PopupSizer::applyHeldUnits);
}

void PopupSizer::setItem(QQuickItem *item)
{
    if (m_item == item) {
        return;
    }
    if (m_item) {
        disconnect(m_item, nullptr, this, nullptr);
    }
    m_item = item;
    if (m_item) {
        connect(m_item, &QQuickItem::widthChanged, this, &PopupSizer::onWidthChanged);
        connect(m_item, &QQuickItem::visibleChanged, this, &PopupSizer::onWidthChanged);
    }
    Q_EMIT itemChanged();
    updateUnits();
}

#define SETTER(Name, field, Type)                                                                                                                              \
    void PopupSizer::Name(Type v)                                                                                                                              \
    {                                                                                                                                                          \
        if (m_spec.field == v)                                                                                                                                 \
            return;                                                                                                                                            \
        m_spec.field = v;                                                                                                                                      \
        Q_EMIT specChanged();                                                                                                                                  \
    }
SETTER(setUnit, unit, qreal)
SETTER(setGap, gap, qreal)
SETTER(setMinUnits, minUnits, int)
SETTER(setMaxUnits, maxUnits, int)
#undef SETTER

// The chrome (rail, list) changes: the menu grows or shrinks with it and keeps its tile columns.
void PopupSizer::setChrome(qreal v)
{
    if (qFuzzyCompare(m_spec.chrome, v)) {
        return;
    }
    if (m_keepWidth.isActive() && !m_chromeHold.isActive() && m_heldUnits < 0 && m_measured && m_item
        && m_item->isVisible() && m_item->width() > 0 && m_item->window()) {
        // counted once the other settings that change with it (the most units) have followed:
        // as many units as the present width holds with the new chrome
        m_keepContentWidth = m_item->width();
        m_holdExtra = m_item->window()->width() - m_item->width();
        m_heldUnits = m_units;            // (nothing recounted meanwhile)
        m_chromeBefore = m_spec.chrome;   // the maximum width stays the larger one until then
        m_spec.chrome = v;
        Q_EMIT specChanged();
        QMetaObject::invokeMethod(this, &PopupSizer::applyHeldUnits, Qt::QueuedConnection);
        return;
    }
    if (m_chromeHold.isActive() || (m_heldUnits < 0 && m_measured && m_item && m_item->isVisible() && m_item->width() > 0)) {
        if (m_heldUnits < 0) {
            m_heldUnits = m_units;
            // measured now: once the chrome changes the item can be clamped to its new
            // maximum width before the window follows
            if (QQuickWindow *win = m_item->window()) m_holdExtra = win->width() - m_item->width();
            m_chromeBefore = m_spec.chrome;
        }
        m_settle.stop();
        m_chromeHold.start();    // (re)started: one resize after the last change
    } else if (m_measured && m_chromeBeforeShow < 0 && !(m_item && m_item->isVisible())) {
        // hidden (e.g. a setting changed while the menu was closed): keep the tile columns
        // when it's shown again
        m_chromeBeforeShow = m_spec.chrome;
    }
    m_spec.chrome = v;
    Q_EMIT specChanged();
}

void PopupSizer::setScale(qreal v)
{
    if (!(v > 0)) {
        return;
    }
    if (!m_scaleSet) {
        m_scaleSet = true;
        if (!qFuzzyCompare(m_scale, v)) {
            m_scale = v;
            Q_EMIT scaleChanged();
        }
        return;
    }
    if (qFuzzyCompare(m_scale, v)) {
        return;
    }
    if (!m_measured && m_scaleBeforeLayout <= 0) {
        m_scaleBeforeLayout = m_scale;      // its saved width belongs to this scale
    }
    if (m_heldUnits < 0 && m_measured) {   // nothing to keep before the popup was ever laid out
        m_heldUnits = m_units;
        QMetaObject::invokeMethod(this, &PopupSizer::applyHeldUnits, Qt::QueuedConnection);
    }
    m_scale = v;
    Q_EMIT scaleChanged();
}

void PopupSizer::applyHeldUnits()
{
    int held = m_heldUnits;
    if (m_keepContentWidth > 0) {
        if (held >= 0) held = m_spec.unitsFor(m_keepContentWidth);
        m_keepContentWidth = -1;
    }
    m_heldUnits = -1;
    const bool chromeHold = m_chromeBefore >= 0;
    if (held < 0 || !m_item) {
        if (chromeHold) { m_chromeBefore = -1; Q_EMIT specChanged(); }
        return;
    }
    if (QQuickWindow *win = m_item->window()) {
        const qreal extra = m_holdExtra >= 0 ? m_holdExtra : win->width() - m_item->width();
        m_holdExtra = -1;
        const int target = int(std::lround(m_spec.widthFor(held) + extra));
        if (target != win->width()) {
            win->resize(target, win->height());
        }
    }
    if (m_units != held) {
        m_units = held;
        Q_EMIT unitsChanged();
    }
    if (chromeHold) {
        m_chromeBefore = -1;
        Q_EMIT specChanged();     // the maximum width is the new one from now on
    }
    Q_EMIT rescaled();
}

void PopupSizer::updateUnits()
{
    if (!m_item || m_heldUnits >= 0 || !(m_item->width() > 0)) {
        return;
    }
    if (m_chromeBeforeShow >= 0) {
        if (!m_item->isVisible()) return;   // counted when shown, against the old chrome
        Tessera::SnapSpec old = m_spec;
        old.chrome = m_chromeBeforeShow;
        m_chromeBeforeShow = -1;
        const int held = old.unitsFor(m_item->width());
        if (held != m_spec.unitsFor(m_item->width())) {
            m_heldUnits = held;
            QMetaObject::invokeMethod(this, &PopupSizer::applyHeldUnits, Qt::QueuedConnection);
            return;
        }
    }
    m_measured = true;
    if (m_scaleBeforeLayout > 0) {
        // first layout after a tile-size change: the width was saved at the old scale,
        // so count the units with the old unit size and resize to keep them
        Tessera::SnapSpec old = m_spec;
        old.unit = m_spec.unit * m_scaleBeforeLayout / m_scale;
        const bool changed = !qFuzzyCompare(m_scaleBeforeLayout, m_scale);
        m_scaleBeforeLayout = 0;
        if (changed) {
            m_heldUnits = old.unitsFor(m_item->width());
            QMetaObject::invokeMethod(this, &PopupSizer::applyHeldUnits, Qt::QueuedConnection);
            return;
        }
    }
    const int u = m_spec.unitsFor(m_item->width());
    if (u != m_units) {
        m_units = u;
        Q_EMIT unitsChanged();
    }
}

void PopupSizer::onWidthChanged()
{
    updateUnits();
    if (m_heldUnits >= 0) {
        return;
    }
    if (m_enabled && m_item && m_item->isVisible() && m_item->window() && m_item->window()->isVisible()) {
        m_settle.start();
    }
}

void PopupSizer::snapNow()
{
    if (!m_enabled || !m_item || !m_item->window()) {
        return;
    }
    QQuickWindow *win = m_item->window();
    const qreal current = m_item->width();
    const qreal target = m_spec.snap(current);
    const int delta = int(std::lround(target - current));
    if (delta == 0) {
        return;
    }
    // Only the content width is ours; the window adds the popup frame padding.
    win->resize(win->width() + delta, win->height());
    Q_EMIT snapped(current, target);
}
