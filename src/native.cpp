// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later

#include "native.h"
#include "tessera-config.h"

int Native::apiVersion() const { return TESSERA_NATIVE_API; }
QString Native::version() const { return QStringLiteral(TESSERA_VERSION); }
QString Native::pluginId() const { return QStringLiteral(TESSERA_PLUGIN_ID); }
