// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

namespace Tessera
{
// Width of popup content holding `units` snap units:
//   chrome + units * unit + (units - 1) * gap
// "unit" is a whole tile-group column or a single small-tile cell.
struct SnapSpec {
    double chrome = 0; // rail + app list + margins
    double unit = 1;
    double gap = 0;
    int minUnits = 1;
    int maxUnits = 1000;

    double widthFor(int units) const;
    // Nearest unit count for an arbitrary width, clamped to [minUnits, maxUnits].
    int unitsFor(double width) const;
    // Snapped width for an arbitrary width.
    double snap(double width) const { return widthFor(unitsFor(width)); }
};
}
