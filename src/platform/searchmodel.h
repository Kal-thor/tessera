// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once
#include <KRunner/ResultsModel>
#include <QtQml/qqmlregistration.h>

// KRunner results (apps, files, settings, calculator, …) via the public
// KRunner::ResultsModel. Uses the user's KRunner plugin configuration.
class SearchModel : public KRunner::ResultsModel
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit SearchModel(QObject *parent = nullptr);
    Q_INVOKABLE bool runRow(int row);
    Q_INVOKABLE QString categoryAt(int row) const;
    // [{ text, icon }] of the match's own actions (e.g. "Open containing folder").
    Q_INVOKABLE QVariantList actionsAt(int row) const;
    Q_INVOKABLE bool runActionAt(int row, int actionIndex);
    // What pinning this result would pin: { kind: "app"|"url"|"", storageId, url, title, iconName }
    Q_INVOKABLE QVariantMap pinTargetAt(int row) const;
};
