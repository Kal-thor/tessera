#!/usr/bin/python3
"""Print the focused accessible inside plasmashell (what a screen reader would announce):
the deepest node with the FOCUSED state."""
import sys
import gi
gi.require_version("Atspi", "2.0")
from gi.repository import Atspi

def deepest_focused(node, depth=0):
    if node is None or depth > 60:
        return None
    try:
        for i in range(node.get_child_count()):
            r = deepest_focused(node.get_child_at_index(i), depth + 1)
            if r:
                return r
        if node.get_state_set().contains(Atspi.StateType.FOCUSED):
            return node
    except Exception:
        return None
    return None

desktop = Atspi.get_desktop(0)
for i in range(desktop.get_child_count()):
    app = desktop.get_child_at_index(i)
    if app and (app.get_name() or "").startswith("plasmashell"):
        f = deepest_focused(app)
        if f:
            print(f"{f.get_role_name()}: {f.get_name()!r}" + (f" ({f.get_description()})" if f.get_description() else ""))
        else:
            print("nothing focused")
        sys.exit(0)
sys.exit("plasmashell not found")
