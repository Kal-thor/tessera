#!/bin/bash
# SPDX-FileCopyrightText: 2026 Tessera contributors
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Install Tessera on Arch Linux, CachyOS and other Arch-based systems, without the AUR.
# Builds the same package the AUR will carry, from the tagged GitHub release, and installs it
# with pacman, so it can be removed cleanly later.
#
#   bash install-tessera.sh              build and install (asks for your password once)
#   bash install-tessera.sh --remove     uninstall
#   bash install-tessera.sh --build-only build the package file but don't install it
#
# Run it as your normal user, not with sudo.
set -euo pipefail

PKG=plasma6-applets-tessera
VERSION=0.1.0
SHA256=f70a3d22cfc34f623778ebf802e58540d5de6481e233ace5af7c751cf92f840b

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -ne 0 ]] || fail "Run this as your normal user (it asks for your password when it needs it)."
command -v pacman >/dev/null || fail "This script is for Arch-based systems (pacman not found)."

mode=install
case "${1:-}" in
    "") ;;
    --remove) mode=remove ;;
    --build-only) mode=build ;;
    -h|--help) sed -n '5,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) fail "Unknown option: $1 (use --remove, --build-only or --help)" ;;
esac

if [[ $mode == remove ]]; then
    if pacman -Qq "$PKG" >/dev/null 2>&1; then
        say "Removing $PKG"
        sudo pacman -R "$PKG"
        say "Removed. Remove the widget from your panel if it's still there; your tiles stay in ~/.local/share/tessera."
    else
        say "$PKG isn't installed."
    fi
    exit 0
fi

# A copy installed into ~/.local by hand (a developer build) would take priority over this one.
if [[ -d $HOME/.local/share/plasma/plasmoids/io.github.kal_thor.tessera ]]; then
    fail "A hand-installed copy exists in ~/.local/share/plasma/plasmoids/io.github.kal_thor.tessera.
       Remove it first, or it will be used instead of the package."
fi

say "Checking build tools"
need=()
pacman -Qq base-devel >/dev/null 2>&1 || need+=(base-devel)
pacman -Qq cmake >/dev/null 2>&1 || need+=(cmake)
pacman -Qq extra-cmake-modules >/dev/null 2>&1 || need+=(extra-cmake-modules)
if ((${#need[@]})); then
    say "Installing: ${need[*]}"
    sudo pacman -S --needed --noconfirm "${need[@]}"
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/tessera-build.XXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"

cat > PKGBUILD <<EOF
pkgname=$PKG
pkgver=$VERSION
pkgrel=1
pkgdesc='Tiled start menu for KDE Plasma 6: app list, search, live tiles, groups and folders'
arch=('x86_64')
url='https://github.com/Kal-thor/tessera'
license=('GPL-2.0-or-later')
depends=(
  'glibc' 'libstdc++' 'icu'
  'qt6-base' 'qt6-declarative'
  'kcalendarcore' 'kconfig' 'kcoreaddons' 'kglobalaccel' 'ki18n' 'kio' 'kjobwidgets'
  'krunner' 'kservice' 'kwindowsystem'
  'libplasma' 'plasma-activities' 'plasma-activities-stats' 'plasma-workspace'
  'kcmutils' 'kiconthemes' 'kirigami' 'ksvg' 'layer-shell-qt'
)
makedepends=('cmake' 'extra-cmake-modules')
source=("tessera-\$pkgver.tar.gz::\$url/archive/refs/tags/v\$pkgver.tar.gz")
sha256sums=('$SHA256')

build() {
  cmake -B build -S "tessera-\$pkgver" -DCMAKE_BUILD_TYPE=None -DCMAKE_INSTALL_PREFIX=/usr \\
    -DBUILD_TESTING=OFF -DTESSERA_WITH_AKONADI=OFF
  cmake --build build
}

package() {
  DESTDIR="\$pkgdir" cmake --install build
}
EOF

say "Downloading and building Tessera $VERSION (a few minutes)"
if [[ $mode == build ]]; then
    makepkg --syncdeps --noconfirm
    out=${OUTDIR:-$HOME}
    cp ./*.pkg.tar.* "$out/"
    say "Package saved in $out. Install it with: sudo pacman -U $out/$PKG-$VERSION-1-*.pkg.tar.*"
    exit 0
fi
makepkg --syncdeps --install --noconfirm

say "Installed."
cat <<'EOF'

Next:
  1. Restart Plasma so it finds the widget:  systemctl --user restart plasma-plasmashell
     (or log out and back in)
  2. Right-click your panel -> Add or Manage Widgets... -> search "Tessera" -> drag it to the panel.

To uninstall later:  bash install-tessera.sh --remove
EOF
