// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "popupframe.h"

#include <QQuickWindow>
#include <QTimer>
#include <QtMath>

#include <KWindowEffects>
#include <Plasma/Theme>

using namespace Qt::StringLiterals;

static constexpr const char *HintsProperty = "backgroundHints";
static constexpr const char *MarginProperty = "margin";

namespace {
QList<QPointer<PopupFrame>> &frames()
{
    static QList<QPointer<PopupFrame>> list;
    return list;
}
}

PopupFrame::PopupFrame(QObject *parent)
    : QObject(parent)
{
    frames() << this;
}

PopupFrame::~PopupFrame()
{
    if (m_window) {
        restore(m_window);
        restoreMargin(m_window);
    }
}

void PopupFrame::setFloating(bool floating)
{
    if (floating == m_floating) return;
    m_floating = floating;
    Q_EMIT changed();
    applyMargin();
}

void PopupFrame::setGap(int gap)
{
    gap = std::clamp(gap, 0, 48);
    if (gap == m_gap) return;
    m_gap = gap;
    Q_EMIT changed();
    applyMargin();
}

void PopupFrame::restoreMargin(QWindow *window)
{
    QObject::disconnect(m_marginWatch);
    if (window && m_originalMargin.isValid()) window->setProperty(MarginProperty, m_originalMargin);
    m_originalMargin = QVariant();
}

void PopupFrame::applyMargin()
{
    QWindow *window = m_window;
    const bool supported = window && window->metaObject()->indexOfProperty(MarginProperty) >= 0;
    if (supported != m_floatSupported) {
        m_floatSupported = supported;
        Q_EMIT supportedChanged();
    }
    if (!supported) return;
    if (!m_floating) {
        restoreMargin(window);
        return;
    }
    if (!m_originalMargin.isValid()) {
        m_originalMargin = window->property(MarginProperty);
        // the shell binds margin to the panel's floating state; if that re-evaluates, keep ours
        const QMetaProperty p = window->metaObject()->property(window->metaObject()->indexOfProperty(MarginProperty));
        if (p.hasNotifySignal()) {
            const int slot = metaObject()->indexOfMethod("reassertMargin()");
            m_marginWatch = QObject::connect(window, p.notifySignal(), this, metaObject()->method(slot));
        }
    }
    if (window->property(MarginProperty).toInt() != m_gap) window->setProperty(MarginProperty, m_gap);
}

void PopupFrame::reassertMargin()
{
    if (m_floating && m_window && m_window->property(MarginProperty).toInt() != m_gap) {
        m_originalMargin = m_window->property(MarginProperty);   // the shell's new value, for later
        m_window->setProperty(MarginProperty, m_gap);
    }
}

void PopupFrame::setItem(QQuickItem *item)
{
    if (item == m_item) return;
    if (m_item) disconnect(m_item, nullptr, this, nullptr);
    m_item = item;
    if (m_item) connect(m_item, &QQuickItem::windowChanged, this, [this] { apply(); });
    Q_EMIT changed();
    apply();
}

void PopupFrame::setCustom(bool custom)
{
    if (custom == m_custom) return;
    m_custom = custom;
    Q_EMIT changed();
    Q_EMIT supportedChanged();
    apply();
}

void PopupFrame::setBlur(bool blur)
{
    if (blur == m_blur) return;
    m_blur = blur;
    Q_EMIT changed();
    apply();
}

void PopupFrame::setShape(const QRectF &shape)
{
    if (shape == m_shape) return;
    m_shape = shape;
    Q_EMIT changed();
    apply();
}

void PopupFrame::setRadius(qreal radius)
{
    if (qFuzzyCompare(radius, m_radius)) return;
    m_radius = radius;
    Q_EMIT changed();
    apply();
}

QRegion PopupFrame::roundedRegion(const QRect &rect, int radius)
{
    if (rect.isEmpty()) return {};
    const int r = std::clamp(radius, 0, std::min(rect.width(), rect.height()) / 2);
    if (r == 0) return QRegion(rect);
    // the middle band, then one row per pixel line of the corners
    QRegion region(rect.adjusted(0, r, 0, -r));
    for (int i = 0; i < r; ++i) {
        const double dy = r - i - 0.5;
        const int inset = int(std::ceil(r - std::sqrt(double(r) * r - dy * dy) - 0.5));
        const int w = rect.width() - 2 * inset;
        if (w <= 0) continue;
        region += QRect(rect.x() + inset, rect.y() + i, w, 1);
        region += QRect(rect.x() + inset, rect.bottom() - i, w, 1);
    }
    return region;
}

void PopupFrame::restore(QWindow *window)
{
    if (!window || !m_changedWindow) return;
    if (m_originalHints.isValid()) window->setProperty(HintsProperty, m_originalHints);
    KWindowEffects::enableBlurBehind(window, false);
    KWindowEffects::enableBackgroundContrast(window, false);   // Plasma's frame sets its own again
    window->setMask(QRegion());
    QObject::disconnect(m_frameWatch);
    m_hiddenFrame = nullptr;
    if (QQuickItem *frame = themeFrame(window)) frame->setVisible(true);
    m_changedWindow = false;
}

QQuickItem *PopupFrame::themeFrame(QWindow *window)
{
    // Plasma's popup always draws its theme frame (PlasmaWindow has no "no background" hint).
    // Private class name: if Plasma renames it, nothing is hidden and Tessera's background
    // simply draws over the frame as before.
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return nullptr;
    const auto children = quick->contentItem()->childItems();
    for (QQuickItem *child : children) {
        if (qstrcmp(child->metaObject()->className(), "PlasmaQuick::DialogBackground") == 0) return child;
    }
    return nullptr;
}

void PopupFrame::apply()
{
    QWindow *window = m_item ? m_item->window() : nullptr;
    if (window != m_window) {
        if (m_window) {
            restore(m_window);
            restoreMargin(m_window);
        }
        m_window = window;
        m_originalHints = QVariant();
        // Plasma sets the popup's effects (contrast over the whole window) each time it's shown,
        // after Tessera: set them again once it's on screen
        QObject::disconnect(m_shownWatch);
        if (window) {
            m_shownWatch = connect(window, &QWindow::visibleChanged, this, [this](bool shown) {
                if (shown) QTimer::singleShot(0, this, [this] { apply(); });
            });
        }
        applyMargin();
    }
    const bool supported = window && window->metaObject()->indexOfProperty(HintsProperty) >= 0;
    if (supported != m_supported) {
        m_supported = supported;
        Q_EMIT supportedChanged();
    }
    if (!window || !supported) return;
    if (!m_custom) {
        restore(window);
        return;
    }
    if (!m_changedWindow) m_originalHints = window->property(HintsProperty);
    m_changedWindow = true;
    window->setProperty(HintsProperty, 0);   // the standard (translucent) hint: Tessera draws over it
    if (QQuickItem *frame = themeFrame(window)) {
        frame->setVisible(false);
        // Plasma shows it again on some changes (a resize, for one): hide it again
        if (frame != m_hiddenFrame) {
            QObject::disconnect(m_frameWatch);
            m_hiddenFrame = frame;
            m_frameWatch = connect(frame, &QQuickItem::visibleChanged, this, [this] {
                if (m_custom && m_hiddenFrame && m_hiddenFrame->isVisible()) m_hiddenFrame->setVisible(false);
            });
        }
    }
    const QRectF inWindow = m_item ? QRectF(m_item->mapToScene(m_shape.topLeft()), m_shape.size()) : m_shape;
    const QRegion shape = roundedRegion(inWindow.toAlignedRect(), int(std::round(m_radius)));
    KWindowEffects::enableBlurBehind(window, m_blur, shape);
    // Plasma's popup also sets its theme's background contrast, over the whole window: with
    // part of the window not drawn (the sliding column), that showed as a dim rectangle.
    // Same contrast, only where Tessera draws.
    static const auto *theme = new Plasma::Theme;   // shared, lives as long as the shell
    KWindowEffects::enableBackgroundContrast(window, m_blur && theme->backgroundContrastEnabled(), theme->backgroundContrast(),
                                             theme->backgroundIntensity(), theme->backgroundSaturation(), shape);
    // clicks on the transparent shadow go to whatever is below (not while a menu is open: it
    // may reach past the shape)
    window->setMask(shape.isEmpty() || !m_openMenus.isEmpty() ? QRegion() : shape);
}

PopupFrame *PopupFrame::forWindow(QWindow *window)
{
    if (!window) return nullptr;
    frames().removeAll(nullptr);
    for (const auto &f : std::as_const(frames())) {
        if (f->m_item && f->m_item->window() == window) return f;
    }
    return nullptr;
}

void PopupFrame::setMenuOpen(QObject *menu, bool open)
{
    if (!menu) return;
    const qsizetype before = m_openMenus.size();
    if (open && !m_openMenus.contains(menu)) {
        m_openMenus.insert(menu);
        connect(menu, &QObject::destroyed, this, [this, menu] { setMenuOpen(menu, false); });
    } else if (!open && m_openMenus.remove(menu)) {
        disconnect(menu, &QObject::destroyed, this, nullptr);
    }
    if ((before == 0) != m_openMenus.isEmpty()) apply();
}

void PopupInput::setMenuOpen(QObject *menu, QQuickItem *where, bool open)
{
    if (PopupFrame *f = PopupFrame::forWindow(where ? where->window() : nullptr)) f->setMenuOpen(menu, open);
}

int PopupInput::openMenus(QQuickItem *where) const
{
    PopupFrame *f = PopupFrame::forWindow(where ? where->window() : nullptr);
    return f ? f->openMenus() : 0;
}
