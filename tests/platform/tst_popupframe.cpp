// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#include "popupframe.h"

#include <QQuickItem>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QTest>

using namespace Qt::StringLiterals;

// Stands in for Plasma's popup window: it has the public backgroundHints property.
class FakePopup : public QQuickWindow
{
    Q_OBJECT
    Q_PROPERTY(int backgroundHints READ backgroundHints WRITE setBackgroundHints)
    Q_PROPERTY(int margin READ margin WRITE setMargin NOTIFY marginChanged)
    Q_PROPERTY(int borders READ borders WRITE setBorders NOTIFY bordersChanged)
public:
    int borders() const { return m_borders; }
    void setBorders(int b) { m_borders = b; ++borderWrites; Q_EMIT bordersChanged(); }   // unguarded, like Plasma's
    int m_borders = 7;
    int borderWrites = 0;
    int margin() const { return m_margin; }
    void setMargin(int m) { if (m == m_margin) return; m_margin = m; Q_EMIT marginChanged(); }
    int m_margin = 0;
Q_SIGNALS:
    void marginChanged();
    void bordersChanged();
public:
    int backgroundHints() const { return m_hints; }
    void setBackgroundHints(int h) { m_hints = h; ++writes; }
    int m_hints = 1;
    int writes = 0;
};

// Plasma's popup always draws its theme frame in an item of this class (PlasmaWindow has no
// "no background" hint); Tessera's own background is drawn over it.
namespace PlasmaQuick {
class DialogBackground : public QQuickItem
{
    Q_OBJECT
public:
    using QQuickItem::QQuickItem;
};
}

class TestPopupFrame : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void roundedRegion()
    {
        const QRegion square = PopupFrame::roundedRegion(QRect(0, 0, 100, 50), 0);
        QCOMPARE(square, QRegion(0, 0, 100, 50));
        const QRegion r = PopupFrame::roundedRegion(QRect(10, 10, 100, 50), 12);
        QVERIFY(r.contains(QPoint(60, 35)));          // middle
        QVERIFY(r.contains(QPoint(10, 35)));          // left edge, middle band
        QVERIFY(!r.contains(QPoint(10, 10)));         // the corner itself is cut
        QVERIFY(!r.contains(QPoint(109, 59)));
        QVERIFY(r.contains(QPoint(22, 10)));          // the top edge past the corner
        QVERIFY(r.contains(QPoint(14, 14)));          // inside the curve
        QVERIFY(r.boundingRect() == QRect(10, 10, 100, 50));
        // radius larger than half the height: clamped, still symmetric
        const QRegion pill = PopupFrame::roundedRegion(QRect(0, 0, 100, 20), 50);
        QCOMPARE(pill.boundingRect(), QRect(0, 0, 100, 20));
        QVERIFY(PopupFrame::roundedRegion(QRect(), 5).isEmpty());
    }

    // live bug: with the window wider than what Tessera draws (the sliding column), the theme
    // frame showed through as a faded rectangle
    void themeFrameHiddenWhileCustom()
    {
        FakePopup w;
        w.resize(400, 300);
        auto *frame = new PlasmaQuick::DialogBackground(w.contentItem());
        frame->setSize({400, 300});
        QQuickItem item(w.contentItem());
        item.setSize({400, 300});
        PopupFrame f;
        f.setItem(&item);
        f.setShape(QRectF(0, 0, 200, 300));
        QVERIFY(frame->isVisible());
        f.setCustom(true);
        QVERIFY(!frame->isVisible());
        frame->setVisible(true);   // Plasma shows it again (seen on a resize)
        QVERIFY(!frame->isVisible());
        f.setCustom(false);
        QVERIFY(frame->isVisible());
        f.setCustom(true);
        f.setItem(nullptr);   // leaving the window: put it back
        QVERIFY(frame->isVisible());
    }

    // live bug: a menu reaching past the drawn shape couldn't be clicked there (input mask)
    void openMenuTakesClicksEverywhere()
    {
        FakePopup w;
        w.resize(400, 300);
        QQuickItem item(w.contentItem());
        item.setSize({400, 300});
        PopupFrame f;
        f.setItem(&item);
        f.setShape(QRectF(0, 0, 200, 300));
        f.setCustom(true);
        QVERIFY(!w.mask().isEmpty());
        QVERIFY(!w.mask().contains(QPoint(300, 150)));        // past the shape: passes through
        PopupInput input;
        QCOMPARE(PopupFrame::forWindow(&w), &f);
        auto *menu = new QObject;
        input.setMenuOpen(menu, &item, true);
        QCOMPARE(input.openMenus(&item), 1);
        QVERIFY(w.mask().isEmpty());                          // the whole window takes clicks
        auto *other = new QObject;
        input.setMenuOpen(other, &item, true);
        input.setMenuOpen(menu, &item, false);
        QVERIFY(w.mask().isEmpty());                          // still one open
        delete other;                                         // destroyed while open: forgotten
        QCOMPARE(input.openMenus(&item), 0);
        QVERIFY(!w.mask().isEmpty());
        QVERIFY(!w.mask().contains(QPoint(300, 150)));
        delete menu;
    }

    void customSwitchesTheFrameOffAndBack()
    {
        FakePopup w;
        w.resize(400, 300);
        QQuickItem item(w.contentItem());
        item.setSize({400, 300});
        PopupFrame f;
        QSignalSpy sup(&f, &PopupFrame::supportedChanged);
        f.setItem(&item);
        QVERIFY(f.supported());
        QVERIFY(!f.active());
        QCOMPARE(w.m_hints, 1);                       // not custom: untouched
        QCOMPARE(w.writes, 0);
        f.setShape(QRectF(12, 12, 376, 276));
        f.setRadius(10);
        f.setCustom(true);
        QVERIFY(f.active());
        QCOMPARE(w.m_hints, 0);                       // NoBackground
        QVERIFY(!w.mask().isEmpty());
        QVERIFY(!w.mask().contains(QPoint(2, 2)));    // shadow area passes clicks through
        QVERIFY(w.mask().contains(QPoint(200, 150)));
        f.setCustom(false);
        QCOMPARE(w.m_hints, 1);                       // theme frame back
        QVERIFY(w.mask().isEmpty());
    }

    // live bug: KWin kept drawing Plasma's theme shadow around the whole window, a strip with
    // a hard edge above Tessera's own background. Taken off while custom; when Tessera lets go,
    // the borders are written back so Plasma sends its shadow again.
    void themeShadowComesBackAfterCustom()
    {
        FakePopup w;
        w.resize(400, 300);
        QQuickItem item(w.contentItem());
        item.setSize({400, 300});
        PopupFrame f;
        f.setItem(&item);
        f.setCustom(true);
        QCOMPARE(w.borderWrites, 0);                  // borders themselves untouched
        w.setBorders(5);                              // Plasma places the popup: handled, no loop
        QCOMPARE(w.borderWrites, 1);
        f.setCustom(false);
        QCOMPARE(w.borderWrites, 2);                  // rewritten: Plasma's shadow back
        QCOMPARE(w.m_borders, 5);                     // same value
        f.setCustom(true);
        f.setItem(nullptr);                           // leaving the window: also put back
        QCOMPARE(w.borderWrites, 3);
    }

    void unsupportedWindowIsLeftAlone()
    {
        QQuickWindow w;   // no backgroundHints property
        QQuickItem item(w.contentItem());
        PopupFrame f;
        f.setItem(&item);
        f.setCustom(true);
        QVERIFY(!f.supported());
        QVERIFY(!f.active());                         // the UI falls back to the theme look
        QVERIFY(w.mask().isEmpty());
    }

    void destroyedFrameRestores()
    {
        FakePopup w;
        QQuickItem item(w.contentItem());
        {
            PopupFrame f;
            f.setItem(&item);
            f.setCustom(true);
            QCOMPARE(w.m_hints, 0);
        }
        QCOMPARE(w.m_hints, 1);
    }

    // "Float above the panel": the popup's public margin property (what a floating panel uses)
    void floatingSetsTheGap()
    {
        FakePopup w;
        w.m_margin = 8;                               // e.g. the panel itself floats
        QQuickItem item(w.contentItem());
        PopupFrame f;
        f.setItem(&item);
        QVERIFY(f.floatSupported());
        QCOMPARE(w.m_margin, 8);                      // off: untouched
        f.setGap(14);
        QCOMPARE(w.m_margin, 8);
        f.setFloating(true);
        QCOMPARE(w.m_margin, 14);
        f.setGap(20);
        QCOMPARE(w.m_margin, 20);
        w.setMargin(4);                               // the shell's own binding re-evaluates…
        QCOMPARE(w.m_margin, 20);                     // …and the option wins
        f.setFloating(false);
        QCOMPARE(w.m_margin, 4);                      // back to the shell's (latest) value
        w.setMargin(0);
        QCOMPARE(w.m_margin, 0);                      // and no longer enforced
        f.setFloating(true);
        f.setGap(500);
        QCOMPARE(w.m_margin, 48);                     // bounded
        f.setGap(-3);
        QCOMPARE(w.m_margin, 0);
    }

    void floatingIsIndependentOfTheBackground()
    {
        FakePopup w;
        QQuickItem item(w.contentItem());
        PopupFrame f;
        f.setItem(&item);
        f.setGap(10);
        f.setFloating(true);
        QCOMPARE(w.m_hints, 1);                       // theme frame kept
        QCOMPARE(w.m_margin, 10);
        f.setCustom(true);
        f.setCustom(false);
        QCOMPARE(w.m_margin, 10);
    }

    void floatingRestoredOnDestruction()
    {
        FakePopup w;
        w.m_margin = 3;
        QQuickItem item(w.contentItem());
        {
            PopupFrame f;
            f.setItem(&item);
            f.setGap(12);
            f.setFloating(true);
            QCOMPARE(w.m_margin, 12);
        }
        QCOMPARE(w.m_margin, 3);
    }

    void noMarginPropertyNoFloating()
    {
        QQuickWindow w;
        QQuickItem item(w.contentItem());
        PopupFrame f;
        f.setItem(&item);
        f.setFloating(true);
        QVERIFY(!f.floatSupported());
    }
};

QTEST_MAIN(TestPopupFrame)
#include "tst_popupframe.moc"
