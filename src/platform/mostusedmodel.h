// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QObject>
#include <QQmlParserStatus>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

namespace KActivities::Stats { class ResultModel; }

// "Most used" apps from Plasma activity statistics (public PlasmaActivitiesStats).
class MostUsedModel : public QObject, public QQmlParserStatus
{
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT
    Q_PROPERTY(int limit READ limit WRITE setLimit NOTIFY limitChanged)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
public:
    explicit MostUsedModel(QObject *parent = nullptr);
    ~MostUsedModel() override;

    int limit() const { return m_limit; }
    void setLimit(int limit);
    QVariantList items() const { return m_items; }

    void classBegin() override {}
    void componentComplete() override;

Q_SIGNALS:
    void limitChanged();
    void itemsChanged();

private:
    void rebuildQuery();
    void refresh();

    KActivities::Stats::ResultModel *m_source = nullptr;
    QVariantList m_items;
    int m_limit = 6;
    bool m_complete = false;
};
