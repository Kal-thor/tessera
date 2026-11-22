# Tessera: architecture and data schema (proposal for review)

Status: **draft, waiting for review**. Based on spikes 001–003 (see `spikes/*/README.md`).
Target: Plasma 6.8 / Qt 6.12 / KF 6.31, Wayland first.

Plugin ID: `io.github.kal_thor.tessera` (final; GitHub `Kal-thor/tessera`, the hyphen becomes `_`
as D-Bus names require). It's one CMake variable (`TESSERA_PLUGIN_ID`); D-Bus names are
`io.github.kal_thor.Tessera…`. Don't change it after release: installed widgets are keyed by it.

---

## 1. Decisions to confirm

| # | Decision | Proposal | Why |
|---|---|---|---|
| D1 | Packaging shape | **KPackage QML plasmoid + a separate compiled QML module** (`Tessera.Native`, installed to `/usr/lib/qt6/qml/Tessera/Native`; URI is independent of the GitHub username) | The QML stays inspectable and translatable the usual way. The Store package can detect the missing module and explain itself instead of crashing. Kickoff now compiles everything into one `.so`, but that would make the Store listing useless. |
| D2 | KDE Store listing | The Store entry is the **same QML package**. If the native module is missing or the wrong version, it shows an "Install the native component" card (with AUR, GitHub release and build-from-source links) and nothing else. | The Store can't install compiled parts. It must never fail silently. |
| D3 | Private Plasma APIs | **None needed.** Everything maps to public KF6 APIs (table in §3). There's still a `platform/` layer so swapping a backend touches one directory. | Meets the "Plasma update can't break the whole menu" requirement. |
| D4 | Built-in live tiles | **Clock** is a built-in feed (`tessera.clock`) generated inside the store and validated like any other feed, shown with the `glance` template. (Changed from "local template" so the clock goes through the same framework, as the spec asks.) **Weather, calendar and media** come from a separate `tessera-providers` user process that pushes feeds over D-Bus like any third party. | It proves the framework with our own tiles, and keeps network and Akonadi out of plasmashell. |
| D5 | Weather data source | Open-Meteo (no API key; location set in settings or by city search) | No key management, free for non-commercial use. **Approved.** |
| D6 | "Width snaps to whole tile columns" | **Setting `snapUnit`: `group` (default; one 6-cell group column, like the original) or `cell` (one small-tile cell).** `PopupSizer` takes a step size and offset, so both modes use the same code. In `cell` mode the tile area reflows groups that don't fill a whole group column (the leftover cells become extra margin, or a narrower last column when free placement is off). | Group snapping matches the original. Cell snapping is kept open on request. Decide the default after trying both in M2. |

## 2. Process and module layout

```
plasmashell (process)
 └─ Tessera applet (QML, KPackage)
     ├─ ui/            main.qml, MenuShell, Rail, AppList, AlphabetGrid, Search,
     │                 TileArea, TileGroup, Tile, FolderBand, FolderOverlay,
     │                 templates/ (Text, Counter, Image, Peek, List, Clock, Weather,
     │                 Calendar, Media), config/
     └─ import Tessera.Native   (C++ QML module, libtesseranative.so)
          core/        (no Plasma deps, unit-tested)
            TileLayoutEngine   reflow, free placement, folder band, hit-testing
            LayoutDocument     in-memory tree + versioned (de)serialisation + migrations
            FeedValidator      live-tile JSON validation → immutable FeedSnapshot
          services/
            LayoutStore        async load (QtConcurrent), QSaveFile writes, backups
            TileModel          QAbstractItemModel over groups/tiles/folders (stable rows)
            LiveTileStore      feed id → snapshot, rate limiting, expiry
            FeedFolderWatcher  ~/.local/share/tessera/feeds/*.json
            DBusService        io.github.kal_thor.Tessera (Pin, PushFeed, ClearFeed, …)
            PopupSizer         column snap on the AppletPopup QWindow (spike 001)
          platform/    ← the only place that talks to Plasma/KDE
            AppSource          KService + KSycoca (apps, install/remove signals)
            SearchSource       KRunner::ResultsModel
            UsageSource        PlasmaActivitiesStats (most used, recent docs)
            Launcher           KIO::ApplicationLauncherJob / OpenUrlJob
            SessionActions     SessionManagement (libkworkspace6: lock, logout, sleep, …)
            UserInfo           KUser + AccountsService avatar

tessera-ctl (CLI)            pin/unpin/push-feed/export/import. Used by the service menu
tessera-providers (daemon)   weather / calendar / media → PushFeed over D-Bus
                             (D-Bus-activated user service, exits when idle)
/usr/share/kio/servicemenus/tessera-pin.desktop
```

Rules:
- `core/` has no QML or Plasma includes, so it can be unit-tested headless.
- Third-party data never runs code. Feeds are data rendered by a fixed set of QML
  templates. No `Loader { source: <feed value> }`, no rich text (`Text.PlainText`
  everywhere for feed strings), no remote URLs.
- Process-wide singletons (D-Bus service, LiveTileStore, AppSource) are shared by all
  Tessera applets in plasmashell. Each applet has its own layout.

## 3. Feature → API map (all public)

| Feature | API | Stability |
|---|---|---|
| Popup, resize, size memory | `PlasmoidItem` fullRepresentation in `AppletPopup`, `popupWidth/Height` config | public libplasma |
| Meta key | metadata `"X-Plasma-Provides": ["org.kde.plasma.launchermenu"]` → `ShellCorona::activateLauncherMenu` | public convention (same as Kickoff). Only the first launcher on the active screen gets it, so we replace Kickoff instead of sitting next to it |
| Popup ready instantly | `PlasmoidItem.preloadFullRepresentation: true`, layout loaded at applet init | public |
| Drag-hover opens popup | `PlasmoidItem.expandedOnDragHover` | public |
| App list, install/remove | `KService`, `KApplicationTrader`, `KSycoca::databaseChanged` | KF6 |
| Recently added | Our own first-seen timestamps per storage ID (`state.json`). Apps that appear within 7 days are "new". The first run seeds everything as old | ours |
| Most used | `PlasmaActivitiesStats` (`applications:` agent, scored) | public lib |
| Search (apps, files, settings, calculator) | `KRunner::ResultsModel` | KF6 public |
| Launch | `KIO::ApplicationLauncherJob`, `KIO::OpenUrlJob` | KF6 |
| Power / session | `SessionManagement` (libkworkspace6) | public, shipped by plasma-workspace |
| Accent, light/dark | `Kirigami.Theme.highlightColor`, `backgroundColor`, `textColor` | public |
| Reduced motion | `Kirigami.Units.longDuration === 0` (Plasma's "Animation speed: Instant") and our own "flip animations" switch | public |
| Pin from Dolphin and desktop | KIO service menu → `tessera-ctl pin` | public |
| Pin from task manager | **drag only** (right-click can't be extended; spike 003) | — |
| Pin from Dolphin and the desktop | **right-click → Pin to Tessera** (KIO service menu `tessera-pin.desktop` → `tessera-ctl pin %U` → D-Bus) | done |

## 4. Layout schema v1

File: `~/.local/share/tessera/layouts/<layoutId>.json`. `layoutId` is a UUID stored
in the applet's config, so two Tessera instances don't share or overwrite a layout, and
deleting the widget keeps the file for recovery.

```json
{
  "format": "tessera-layout",
  "version": 1,
  "generator": "tessera 1.0.0",
  "modified": "2026-11-01T23:59:00Z",
  "groups": [
    {
      "id": "6f1c…",
      "title": "Productivity",
      "column": 0,
      "tiles": [
        { "id": "a1…", "type": "app", "app": "org.kde.dolphin.desktop",
          "size": "medium", "pos": [0, 0] },
        { "id": "b2…", "type": "app", "app": "org.kde.konsole.desktop",
          "size": "small", "pos": [2, 0], "color": "#2a6f97" },
        { "id": "c3…", "type": "folder", "title": "Dev", "size": "medium", "pos": [4, 0],
          "children": [
            { "id": "d4…", "type": "app", "app": "org.kde.kate.desktop", "size": "medium" },
            { "id": "e5…", "type": "folder", "title": "Tools", "size": "medium",
              "children": [ { "id": "f6…", "type": "url", "url": "file:///home/user/Projects",
                              "title": "Projects", "size": "small" } ] }
          ] },
        { "id": "g7…", "type": "live", "template": "clock", "size": "wide", "pos": [0, 2],
          "options": { "seconds": false } },
        { "id": "h8…", "type": "live", "feed": "tessera.weather", "size": "medium", "pos": [4, 2] }
      ]
    }
  ]
}
```

Field rules:
- `type`: `app` | `url` (file, folder or web URL) | `folder` | `live`. App tiles also
  show a feed if one exists whose id is the app's storage ID minus `.desktop`
  (for example `org.kde.dolphin`). That's how apps light up their own tile.
- `size`: `small` 1×1 | `medium` 2×2 | `wide` 4×2 | `large` 4×4 (cells). Nothing else is
  allowed in v1.
- `color` (optional): `#rrggbb`, stored lowercase. Absent = Plasma accent colour.
- `image` (optional): background picture, an absolute local file path. URLs and relative
  paths are rejected on set and dropped on load, so nothing is fetched over the network
  inside plasmashell. A missing file falls back to the colour.
- Group `width` (optional, default 6): cells, 1–24, raised on load and after every
  operation to fit the group's widest tile. Written only when not 6. Columns are as wide
  as their widest group. `pos` x is clamped to 0–23 on load and to the group's width when placed.
- Folder `arrange` (optional): `auto` | `manual`; absent = same as the menu's setting.
- Folder `width` (optional): columns the folder's tiles are laid out in (clamped to the widest tile inside … 24); absent = the group's width. May be wider than the group: while open inline, the group shows that wide.
- Folder `height` (optional): rows the folder shows at least (empty rows to place tiles in; clamped to the tallest tile inside … 24); absent = fit the tiles.
  Manual folders keep their tiles' `pos` (gaps allowed); automatic ones reflow at the
  group's width. A group is always at least as wide as the widest tile inside its folders.
- Folder `title`: the folder's name (empty = unnamed; the UI then shows the app count
  unless that's turned off).
- `under` (optional, Automatic arrangement): id of a tile earlier in the same group. Reflow
  places this tile directly below that one, lined up with its left edge (shifted left if it
  wouldn't fit), and the group grows. If the anchor is missing or comes later in the list,
  the tile flows normally. Any ordinary move clears it; a folder made from a stacked tile keeps it.
- `pos`: `[x, y]` cell position in the group. **Always stored.** Reflow mode treats array
  order as the source of truth and rewrites `pos`. Free mode uses `pos`. Switching modes
  never loses anything.
- `color`: optional `#rrggbb`. If missing, the tile uses the accent colour. `image`:
  optional absolute local path, copied into `~/.local/share/tessera/images/` on assignment
  so the tile survives the original being deleted.
- `liveEnabled`: optional bool (default true). The "Turn live tile off" switch.
- Folders: `children` uses the same tile schema and can nest to any depth in storage.
  The **nested folders** setting only changes display and editing. One-level mode shows
  a flattened view (spike 002) and refuses to create new nesting. It never changes the tree.
- Missing apps: the tile stays in the file. The UI shows "Not installed" with an Unpin
  action. If the app is reinstalled, the tile comes back.

Groups: `"column": n` (0-based) picks the display column; groups in one column stack
top to bottom in array order, each sized by its tiles. If the popup is narrower than a
group's column, the group shows in the last visible column. Its stored column is kept,
so it returns when the popup is wider. `title` is optional (shown as "Name group" on
hover). Empty groups (named or not) and empty folders disappear automatically, and a folder left with one tile turns back into that tile. This is enforced in `LayoutDocument::pruneEmpty()` after every operation and on load.

### Storage guarantees
- Load happens off the GUI thread at applet init. The popup shows the cached layout from memory.
- Writes: `QSaveFile` (temp file, fsync, rename), debounced 500 ms. Before a write, the
  previous good file rotates to `.bak1…bak3`.
- If the file fails to parse or validate on load, try `.bak1`, then `.bak2`, then
  `.bak3`, then a starter layout, and show a notification saying which one was used.
  The bad file is kept as `.corrupt-<timestamp>`.
- Migrations: an ordered chain `v1→v2→…`, each a pure function on the JSON with fixture
  tests. A file from a *newer* version opens **read-only** with a banner and is never
  overwritten.
- Export = the same document plus `"settings": {…}` (tile and folder behaviour only, not
  window size). Import validates, migrates, regenerates IDs if they clash, and asks
  whether to replace or merge.

### Saved layouts and backups

A backup (`"format": "tessera-backup"`, version 1) wraps a layout plus the applet settings:
`{ format, version, created, name?, layout: {…layout schema…}, settings: {key: value} }`.
`name` is optional (plain text, at most 80 characters) and marks a saved layout. Saved layouts
are backup files in `~/.local/share/tessera/saved/<uuid>.json` (0600); `settings` is empty for
"tiles only". Reading validates like any backup: size, format, version, the layout, and
settings filtered to known-safe scalar/string-list values.

## 5. Live tile framework

### Feed schema v1 (`tessera-feed`, published as JSON Schema + docs + example script)

```json
{
  "format": "tessera-feed",
  "version": 1,
  "id": "com.example.mail",
  "template": "counter",
  "ttl": 3600,
  "badge": 3,
  "frames": [
    { "title": "Inbox", "count": 3, "text": ["Alice: Lunch?", "CI passed"] },
    { "title": "Next", "text": ["Standup 09:30"], "image": "/home/user/.cache/mail/avatar.png" }
  ],
  "flipInterval": 8,
  "accentOverride": null
}
```

- Templates v1: `text`, `counter`, `image`, `peek` (image ↔ text), `list`. Built in, with
  no feed: `clock`. Provider-fed: `weather`, `calendar`, `media`. Each template lists
  which fields it reads, and each tile size has its own fixed layout.
- Inputs: the folder `~/.local/share/tessera/feeds/<id>.json` (write to a temp file,
  then rename), or D-Bus `PushFeed(id, json)` / `ClearFeed(id)`.

### Validation (FeedValidator, C++, fuzz-tested)
- Size limit 64 KiB before parsing. Nesting depth ≤ 6. Only known keys (unknown ones are
  dropped and a warning is logged once per feed). Strings are trimmed, given plain-text
  semantics, and capped at 200 chars (title 60). Up to 5 frames, up to 5 lines each.
  Ints are clamped. `flipInterval` ≥ 5 s. `ttl` is between 60 s and 7 d.
- `id` must match `^[A-Za-z0-9._-]{1,128}$` and the filename.
- `image`: absolute local path only (no `http:`, no `..`), regular file ≤ 2 MiB, loaded
  asynchronously with `sourceSize` limited to the tile size. Anything else drops the field.
- Rate limit: one update per second per feed, 200 feeds total. Excess is dropped with a
  log entry.
- On any failure the previous good snapshot stays. Nothing is thrown into QML. The
  validator returns `FeedSnapshot` or an error and never touches UI state directly.

### Rendering
- `Tile.qml` picks a template from a **fixed map** and never loads a path supplied by a feed.
- Flip: a 3D-rotation `Flipable` between frames. Turned off when the setting is off or
  `Kirigami.Units.longDuration === 0`. In that case a cross-fade is used, or an instant
  switch if animations are off completely.
- Live tiles only animate while the popup is visible (saves battery).

## 6. UI structure notes
- Rail: `ToolButton`s with `Accessible.name`. On hover it expands to an overlay with
  labels after 400 ms (no layout jump).
- App list: a `ListView` with `section.property: "letter"`. Clicking a section header
  swaps in `AlphabetGrid` (the 26 letters plus `#` and `&`). Letters with no apps are
  disabled. Recently Added and Most Used sit at the top (they can be hidden in settings).
- Type-to-search: key events in the popup root that aren't navigation or shortcuts go to
  the search field. The results view replaces the app list and tile area until the
  search is cleared.
- RTL: `LayoutMirroring` mirrors the whole popup, including the tile grid. Tile `pos` is
  stored logically (start-relative), so layouts carry over between LTR and RTL.
- Keyboard: Tab cycles rail → list → tiles. Arrows move inside each. Enter launches.
  Menu/Shift+F10 opens the context menu. Every drag action has a keyboard version.
  Tiles: Ctrl+arrow reorders (Automatic) or swaps with the tile in the way (Manual,
  `LayoutDocument::nudgeTile`); Ctrl+Alt+arrow pushes instead (Manual). At a group's or
  folder's edge Ctrl+arrow crosses into the next group / out of the folder; Ctrl+Alt stops.
  Group titles: Up from a group's top row, Ctrl+arrows move the group.
  Ctrl+Z / Ctrl+Shift+Z / Ctrl+Y: undo/redo (`LayoutStore` document stacks, 50 steps, session only;
  the search box only passes them on when it has no text change of its own to undo).

## 7. Tests (automated)
- `tests/core/tst_layoutengine`: reflow alignment, free-mode collisions, folder band,
  invariants (no overlap, same set of leaf tiles) over random operation sequences.
- `tests/core/tst_layoutmigration`: fixtures `v1/*.json` and every future version,
  corrupt and truncated files, files from a newer version, round trips.
- `tests/core/tst_feedvalidator`: a table of malformed inputs, oversized and deep JSON,
  bad paths, plus a libFuzzer target built with `-DTESSERA_FUZZ=ON`.
- `tests/qml/`: QtQuickTest for TileGroup drag and drop (ported from spike 002).
- Manual checklist per milestone in a real session, using `tools/vinput.py` for repeatable input.

## 8. Milestones (each one usable)
1. **M1**: applet, Meta key, rail, A–Z list plus alphabet grid, KRunner search, column-snap resize.
2. **M2**: static tiles, 4 sizes, groups (edit headers, drag), reflow and free mode, colour, image, unpin, pin from the list, LayoutStore v1.
3. **M3**: folders (inline, overlay, nesting setting).
4. **M4**: live tile framework, `tessera-ctl push-feed`, schema docs and example script. Then clock, then `tessera-providers` (weather, calendar, media).
5. **M5**: settings UI, first-run starter layout, import/export, service menu plus `tessera-ctl pin`.
6. **M6**: CMake install, translations (`Messages.sh`), AUR `PKGBUILD`, Store package with a "native component missing" card, screenshots and listing text (no Microsoft names or assets).

## Folder display modes
One data model for all modes. `TileModel` gives each folder `children` (all tiles inside,
nested ones flattened; used by one-level mode and previews) and `items` (direct contents
with stored positions; used when nesting is on). `TileArea.contentsOf(f)` picks one by
the `nestedFolders` setting. Top-level folders open inline (`openFolderId`) or in the
pop-up (`popupPath`, setting `folderOpenMode`); subfolders always use the pop-up, and
`popupPath` is the Back stack. The pop-up is hit-tested before the groups; dragging out
of it hides it until the drop.

## Tile size
`Metrics.tileScale` (config `tileScale`, percent 70–150) multiplies the cell; everything
else (tile sizes, groups, folders, icons) derives from the cell. `PopupSizer.scale` keeps
the popup's unit count (tile columns) across a scale change by resizing the window
(signal `rescaled`). Plasma saves the popup width in pixels, so: the first scale
assignment is the starting value; a change before the popup's first layout converts the
saved width with the old unit. The single-cell "fill to width" rule only runs after a
resize by the user, never after a rescale.

## Right-to-left
`TileArea.mirrored` (from `LayoutMirroring`). The tile canvas (`flow`, the folder pop-up
grid) gets an `xScale: -1` transform; tiles, group headers and the "New group" label get
one more, so they read normally. Hit tests use `mapFromItem`, which goes through the
transforms, so all drag maths stays in logical cells. Keyboard: focus moves use on-screen
rectangles (already visual); Ctrl+arrow moves convert the visual direction with
`logicalDir()`.

## Pixel snapping
`Metrics.dpr` (window device pixel ratio). `cell`, `cellGap` and `groupGap` are whole
physical pixels (`px()`), so tile edges share one sub-pixel phase at any scale.

## Live tiles (as built)
- `core/feedvalidator`: schema v1 rules; `isValidFeedId`, `feedIdForApp`. Templates: text,
  counter, image, peek, list, glance (added: one big value plus captions).
- `services/livetilestore`: process-wide store. Sources: folder (`QFileSystemWatcher` on the
  directory and each file, 150 ms debounce, size checked before reading), D-Bus, built-ins.
  Updates within 1 s of the last one are kept as pending and applied when the second is up
  (the newest wins). `feed()` hides stale data immediately; a 30 s sweep removes it.
  Built-ins are reference-counted by `LiveFeed` subscriptions and tick on the minute.
- `services/livetiles`: `LiveTiles` (QML singleton; `start()` once per process from
  FullRepresentation; `push`/`clear` for tests) and `LiveFeed` (one tile's view).
- Layout: `type: live` tiles have `feed`; `liveEnabled: false` is the off switch. Live tiles
  whose feed id is invalid are dropped on load (they could never show anything).
- `LiveFace.qml`: two frames flipping around the X axis; each template shows only the lines
  that fit above the name strip. `glance` joins the captions that don't fit into the last line.

## tessera-providers (as built)
`src/providers/`: `weather.*` and `media.*` are pure functions (fixture-tested, no
network). `providers.*` holds `TesseraLink` (subscriptions, weather place, push/clear),
`WeatherService` (QNetworkAccessManager, 20 s timeout, 256 KiB cap, backoff),
`MediaService` (MPRIS via PropertiesChanged and NameOwnerChanged, 250 ms debounce,
art cache) and `ProvidersDBus`. `main.cpp` runs only the services that tiles need,
quits after 5 idle minutes, and re-sends when Tessera restarts. Tessera's side lives in
`LiveTileStore` (provider subscriptions, weather place, `providerFeedWanted`) and
`LiveTiles` (activation, a restart watcher limited to 5 per 10 min, `PlaceSearch`).
The weather place is stored in the applet's config (cfg_weather*); the applet hands it to
the store, and the provider reads it over D-Bus. There's no second config file.

## Calendar (as built)
`providers/calendar.*` (KCalendarCore: `ICalFormat::fromRawString` into a
`MemoryCalendar`; `OccurrenceIterator` from now−7 days to the end of day +7, so recurrences,
EXDATE and RECURRENCE-ID are KDE's code, not ours). `core/calendarsource.*`: which sources
are allowed and how they're named. It lives in core, so plasmashell can validate and name
sources without loading KCalendarCore. `CalendarService`: sources and backend come from
Tessera (`CalendarSettings()` / `CalendarSettingsChanged`); last good parse per source;
QFileSystemWatcher for files (re-added after editors replace them); 15-min refresh; feed
recomputed every minute, pushed only when it changes.
Settings: `calendarBackend` (ics|akonadi), `calendarSources` (StringList) in the applet
config. `LiveTiles.akonadiAvailable` comes from `TESSERA_HAVE_AKONADI` (tessera-config.h).
KDE calendars: CMake option `TESSERA_WITH_AKONADI` (default ON; used when KPim6AkonadiCalendar
is found). `providers/akonadicalendars.*` links Akonadi into tessera-providers only (the
plasmashell plugin doesn't link it). `Akonadi::ETMCalendar` (events only, collection
filtering off = every calendar) is a KCalendarCore::Calendar, so `Calendar::upcoming/feed`
are reused unchanged. States Off/Starting/NoCalendars/Ready/Failed → `Calendar::messageFeed`
for the non-Ready ones; changes debounced 500 ms. Akonadi is started (ServerManager::start)
only while the backend is akonadi.
Pitfalls found live: `Akonadi::ServerManager::self()` registers a D-Bus name, so it must not be
touched before tessera-providers has taken its own (it's created lazily in `start()`); and
Akonadi jobs hold `QEventLoopLocker`s, so `main` sets `setQuitLockEnabled(false)` (else the app
quits when the last job ends).
Dependency: KF6CalendarCore (Arch package `kcalendarcore`, about 2.6 MB). It's needed by the
providers only.

## Pinning from outside (as built)
`kio/servicemenus/tessera-pin.desktop` (all files and folders; Dolphin and the desktop's Folder
View both read KIO service menus) runs `tessera-ctl pin %U`. `tessera-ctl` (src/ctl) turns the
arguments into URLs (`core/ctlargs`: existing paths, http(s)/file URLs, app ids → applications:)
and calls `io.github.kal_thor.Tessera /Tessera Pin(as) → as`. `PinService` hands that to the
TileModel that was active most recently: the panel button's model at start-up, then the menu's
model each time it opens. Each Tessera has its own layout, so pins go to the one you used last.
Pinning goes through the same `pinDropped` as drag-and-drop: apps de-duplicate, at most 50 items,
anything else is rejected. Task manager: right-click can't be extended (spike 003), so pin by
dragging. Not hacked around, as the spec asks.
`tessera-ctl push-feed <id> <file|->`, `clear-feed`, `feeds`: the live-tile D-Bus API for scripts.

## Tile styles and hidden names (as built)
Layout JSON per tile: `"style"` (solid|glass|matte|satin; absent = the menu's `tileStyle`
setting) and `"showName": false`. Unknown values are ignored. `Tile.qml`: `effectiveStyle`.
- Glass: tile colour at 30–50% alpha, white frost at 2–28% (`glassClarity`), a top sheen and a
  1 px bright edge. The tile transparency slider doesn't apply. The name colour is picked by
  contrast against an estimate of the surface (`surfaceColor`: theme background + tint + frost).
- Matte: a 96 px tiled grain PNG (`images/grain.png`, ≤10% alpha), masked to rounded corners.
  No hover gradient.
- Satin: a Shapes `LinearGradient` corner-to-corner on a `PathRectangle`; opacity 0.7 → 1 on hover.
Glass can't blur what's behind the tile. Only KWin blurs behind the whole popup, and only
when the Plasma theme makes the popup background translucent. With an opaque popup
background, glass shows that background.
Pin label: `pinLabel` (start|tessera). DropPinner calls `Launcher.setPinMenuLabel`, which writes
`~/.local/share/kio/servicemenus/tessera-pin.desktop` (`Ctl::writePinServiceMenu`: only the two
fixed labels, written only on change, executable). A user file of the same name overrides the
packaged one.

## Launcher look (as built)
`platform/popupframe.*` (`PopupFrame`) is the only code that touches the popup window. With
Custom chosen it sets the window's public `backgroundHints` property to NoBackground
(restoring the original value afterwards). It calls `KWindowEffects::enableBlurBehind` with
the rounded shape and sets an input mask, so clicks on the shadow pass through. If a future
Plasma's popup lacks that property, `supported` is false and Tessera keeps the theme frame.
`LauncherBackground.qml` draws it (RectangularShadow and the style layers). In
FullRepresentation, everything sits in `body`, inset by the shadow margin; PopupSizer's
chrome and the preferred height include it.
Colours: Plasma's Kirigami theme ignores custom colours unless the scope sets
`Kirigami.Theme.inherit: false`, so `body` does that. Its text colour flips to dark or light
when the theme's text has contrast below 4.5 on the chosen background. Tiles reset their own
theme so monochrome icons follow the tile's text colour. The highlight colour can't recolour
Plasma's SVG highlights or KSvg frames, so `HighlightOverlay` hides the control's
background and draws the colour itself (app rows, search results, rail buttons). The
search box border and tile outlines use `highlightOverride` directly. Tiles' default
colour stays the theme accent (`metrics.accentColor`).

## Places panel and bar spacers (as built)
`platform/placessource.*` (`PlacesSource`) wraps KIO's public `KFilePlacesModel` (the list Dolphin shows), so places, network locations and drives follow Dolphin, including bookmarks added there. It groups rows into places/network/devices and skips hidden rows and the recent/search/tags shortcuts. `open(id)` mounts a drive first (`requestSetup`, then opens on `setupDone`); `eject(id)` ejects or tears down. `sanitizeFavorites` keeps at most 50 unique valid URLs and drops javascript:/data:/about:. `platform/fileusagemodel.*` (`FileUsageModel`) uses PlasmaActivitiesStats `Url::file()` queries (RecentlyUsedFirst / HighScoredFirst, current activity) and skips missing files and `.desktop` launchers. `PlacesPanel.qml` only signals open/pin/eject/favourite edits; FullRepresentation acts on them, so tests never open anything. It replaces the list and tile area while shown, and typing starts a search as usual. Config: `placesSections`, `placesFavorites`.
Bar layout (`BarSettings.qml`) rows are actions or spacers (`gap-N`, `stretch-N`, at most 20). Rail computes `slots` (id → position and size): fixed items plus gaps, and the free space split between stretches. With no stretch, the side bar keeps its actions at the far end (the original look) and the bottom bar packs them at the start. While dragging, the dragged item leaves the sequence and a same-size placeholder sits at the drop target. The other items animate to their new slots and a ghost icon follows the pointer. One rail-level DropArea per bar handles drops, including across split bars.

## Floating popup (as built)
`PopupFrame.floating`/`gap` set the popup window's public `margin` property (PlasmaQuick::PopupPlasmaWindow: the gap a floating panel's popups use). With a margin, Plasma also turns on all four frame borders, so the theme frame gets rounded corners on every side. The shell's CompactApplet binds `margin` to the panel's floating hint. If that re-evaluates, PopupFrame notes the shell's new value and puts the gap back; turning the option off restores the shell's latest value. A window without `margin` leaves `floatSupported` false and nothing changes. With the custom background, the shadow margin is subtracted from the gap, so the visible gap matches the setting (the gap can't be smaller than the shadow).
