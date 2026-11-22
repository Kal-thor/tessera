#!/usr/bin/env bash
# Build, install to ~/.local and restart plasmashell so it reloads the QML and
# the native module. Development only.
set -euo pipefail
cd "$(dirname "$0")/.."
ninja -C build
ninja -C build install >/dev/null
systemctl --user set-environment QML_IMPORT_PATH="$HOME/.local/lib/qml"
systemctl --user restart plasma-plasmashell
for _ in $(seq 1 40); do
    qdbus6 org.kde.plasmashell /PlasmaShell >/dev/null 2>&1 && break
    sleep 0.25
done
sleep 2
echo "plasmashell restarted"
