// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QPointer>
#include <QQuickItem>
#include <QTimer>
#include <algorithm>
#include <QtQml/qqmlregistration.h>

#include "snapmath.h"

// Snaps the AppletPopup's width to whole units (tile-group columns or single
// cells) after a compositor-driven edge resize settles. Wayland's xdg-shell
// has no size increments, so snapping happens on settle (spike 001).
class PopupSizer : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QQuickItem *item READ item WRITE setItem NOTIFY itemChanged)
    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY specChanged)
    Q_PROPERTY(qreal chrome READ chrome WRITE setChrome NOTIFY specChanged)
    Q_PROPERTY(qreal unit READ unit WRITE setUnit NOTIFY specChanged)
    Q_PROPERTY(qreal gap READ gap WRITE setGap NOTIFY specChanged)
    Q_PROPERTY(int minUnits READ minUnits WRITE setMinUnits NOTIFY specChanged)
    Q_PROPERTY(int maxUnits READ maxUnits WRITE setMaxUnits NOTIFY specChanged)
    Q_PROPERTY(int settleMs MEMBER m_settleMs NOTIFY specChanged)
    Q_PROPERTY(int units READ units NOTIFY unitsChanged)
    // The tile size. When it changes, the popup is resized so it keeps its number of units
    // (tile columns); other unit changes (snap mode) recompute the units from the width.
    Q_PROPERTY(qreal scale READ scale WRITE setScale NOTIFY scaleChanged)
    Q_PROPERTY(qreal minimumWidth READ minimumWidth NOTIFY specChanged)
    Q_PROPERTY(qreal maximumWidth READ maximumWidth NOTIFY specChanged)

public:
    explicit PopupSizer(QObject *parent = nullptr);

    QQuickItem *item() const { return m_item; }
    void setItem(QQuickItem *item);
    qreal chrome() const { return m_spec.chrome; }
    void setChrome(qreal v);
    qreal unit() const { return m_spec.unit; }
    void setUnit(qreal v);
    qreal gap() const { return m_spec.gap; }
    void setGap(qreal v);
    int minUnits() const { return m_spec.minUnits; }
    void setMinUnits(int v);
    int maxUnits() const { return m_spec.maxUnits; }
    void setMaxUnits(int v);
    int units() const { return m_units; }
    qreal scale() const { return m_scale; }
    void setScale(qreal v);
    qreal minimumWidth() const { return m_spec.widthFor(m_spec.minUnits); }
    // while a chrome change is being applied, the larger of the old and new limits: the popup
    // would otherwise clamp itself to the new one first (a visible extra step)
    qreal maximumWidth() const { return m_spec.widthFor(m_spec.maxUnits) + std::max<qreal>(0, m_chromeBefore - m_spec.chrome); }

    Q_INVOKABLE qreal widthFor(int units) const { return m_spec.widthFor(units); }
    Q_INVOKABLE void snapNow();
    // the next chrome change keeps the window's width (the tile columns are recounted) instead
    // of keeping the tile columns
    // (for a moment: the chrome may change in a few steps)
    Q_INVOKABLE void keepWidthOnNextChrome() { m_keepWidth.start(); }

Q_SIGNALS:
    void itemChanged();
    void specChanged();
    void unitsChanged();
    void scaleChanged();
    void snapped(qreal from, qreal to);
    // the popup was resized to keep its units after a tile-size change (not by the user)
    void rescaled();

private:
    void onWidthChanged();
    void updateUnits();
    void applyHeldUnits();

    QPointer<QQuickItem> m_item;
    Tessera::SnapSpec m_spec;
    QTimer m_settle;
    QTimer m_keepWidth;
    qreal m_keepContentWidth = -1;
    QTimer m_chromeHold;
    qreal m_holdExtra = -1;
    qreal m_chromeBefore = -1;
    qreal m_chromeBeforeShow = -1; // chrome changed while hidden: the width on show belongs to this   // the chrome when a chrome hold started (-1: none)  // window width minus the item's, measured before a chrome change    // a few chrome changes in a row (list closing) resize once
    int m_units = 1;
    qreal m_scale = 1;
    int m_heldUnits = -1;   // >= 0 while a scale change is being applied
    bool m_measured = false; // m_units comes from a real (non-zero) width
    bool m_scaleSet = false;       // the first assignment is the starting value, not a change
    qreal m_scaleBeforeLayout = 0; // scale when the (unmeasured) popup's width was saved
    int m_settleMs = 250;
    bool m_enabled = true;
};
