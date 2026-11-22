// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "snapmath.h"

#include <algorithm>
#include <cmath>

namespace Tessera
{
double SnapSpec::widthFor(int units) const
{
    units = std::max(units, 1);
    return chrome + units * unit + (units - 1) * gap;
}

int SnapSpec::unitsFor(double width) const
{
    const double stride = unit + gap;
    if (!(stride > 0) || !std::isfinite(width)) {
        return std::max(minUnits, 1);
    }
    const int n = int(std::lround((width - chrome + gap) / stride));
    const int lo = std::max(minUnits, 1);
    const int hi = std::max(maxUnits, lo);
    return std::clamp(n, lo, hi);
}
}
