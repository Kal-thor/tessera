// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QPointer>
#include <QQmlEngine>
#include <QQuickItem>
#include <QRectF>
#include <QRegion>
#include <QSet>
#include <QVariant>

class KWindowShadow;

// The one place that touches the popup window itself. With `custom` on, Plasma's theme
// frame is switched off (the window's public "backgroundHints" property) so Tessera can
// draw its own background; blur goes behind the drawn shape (KWindowEffects) and clicks
// on the transparent shadow pass through (input mask). If the window has no such
// property (a future Plasma), `supported` is false and nothing is changed: the theme
// frame stays.
// `floating` sets the window's public "margin" property (what a floating panel uses), so
// the popup hovers `gap` px away from the panel and screen edges, with all its borders.
class PopupFrame : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QQuickItem *item READ item WRITE setItem NOTIFY changed)
    Q_PROPERTY(bool custom READ custom WRITE setCustom NOTIFY changed)
    Q_PROPERTY(bool blur READ blur WRITE setBlur NOTIFY changed)
    // the drawn background, in `item` coordinates, and its corner radius
    Q_PROPERTY(QRectF shape READ shape WRITE setShape NOTIFY changed)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY changed)
    Q_PROPERTY(bool supported READ supported NOTIFY supportedChanged)
    // true while Tessera draws the background (custom and supported)
    Q_PROPERTY(bool active READ active NOTIFY supportedChanged)
    Q_PROPERTY(bool floating READ floating WRITE setFloating NOTIFY changed)
    Q_PROPERTY(int gap READ gap WRITE setGap NOTIFY changed)
    Q_PROPERTY(bool floatSupported READ floatSupported NOTIFY supportedChanged)
public:
    explicit PopupFrame(QObject *parent = nullptr);
    ~PopupFrame() override;

    QQuickItem *item() const { return m_item; }
    void setItem(QQuickItem *item);
    bool custom() const { return m_custom; }
    void setCustom(bool custom);
    bool blur() const { return m_blur; }
    void setBlur(bool blur);
    QRectF shape() const { return m_shape; }
    void setShape(const QRectF &shape);
    qreal radius() const { return m_radius; }
    void setRadius(qreal radius);
    bool supported() const { return m_supported; }
    bool active() const { return m_custom && m_supported; }

    bool floating() const { return m_floating; }
    void setFloating(bool floating);
    int gap() const { return m_gap; }
    void setGap(int gap);
    bool floatSupported() const { return m_floatSupported; }

    // A rounded rectangle as a region (corners approximated, at most 1 px off).
    static QRegion roundedRegion(const QRect &rect, int radius);

    // Menus open in this window: while any is, the whole window takes clicks (a menu can go
    // past the drawn shape, where clicks would otherwise pass through).
    void setMenuOpen(QObject *menu, bool open);
    int openMenus() const { return int(m_openMenus.size()); }
    // the frame managing `window`, if any
    static PopupFrame *forWindow(QWindow *window);

Q_SIGNALS:
    void changed();
private Q_SLOTS:
    void reassertMargin();
    void reassertNoShadow();
Q_SIGNALS:
    void supportedChanged();

private:
    void apply();
    void restore(QWindow *window);
    // Plasma's theme shadow (KWin draws it around the whole window, outside Tessera's
    // drawn shape, with a hard edge where the hidden frame was): replaced by an empty one
    void hideThemeShadow(QWindow *window);
    void restoreThemeShadow(QWindow *window);
    bool eventFilter(QObject *watched, QEvent *event) override;
    KWindowShadow *m_noShadow = nullptr;
    QMetaObject::Connection m_bordersWatch;
    QMetaObject::Connection m_themeWatch;
    QPointer<QQuickItem> m_item;
    QPointer<QWindow> m_window;
    QMetaObject::Connection m_shownWatch;
    QMetaObject::Connection m_frameWatch;
    QPointer<QQuickItem> m_hiddenFrame;
    static QQuickItem *themeFrame(QWindow *window);
    bool m_custom = false;
    bool m_blur = true;
    QRectF m_shape;
    qreal m_radius = 0;
    bool m_supported = false;
    QVariant m_originalHints;   // to put the theme frame back
    bool m_changedWindow = false;
    void applyMargin();
    void restoreMargin(QWindow *window);
    bool m_floating = false;
    int m_gap = 8;
    bool m_floatSupported = false;
    QVariant m_originalMargin;  // the shell's value, put back when floating is turned off
    QMetaObject::Connection m_marginWatch;
    QSet<QObject *> m_openMenus;
};

// For menus (menus.js): PopupInput.setMenuOpen(menu, item in the popup, open).
class PopupInput : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE void setMenuOpen(QObject *menu, QQuickItem *where, bool open);
    Q_INVOKABLE int openMenus(QQuickItem *where) const;
};
