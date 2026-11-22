// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <functional>

#include "layoutdocument.h"

namespace Tessera {
// The first layout a new Tessera gets: Productivity (with a clock and weather), Web and Media,
// filled with whichever common apps are installed. `installed(id)` says if a menu id exists.
LayoutDocument starterLayout(const std::function<bool(const QString &)> &installed);
}
