// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import Tessera.Native

QtObject {
    readonly property int apiVersion: Native.apiVersion
    readonly property string version: Native.version
}
