# Tessera roadmap

Status key: ✅ done · 🟡 partly done · ⬜ not started

## M1: menu shell, app list, search (🟡)
- ✅ Panel applet, popup, rail, A–Z list with letter headers, Recently added, Most used
- ✅ Type-to-search through KRunner (apps, settings, calculator). Right-click menus on results
- ✅ Edge resize with column snapping (group or cell), size remembered
- ✅ "App list starts hidden" option (≡ shows it)
- ✅ Meta key: Settings → General → "Meta key: Opens Tessera" moves Meta from Plasma's "Activate Application Launcher" (which opens the first launcher Plasma *created*, not the first in the panel) to Tessera's own widget shortcut; off gives it back. Kickoff and Alt+F1 untouched
- ✅ Mouse alphabet jump: fixed header anchoring overriding jumps; verified A header → K → Kate at top in the real session
- ✅ Keyboard + screen reader, checked through the live AT-SPI tree (`tools/a11y-dump.py`, `tools/a11y-focus.py`): every interactive item named; Tab cycles rail ↔ list ↔ tiles skipping hidden parts; the rail is one Tab stop with Up/Down; list Down walks Recently added → Most used → A–Z; search field announces the top result
- ✅ Real-session checks: panels on other edges, RTL, fractional scaling (see "Edges, RTL, fractional scaling" below)

## M2: static tiles, groups, resizing (✅)
- ✅ Pin and unpin (list, search, tiles). Four tile sizes. Auto and manual arrangement
- ✅ Drag to reorder or place. Named, movable groups stacked in columns. "New group" drop spots
- ✅ Empty groups and folders remove themselves. Layout file v1 with atomic saves and backups
- ✅ **Drag-to-pin** from the app list, search, task manager, Dolphin and the desktop, including several items at once; `.desktop` files (also symlinks/copies) resolve to the installed app id
- ✅ Only the nearest "New group" target is drawn during tile drags; hidden targets cannot accept the drop. Icons scale with the tile: Small fills it, Medium/Wide 65% of the height, Large 50%; folder previews scale the same way (62% on Large).
- ✅ Per-tile colour (accent default, 10 presets, custom picker) and background image (local file, decoded at tile size, falls back to the colour if missing)
- ✅ Keyboard: arrows move between tiles (spatial), Ctrl+arrows move the focused tile (reorder in Automatic; in Manual swap with the tile in the way, Ctrl+Alt+arrows push), Ctrl+= / Ctrl+− resize; folders and groups below
- ✅ Tile appearance settings (Settings → Tiles): background opacity 20–100%, corners Square/Slightly rounded/Rounded/Very rounded, name over the icon (larger icons)
- ✅ Group widths: each group stores its width (default 6, up to 24 cells, never narrower than its widest tile). Drag a tile past a group's right edge to widen it (it grows while you hover, like dropping below makes it taller); right-click a group header → Group width; in single-cell mode, resizing the menu widens or narrows the right-most column's groups. Groups stay side by side
- ✅ Single-cell mode packs tiles to single cells in Automatic arrangement (no gap beside Medium tiles); whole-group mode keeps the 2×2 blocks
- ✅ Drop a tile below another tile (Automatic arrangement): the hovered group grows by the dragged tile's height, an outline shows where it lands, and the tile is saved as stacked under that tile
- ✅ Option to hide the shaded band behind names when names are drawn over icons
- ✅ Live reorder preview: in Automatic arrangement, tiles slide to where they'd end up while you drag (computed by the native core with the real reflow, so the preview always matches the drop; follows reduced-motion; Manual mode keeps the cell outline)

- ✅ Tile size (Settings → Tiles, 70–150%): scales every tile, folder and group; the menu keeps its number of tile columns and resizes with them

## M3: folders (✅)
- ✅ Drop onto a tile to make a folder, mini preview, opens inline and pushes tiles down
- ✅ Rename folders (right-click → Rename folder…, inline field; the name replaces the app count). Option to hide the count on unnamed folders
- ✅ Tiles inside folders are arranged like groups: reorder (Automatic) or place at any cell with gaps (Manual), by mouse or Ctrl+arrows; the open folder grows while you drag over it. Right-click a folder → Arrange tiles: Same as the rest of the menu / Automatic / Manual
- ✅ Folders have their own width like groups: right-click → Folder width, or drag a tile past an open folder's right edge. Folder height too: right-click → Folder height keeps empty rows; drag a tile below the bottom to grow it. No spare row under open folders: they grow only while a tile is pulled down to the bottom edge
- ✅ Settings → Tiles: "Folders open: in place / as a pop-up" and "Allow folders inside folders" (subfolders open as a pop-up with Back; turning nesting off shows their tiles flattened, nothing lost). In one-level mode, dropping onto a tile inside a folder no longer creates a hidden subfolder.

## M4: live tiles (🟡)
- ✅ Framework: watched JSON folder plus D-Bus push, validation, flip animation (respects reduced motion)
- ✅ Versioned feed schema, docs and an example script
- ✅ Clock, weather, calendar (links/.ics or KDE calendars) and media tiles on the same framework

## M5: settings, first run, import/export (🟡)
- ✅ First-run starter layout (Productivity, Web, Media, plus clock and weather)
- ✅ Layout import/export
- ✅ "Pin to Start" in Dolphin and on the desktop (service menu plus `tessera-ctl`)

## M6: packaging and release (in progress)
- ✅ Final plugin id `io.github.kal_thor.tessera` (GitHub Kal-thor/tessera); privacy audit of the published files; README, LICENSE (GPL-2.0-or-later), CHANGELOG
- ✅ Translations: `Messages.sh` + `tools/extract-messages.sh` → `po/plasma_applet_io.github.kal_thor.tessera.pot` (551 strings; QML, native module, core backup errors, live-tile text); `ki18n_install(po)` installs any `po/<lang>/*.po`
- ⬜ First commit and push; AUR package; KDE Store listing with the "native part missing" card; screenshots for the README
- ⬜ Not translated: `tessera-ctl` command-line messages; technical detail appended to "layout is damaged" errors
- ✅ Full-screen mode (Settings → General or the side bar's Full Screen button; the panel stays visible)
- ✅ Layouts per Activity (Settings → General; a new Activity starts empty)
- ✅ Import Kickoff favourites (apps, files and folders, Kickoff's order) as a new "Favourites" group: Settings → Saved layouts or right-click → Layouts ▸
- ✅ Recent files on an app's right-click menu (list and tiles; also matches apps that report their program path); badges: unread counts and progress apps publish (Unity LauncherEntry), on tiles and list rows
- ✅ Saved layouts: right-click empty space → Layouts ▸ (load, Save Current Layout As…, Manage…); Settings → Saved layouts (rename, delete, export, import any backup); tiles only or with settings; loading is undoable
- ✅ Lock layout (right-click empty space or Settings → General): no moving, resizing, unpinning or dropping by accident
- ✅ Undo / redo of layout changes: Ctrl+Z, Ctrl+Shift+Z / Ctrl+Y, and right-click empty space → Undo / Redo (50 steps, this session)
- ✅ Manual placement keys: Ctrl+arrow swaps with the tile in the way (all directions), Ctrl+Alt+arrow pushes it along
- ✅ Keyboard: Ctrl+arrows move tiles between groups and out of folders (Ctrl+Down past the last group starts a new one), Move to folder in the tile menu, group titles reachable by arrows and moved with Ctrl+arrows; Tile keyboard focus: Tessera outline | Theme
- ✅ Third "Buttons and rows" style, Theme highlight: shared theme frames (viewitem rows, toolbutton bar). Earlier note: a third "Buttons and rows" style that keeps the Plasma theme's artwork through one shared highlight per area (measured cheap: ~+5 ms per open). Skipped for now because Breeze's hover artwork is barely visible; worth it for users of themes with distinctive buttons.

---

## Accepted additions (from ExplorerPatcher's Start menu and Win+X features)

| # | Feature | How it maps to Plasma | Milestone | Status |
|---|---|---|---|---|
| P1 | **Power-user menu** (Win+X style): right-click the panel button for Apps, Power settings, System info, Disks, System Monitor, Terminal, File manager, Settings, Run (KRunner), and a Shut down / sign out submenu | Applet context menu (`Plasmoid.contextualActions`); the user's default terminal and file manager | M2 | ✅ (power actions are a flat section: Plasma's applet menu can't take QML submenus) |
| P3 | **Number of Most used apps**: setting (0–15) | `MostUsedModel.limit` | M5 | ✅ (1–15, Settings → General) |
| P5 | **Start button icon**: icon picker plus bundled original (non-Microsoft) glyphs, and an optional text label | Applet icon config | M5 | ✅ (icons, palettes, custom icon, and a panel button label on horizontal panels) |
| P7 | **Choose which folders appear on the rail**: Downloads, Music, Videos, Home, Network, File manager, plus custom | Rail model in config | M5 | ✅ (Downloads, Music, Videos, Home, Network, File manager — hidden until turned on — plus up to 20 of your own folders) |
| P8 | **Settings import/export** alongside layout export | Applet config included in the export file | M5 | ✅ |

Considered and not planned: P2 (open on All apps), P4 (open at login), P6 (default power action).
Documentation only: opening on the monitor with the cursor (Plasma already does this with one
Tessera per screen's panel); a centred menu isn't possible because the panel positions the popup,
so the workaround is to put the widget in the panel centre.

Not taken from ExplorerPatcher: taskbar style and combining, tray flyouts, clock seconds, auto-hide, Alt+Tab styles, File Explorer changes, and rounded corners. These are panel, KWin or Dolphin features that Plasma configures natively, or they're outside a start menu widget.

### Edges, RTL, fractional scaling (checked)
- ✅ Top / left / right / bottom panels: popup attaches to the panel, nothing clipped.
- ✅ RTL: the tile canvas is mirrored (first group next to the rail, first cell on the right); text reads normally; drag and Ctrl+arrows follow what you see.
- ✅ Fractional scaling: cell and gap sizes snap to whole physical pixels. Known: at 125% every edge sits 0.3 px off the pixel grid (from the popup frame's position, set by Plasma), so edges are very slightly soft. Gaps are even.

## M4 live tiles (in progress)
- ✅ Framework: `FeedValidator` (core, fuzz-tested), `LiveTileStore` (feeds folder, D-Bus `io.github.kal_thor.Tessera /LiveTiles`, 1 update/s per feed coalesced, 200 feeds, ttl expiry), `LiveFeed`/`LiveTiles` QML types, `LiveFace.qml` with fixed templates (text, counter, image, peek, list, glance), flip / cross-fade / instant, badge, "Turn live tile off", screen reader text.
- ✅ Published: `docs/LIVE-TILES.md`, `docs/tessera-feed.schema.json`, `docs/examples/live-tile-demo.sh`.
- ✅ Clock: built-in feed `tessera.clock` through the same validator and store ("Add a clock tile" on the tile-area right-click menu).
- ✅ `tessera-ctl push-feed` (with M5's `tessera-ctl pin`)
- ✅ `tessera-providers` (separate process, D-Bus activated, quits when idle, restarted if it stops): weather (Open-Meteo, approved), media (MPRIS, cover art). Settings → Tiles: weather place (city search) and temperature units.
- ✅ Clear tile colour (faint colourless glass pane, sheen and persistent edge); None retains the backgroundless icon/name with hover feedback.
- ✅ Launcher look (Settings → Appearance): Plasma theme (default) or Custom: Solid/Glass/Matte/Satin/Clear, colour, opacity, rounded corners, picture, blur, shadow. Also side bar and app list background colours, search box corners and colour, and a highlight colour.
- ✅ Launcher sizes (Settings → Layout and typography): bar width, gaps and icon size, app list and search icon sizes, font size and installed font family.
- ✅ Float above the panel (Settings → Appearance → Position): the popup hovers a chosen gap away from the panel and screen edges.
- ✅ Icon: Flipping tile (default) and Tessera stone, each with a one-colour version; Custom = a theme icon or a picture file (Settings → General → Panel icon). Built-ins are a list in IconChoices.qml (add NAME.svg + NAME-symbolic.svg and one line). App icon installed to hicolor as io.github.kal_thor.tessera.
- ✅ Flipping tile colours: Graphite & blue (default), Breeze blue, Violet & blue, Sunset, or Custom (back and front tile colours). Presets are one line each in IconChoices.qml.
- ✅ Places panel (side bar → Places), laid out like Kickoff: a category list (Favorites while you have some, Computer, History, Frequently used) beside the chosen category's entries. Contents: Favorites (yours; hidden while empty), Dolphin's places, network locations, drives (mount on open, safely remove), recent and frequently used files; right-click: open containing folder, add/remove favourite, reorder favourites, Pin to Start. Sections chosen in Settings → Layout and typography.
- ✅ Bar spacers: fixed gaps and stretchy spacers (Edit bar menu or the Settings list); dragging shows the item's icon under the pointer while the others slide apart.
- ✅ Bar: side, bottom or split, 5 bar types (expanding rail, icons with tooltips, always show names, floating pill, compact bottom strip), right-click "Edit bar" drag mode and a Settings list (show/hide, side/bottom, up/down).
- ✅ Tile styles: Solid (default), Glass (Clear…Frosted slider), Matte (fine grain), Satin (diagonal sheen, brightens on hover). Set for the whole menu in Settings → Tiles; right-click a tile → Style to override it.
- ✅ Right-click a tile → Hide name / Show name (apps, folders, live tiles; live tiles use the space).
- ✅ **Pin to Start** (default, or "Pin to Tessera": Settings → Tiles) from the right-click menu in Dolphin and on the desktop; `tessera-ctl pin|push-feed|clear-feed|feeds`. Task manager: drag only (its menu can't be extended).
- ✅ Calendar from links and .ics files (KCalendarCore). Settings → Tiles → Calendar.
- ✅ Calendar from KDE calendars (Akonadi): `TESSERA_WITH_AKONADI` build option, all calendars, live updates, out of process
