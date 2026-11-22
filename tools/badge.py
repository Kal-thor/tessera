#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["jeepney>=0.8"]
# ///
"""Dev helper: publish a launcher badge the way apps do (Unity LauncherEntry), then stay on
the bus for a while (badges disappear when the sender leaves, as in Plasma's task manager).

    uv run tools/badge.py org.kde.dolphin.desktop count=3 progress=0.6 hold=60
    uv run tools/badge.py org.kde.dolphin.desktop count=5 urgent=true hold=10
"""
import sys
import time

from jeepney import DBusAddress, new_signal
from jeepney.io.blocking import open_dbus_connection


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    app = sys.argv[1]
    props, hold = {}, 30.0
    for arg in sys.argv[2:]:
        key, _, value = arg.partition("=")
        if key == "count":
            props["count"] = ("x", int(value))
            props["count-visible"] = ("b", True)
        elif key == "progress":
            props["progress"] = ("d", float(value))
            props["progress-visible"] = ("b", True)
        elif key == "urgent":
            props["urgent"] = ("b", value.lower() in ("1", "true", "yes"))
        elif key == "hide":
            props["count-visible"] = ("b", False)
            props["progress-visible"] = ("b", False)
        elif key == "hold":
            hold = float(value)
        else:
            sys.exit(f"unknown option {arg}")
    conn = open_dbus_connection(bus="SESSION")
    emitter = DBusAddress("/com/canonical/unity/launcherentry/tessera_dev", interface="com.canonical.Unity.LauncherEntry")
    conn.send(new_signal(emitter, "Update", "sa{sv}", (f"application://{app}", props)))
    print(f"sent {app} {props}; staying on the bus for {hold:g}s", flush=True)
    time.sleep(hold)
    conn.close()


if __name__ == "__main__":
    main()
