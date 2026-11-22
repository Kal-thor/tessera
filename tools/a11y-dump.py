#!/usr/bin/python3
"""Dump the accessibility tree of the open Tessera popup, as a screen reader sees it.

Run with the system python (needs python-gobject + at-spi2-core). Prints one line per
node (role, name, states) and, at the end, interactive nodes without a name.
Usage: a11y-dump.py [max_depth]
"""
import sys
import gi
gi.require_version("Atspi", "2.0")
from gi.repository import Atspi

MAX_DEPTH = int(sys.argv[1]) if len(sys.argv) > 1 else 40
INTERACTIVE = {"push button", "toggle button", "check box", "radio button", "menu item", "list item",
               "text", "entry", "combo box", "slider", "spin button", "link", "page tab", "button",
               "check menu item", "radio menu item", "tree item", "table cell"}

def states(n):
    s = n.get_state_set()
    out = []
    for name in ("focused", "focusable", "selected", "checked", "showing", "visible"):
        st = getattr(Atspi.StateType, name.upper())
        if s.contains(st):
            out.append(name)
    return out

def walk(node, depth, out):
    if depth > MAX_DEPTH or node is None:
        return
    try:
        role = node.get_role_name()
        name = node.get_name() or ""
        desc = node.get_description() or ""
        st = states(node)
    except Exception:
        return
    if "showing" in st or depth < 3:
        out.append((depth, role, name, desc, st))
    for i in range(node.get_child_count()):
        try:
            walk(node.get_child_at_index(i), depth + 1, out)
        except Exception:
            pass

desktop = Atspi.get_desktop(0)
shell = None
for i in range(desktop.get_child_count()):
    app = desktop.get_child_at_index(i)
    if app and (app.get_name() or "").startswith("plasmashell"):
        shell = app
if not shell:
    sys.exit("plasmashell not on the accessibility bus (is a11y enabled?)")

out = []
walk(shell, 0, out)
# keep only the popup subtree: from the first node named "Tiles"/"All apps" upward window
missing = []
for depth, role, name, desc, st in out:
    if "showing" not in st:
        continue
    print(f"{'  ' * min(depth, 30)}{role}: {name!r}" + (f" ({desc})" if desc else "") + (f" [{', '.join(st)}]" if st else ""))
    if role in INTERACTIVE and not name.strip():
        missing.append((role, depth))
print(f"\nSHOWING NODES: {sum(1 for o in out if 'showing' in o[4])}")
print(f"INTERACTIVE WITHOUT NAME: {len(missing)}")
for role, depth in missing:
    print(f"  - {role} at depth {depth}")
