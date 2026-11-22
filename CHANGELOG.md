# Changelog

All notable changes to Tessera. Versions follow [Semantic Versioning](https://semver.org).

## [0.1.0] — 2026-11-22

First public release.

### Menu
- App list (alphabetical or by category, Recently added, Most used, descriptions),
  KRunner search, type-to-search, keyboard navigation everywhere.
- Side bar with Places, folders, Settings, Power and your own folders; reorder by dragging,
  gaps and stretches, side/bottom/split/compact layouts.
- Places panel like Kickoff's (places, devices, recent and frequent files, favourites).
- Popup you can resize from its edges, or full-screen mode (the panel stays visible).
- Follows the Plasma theme, or Tessera's own background (solid, glass, matte, satin, clear),
  highlight colour, fonts and sizes.
- Optional: Meta opens Tessera while Kickoff stays on the panel.

### Tiles
- Small, medium, wide and large tiles in named groups that move between columns.
- Folders: pop-up or inline, their own arrangement, width and height.
- Automatic or free placement; drag previews; keyboard moves (Ctrl+arrow swaps,
  Ctrl+Alt+arrow pushes) and resizing.
- Per-tile colour, picture, material and hidden name.
- Undo/redo (Ctrl+Z, Ctrl+Shift+Z), lock layout.
- Saved layouts, a layout per Activity, Kickoff favourites import, backup and restore.

### Live tiles
- Clock, weather (Open-Meteo), calendar (iCal links, `.ics` files, KDE calendars through
  Akonadi) and media (MPRIS).
- Any app or script can send live content as validated data (`tessera-feed` format v1,
  JSON Schema in `docs/`), by file, D-Bus or `tessera-ctl`.
- Launcher badges: counts and progress that apps publish, on tiles and in the app list.

### Pinning
- *Pin to Start* in Dolphin and on the desktop, drag from the task manager or the app list,
  `tessera-ctl pin`.
- An app's recent files on its right-click menu.
