#! /usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Tessera contributors
# SPDX-License-Identifier: GPL-2.0-or-later
# KDE-style extraction (run by tools/extract-messages.sh, which sets XGETTEXT and podir).
$XGETTEXT $(find package src -name '*.qml' -o -name '*.js' -o -name '*.cpp' -o -name '*.h' | sort) \
    -o "$podir/plasma_applet_io.github.kal_thor.tessera.pot"
