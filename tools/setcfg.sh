#!/bin/bash
# Dev helper: write Tessera's General config live through Plasma scripting.
# Usage: tools/setcfg.sh [--panel N --widget N] key=value…   (default: the first Tessera widget on a panel)
panel=""; widget=""
while [[ $1 == --* ]]; do
  case $1 in --panel) panel=$2; shift 2 ;; --widget) widget=$2; shift 2 ;; *) echo "unknown $1"; exit 2 ;; esac
done
if [[ -n $panel && -n $widget ]]; then
  [[ $panel =~ ^[0-9]+$ && $widget =~ ^[0-9]+$ ]] || { echo "bad panel/widget"; exit 2; }
  js="var w = panelById($panel).widgetById($widget);"
else
  js="var w = null; panels().forEach(function(p){ p.widgets().forEach(function(x){ if (!w && x.type == \"io.github.kal_thor.tessera\") w = x }) }); if (!w) throw \"no Tessera widget on a panel\";"
fi
js="$js w.currentConfigGroup = [\"General\"];"
for kv in "$@"; do
  k="${kv%%=*}"; v="${kv#*=}"
  [[ $k =~ ^[A-Za-z0-9_]+$ ]] || { echo "bad key: $k"; exit 2; }
  v="${v//\\/\\\\}"; v="${v//\"/\\\"}"
  js+=" w.writeConfig(\"$k\", \"$v\");"
done
js+=' w.reloadConfig();'
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$js"
