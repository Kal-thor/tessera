#!/usr/bin/env bash
# Tessera live tile demo: shows system load on a tile, two ways.
#
#   live-tile-demo.sh file   <app-id>   write the feeds folder (default)
#   live-tile-demo.sh dbus   <app-id>   push over D-Bus
#   live-tile-demo.sh clear  <app-id>   remove the feed (both ways)
#
# <app-id> is the desktop file name without ".desktop", so the feed lights up that app's
# tile (default: org.kde.konsole). Pin the app first, then open the menu.
# Runs until Ctrl+C, updating every 10 seconds.
set -euo pipefail

mode=${1:-file}
id=${2:-org.kde.konsole}
dir="${XDG_DATA_HOME:-$HOME/.local/share}/tessera/feeds"
dbus=(qdbus6 io.github.kal_thor.Tessera /LiveTiles io.github.kal_thor.Tessera.LiveTiles)

if [[ $mode == clear ]]; then
    rm -f "$dir/$id.json"
    "${dbus[@]}.ClearFeed" "$id" 2>/dev/null || true
    exit 0
fi

# JSON string escaping for the few characters that matter here
esc() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; printf '%s' "$s"; }

feed() {
    read -r l1 l5 l15 _ < /proc/loadavg
    local mem procs
    mem=$(free -h | awk '/^Mem:/ {print $3 " of " $2}')
    procs=$(ps -e --no-headers | wc -l)
    cat <<EOF
{
  "format": "tessera-feed",
  "version": 1,
  "id": "$(esc "$id")",
  "template": "glance",
  "ttl": 120,
  "flipInterval": 6,
  "frames": [
    { "title": "$l1", "text": ["Load average", "5 min $l5 · 15 min $l15"] },
    { "title": "$(esc "$mem")", "text": ["Memory in use"] },
    { "title": "$procs", "text": ["Processes"] }
  ]
}
EOF
}

mkdir -p "$dir"
while true; do
    json=$(feed)
    if [[ $mode == dbus ]]; then
        # an invalid feed comes back as a D-Bus error with the reason
        "${dbus[@]}.PushFeed" "$id" "$json"
    else
        # temp file + rename, so Tessera never reads a half-written file
        printf '%s' "$json" > "$dir/$id.json.tmp"
        mv "$dir/$id.json.tmp" "$dir/$id.json"
    fi
    sleep 10
done
