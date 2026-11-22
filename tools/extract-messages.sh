#!/bin/bash
# SPDX-FileCopyrightText: 2026 Tessera contributors
# SPDX-License-Identifier: GPL-2.0-or-later
# Extract the translatable strings into po/plasma_applet_io.github.kal_thor.tessera.pot and
# update every po/<lang>/*.po from it. Needs gettext.
set -euo pipefail
cd "$(dirname "$0")/.."
export podir="$PWD/po"
mkdir -p "$podir"
# KDE's i18n functions (the same keywords KDE's own extraction uses)
export XGETTEXT="xgettext --from-code=UTF-8 -C --kde -ci18n -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 \
 -kki18n:1 -kki18nc:1c,2 -kki18np:1,2 -kki18ncp:1c,2,3 -kxi18n:1 -kxi18nc:1c,2 -kxi18np:1,2 -kxi18ncp:1c,2,3 \
 -kI18N_NOOP:1 -kI18NC_NOOP:1c,2 --package-name=tessera --msgid-bugs-address=https://github.com/Kal-thor/tessera/issues"
bash ./Messages.sh
pot="$podir/plasma_applet_io.github.kal_thor.tessera.pot"
# no build-specific dates/paths in the template: stable diffs
sed -i '/^"POT-Creation-Date:/d' "$pot"
for po in "$podir"/*/plasma_applet_io.github.kal_thor.tessera.po; do
    [ -e "$po" ] || continue
    msgmerge --quiet --update --backup=none "$po" "$pot"
done
echo "$(grep -c '^msgid "' "$pot") strings in $pot"
