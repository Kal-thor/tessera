# Tessera

A tiled start menu for KDE Plasma 6: an app list and search on one side, resizable tile
groups and folders on the other, live tiles for the time, weather, your calendar and what's
playing, and a side bar for places, settings and power.

Tessera is a regular Plasma widget. Add it to a panel next to (or instead of) the
Application Launcher; Kickoff keeps working, and your own Kickoff favourites can be imported.

> Status: first release (0.1.0). Developed and tested on Plasma 6.8 (Wayland) with Qt 6.12.

## Features

- **Tiles**: four sizes (small, medium, wide, large), named groups you can move between
  columns, folders (pop-up or inline, with their own width and height), automatic or free
  placement, colours, pictures and materials per tile, lock layout, undo/redo (Ctrl+Z).
- **Live tiles**: clock, weather (Open-Meteo, no account needed), calendar (iCal links,
  `.ics` files or KDE calendars through Akonadi) and media (any MPRIS player). Other apps and
  scripts can push their own content; see [docs/LIVE-TILES.md](docs/LIVE-TILES.md).
- **Badges**: unread counts and progress that apps publish for their launchers (the same
  ones Plasma's task manager shows) on tiles and in the app list.
- **App list and search**: alphabetical or by category, Recently added and Most used,
  KRunner search, each app's recent files on right-click.
- **Side bar**: Places, Documents, Pictures, Downloads, your own folders, Settings, Power;
  drag to reorder, spacers, several layouts (side, bottom, split, compact).
- **Layouts**: save named layouts and switch between them, give each Activity its own tiles,
  import your Kickoff favourites, back up and restore everything.
- **Full-screen mode**, or a popup you can resize; follows your Plasma theme, or use
  Tessera's own background, highlight colour and fonts.
- **Pin from anywhere**: right-click a file or app in Dolphin or on the desktop → *Pin to
  Start*, drag from the task manager onto the panel button, or `tessera-ctl pin`.
- **Keyboard**: arrows move between tiles, Ctrl+arrows move them (Ctrl+Alt pushes),
  Ctrl+= / Ctrl+− resize, type anywhere to search. Optional: Meta opens Tessera.

## Install

### Arch Linux and derivatives

An AUR package is planned. Until then, this script builds the same package from the
v0.1.0 release and installs it with pacman (remove it with `--remove`):

```sh
curl -LO https://raw.githubusercontent.com/Kal-thor/tessera/main/packaging/install-tessera.sh
bash install-tessera.sh
```

### From source

Tessera has a compiled part (a Qt/C++ module and two small programs), so it can't be
installed from *Get New Widgets* alone.

Build dependencies (Arch package names): `cmake extra-cmake-modules qt6-base
qt6-declarative kcoreaddons kconfig ki18n kio kservice krunner kjobwidgets kwindowsystem
kglobalaccel libplasma plasma-activities plasma-activities-stats plasma-workspace
kcalendarcore icu`. Optional: `akonadi-calendar` (KDE calendars on the calendar tile; turn
off with `-DTESSERA_WITH_AKONADI=OFF`).

Runtime: `kirigami kcmutils ksvg kiconthemes layer-shell-qt` (full-screen mode).

```sh
cmake -B build -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build build
sudo cmake --install build
```

Then log out and back in (or restart Plasma), right-click your panel → *Add or Manage
Widgets…* → *Tessera*.

To install just for yourself instead, use `-DCMAKE_INSTALL_PREFIX=$HOME/.local` and add
`$HOME/.local/lib/qt6/qml` to `QML_IMPORT_PATH` for your Plasma session (for example in
`~/.config/plasma-workspace/env/tessera.sh`: `export QML_IMPORT_PATH=$HOME/.local/lib/qt6/qml`).

### Tests

```sh
cmake -B build -DBUILD_TESTING=ON && cmake --build build
ctest --test-dir build --output-on-failure
```

## Using it

- **Right-click empty space** among the tiles: add live tiles, undo/redo, lock the layout,
  saved layouts, settings.
- **Right-click a tile**: resize, colour, picture, move to a folder, unpin.
- **Settings**: right-click the panel button → *Configure Tessera…*. Backups, saved layouts
  and Kickoff import are on their own pages there.
- **Meta key**: Plasma gives Meta to the first launcher it loads. To make Meta open Tessera
  while Kickoff stays on the panel, turn on *Settings → General → Meta key: Opens Tessera*.

## Privacy

- Your tiles and settings stay on your computer (`~/.local/share/tessera/` and Plasma's own
  config). Backups and saved layouts are readable only by you, since they can contain a
  private calendar link.
- The weather tile asks [Open-Meteo](https://open-meteo.com) for the forecast at the place
  you choose. Calendar links are fetched directly from your calendar provider. Nothing else
  goes over the network.
- Live-tile content from other apps is plain data shown with fixed templates: no code from
  a feed runs inside Plasma.

## Documentation

- [docs/LIVE-TILES.md](docs/LIVE-TILES.md): sending live-tile content, the feed format and
  its [JSON Schema](docs/tessera-feed.schema.json), with an [example script](docs/examples/live-tile-demo.sh).
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how it's built, the layout file format.
- [docs/ROADMAP.md](docs/ROADMAP.md): what's done and what's next.
- [CHANGELOG.md](CHANGELOG.md)

## Translating

Strings are extracted with `tools/extract-messages.sh` into
`po/plasma_applet_io.github.kal_thor.tessera.pot`. Copy it to
`po/<language>/plasma_applet_io.github.kal_thor.tessera.po`, translate, and send a pull
request; the build compiles and installs every `.po` file it finds.

## Licence

GPL-2.0-or-later. See [LICENSE](LICENSE).

Tessera is an independent project and isn't affiliated with KDE e.V.
