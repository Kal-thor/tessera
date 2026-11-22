// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <QObject>
#include <QQmlParserStatus>
#include <QtQml/qqml.h>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

namespace KActivities::Stats { class ResultModel; }

// Recently or frequently used files and folders (public PlasmaActivitiesStats), current activity.
class FileUsageModel : public QObject, public QQmlParserStatus
{
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY modeChanged)   // recent | frequent
    Q_PROPERTY(int limit READ limit WRITE setLimit NOTIFY limitChanged)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
public:
    explicit FileUsageModel(QObject *parent = nullptr);
    ~FileUsageModel() override;

    QString mode() const { return m_mode; }
    void setMode(const QString &mode);
    int limit() const { return m_limit; }
    void setLimit(int limit);
    QVariantList items() const { return m_items; }

    // { url, name, iconName, isDir } for an existing local file, else empty
    static QVariantMap itemFor(const QString &resource);

    void classBegin() override {}
    void componentComplete() override;

Q_SIGNALS:
    void modeChanged();
    void limitChanged();
    void itemsChanged();

private:
    void rebuildQuery();
    void refresh();

    KActivities::Stats::ResultModel *m_source = nullptr;
    QVariantList m_items;
    QString m_mode = QStringLiteral("recent");
    int m_limit = 8;
    bool m_complete = false;
};
