# Tessera live tiles

Any app or script can put live content on a tile. You send **data**: JSON in the
`tessera-feed` format. Tessera draws it with a fixed set of templates. No code from a
feed ever runs inside Plasma, and anything malformed is rejected without affecting the
menu.

- Schema: [`tessera-feed.schema.json`](tessera-feed.schema.json) (JSON Schema, draft 2020-12)
- Example: [`examples/live-tile-demo.sh`](examples/live-tile-demo.sh)

## Which tile shows a feed

- **App tiles** show the feed whose id is the app's desktop file name without `.desktop`.
  For example, `org.kde.dolphin.desktop` shows feed `org.kde.dolphin`. That's how an app
  lights up its own tile: there's nothing to configure.
- **Live tiles** show one feed by id. Three are built in. Right-click an empty part of the
  tile area to add them:
  - **Clock** (`tessera.clock`), made inside Tessera.
  - **Weather** (`tessera.weather`), **Calendar** (`tessera.calendar`) and **Media** (`tessera.media`), made by
    `tessera-providers`. This is a separate program that sends its feeds over D-Bus, like any other app.
- Right-click a tile and choose **Turn live tile off** to keep it static. This setting is
  saved with the layout.

Small tiles keep their icon and show only the `badge`. Medium, wide and large tiles
show the frames.

## Sending a feed

### 1. A file

Write `~/.local/share/tessera/feeds/<id>.json`. The file name must match the feed's `id`.
To avoid Tessera reading a half-written file, write to a temporary file and rename it:

```sh
dir=~/.local/share/tessera/feeds; mkdir -p "$dir"
printf '%s' "$json" > "$dir/com.example.mail.json.tmp" && mv "$dir/com.example.mail.json.tmp" "$dir/com.example.mail.json"
```

Deleting the file removes the feed.

### 2. D-Bus

Tessera owns the service `io.github.kal_thor.Tessera` on the session bus, at object `/LiveTiles`, interface
`io.github.kal_thor.Tessera.LiveTiles`:

| Method | |
|---|---|
| `PushFeed(s id, s json)` | Validates and shows the feed. An invalid feed returns `org.freedesktop.DBus.Error.InvalidArgs` with the reason |
| `ClearFeed(s id)` | Removes the feed |
| `Feeds() → as` | The current feed ids |
| `SchemaVersion() → i` | The feed format version this Tessera reads (1) |

```sh
qdbus6 io.github.kal_thor.Tessera /LiveTiles io.github.kal_thor.Tessera.LiveTiles.PushFeed com.example.mail "$json"
```

The service name is provisional and will change with the final plugin id.

## Format (version 1)

```json
{
  "format": "tessera-feed",
  "version": 1,
  "id": "com.example.mail",
  "template": "counter",
  "ttl": 3600,
  "badge": 3,
  "flipInterval": 8,
  "accentOverride": null,
  "frames": [
    { "title": "Inbox", "count": 3, "text": ["Alice: Lunch?", "CI passed"] },
    { "title": "Next", "text": ["Standup 09:30"], "image": "/home/me/.cache/mail/avatar.png" }
  ]
}
```

| Key | Type | Rules |
|---|---|---|
| `format` | string | must be `"tessera-feed"` |
| `version` | number | must be `1`; other versions are rejected |
| `id` | string | `^[A-Za-z0-9._-]{1,128}$`; must match the file name or the D-Bus argument |
| `template` | string | `text`, `counter`, `image`, `peek`, `list` or `glance` |
| `ttl` | number | seconds the data stays valid, 60 to 604800 (default 86400). When it runs out, the tile goes back to static |
| `badge` | number | 0 to 999, shown in the corner on every tile size. Leave it out for no badge |
| `flipInterval` | number | seconds between frames, 5 to 300 (default 8) |
| `accentOverride` | string | `#rrggbb`. Reserved: accepted but not used yet |
| `frames` | array | 1 to 5 frames; extra frames are dropped |

A frame:

| Key | Type | Rules |
|---|---|---|
| `title` | string | up to 60 characters |
| `count` | number | 0 to 99999 (`counter`) |
| `text` | array of strings | up to 5 lines of 200 characters each |
| `image` | string | an absolute local path to a regular file of at most 2 MiB (`image`, `peek`) |
| `icon` | string | a theme icon name (`^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`), never a path. It sits beside the value (`glance`) or the title (`text`, `list`, `peek`). It's left out when the title's first word wouldn't fit beside it |

Frames with nothing usable in them are skipped. A feed with no usable frame is rejected.

### Templates

| Template | Shows | Fields |
|---|---|---|
| `text` | a bold title and lines (a single line wraps) | `title`, `text` |
| `counter` | a big number; on wide and large tiles, also the title and lines | `count`, `title`, `text` |
| `image` | the picture filling the tile, with the title over it | `image`, `title` |
| `peek` | frames with a picture show it; the others show text | `image`, `title`, `text` |
| `list` | a title and bulleted lines | `title`, `text` |
| `glance` | one big value (a time, a temperature) and caption lines. Captions that don't fit are joined into the last line that does ("Monday · November 2") | `icon`, `title`, `text` |

## What's validated

Validation is done in C++ before anything reaches the UI, and is fuzz-tested.

- 64 KiB at most, checked before parsing. Nesting depth at most 6.
- Unknown keys are dropped, and logged once per feed.
- Text is always plain: markup such as `<b>` or `<img>` is shown as written, never
  interpreted. Control characters are removed, and text is trimmed and capped.
- Images: an absolute local path only. URLs (`http:`, `file:`, `qrc:`), relative paths and
  `..` are dropped, as are missing files, directories and files over 2 MiB. Pictures are
  decoded at the tile's size.
- Numbers are clamped to their ranges.
- If an update is invalid, the previous good data stays on the tile.
- At most one update per second per feed. Faster updates are coalesced, and the newest
  one wins. At most 200 feeds and 400 files in the folder.

Rejected feeds are logged under the `tessera.live` category:
`journalctl --user -o cat | grep tessera.live`.

## Display

- Frames flip upward every `flipInterval` seconds, only while the menu is open.
- Settings → Tiles → **Flip between updates** off: frames cross-fade instead. If Plasma's
  animation speed is set to *Instant*, they switch without any animation.
- Screen readers hear the tile's name and then its current frame.

## Built-in providers (`tessera-providers`)

This program runs outside Plasma. The D-Bus service file
`io.github.kal_thor.Tessera.Providers.service` lets the bus start it:

- Tessera starts it when a weather or media tile appears.
- It quits five minutes after the last of those tiles goes.
- If it stops while a tile still needs it, Tessera restarts it, at most 5 times in 10 minutes.
- When Plasma restarts, the provider sends its data again. Tessera keeps live data only in memory.

It asks Tessera what to produce: `Subscriptions()` and the `SubscriptionsChanged` signal on
`/LiveTiles`. It also asks where, for the weather: `WeatherPlace()` and `WeatherPlaceChanged`.
It answers city searches for the settings page with `SearchPlaces(s) → s` (JSON) on
`io.github.kal_thor.Tessera.Providers /Providers`.

- **Weather:** Open-Meteo, no key. The place's coordinates are sent; a city search sends the
  text you type. It updates every 30 minutes. When offline, it keeps the last forecast
  (valid for 4 hours) and retries after 2, 4, 8, 16 and then every 30 minutes.
  - Frames: the current temperature with a condition icon, then condition · place · high/low.
  - A second frame lists the next three days.
  - Units come from the region settings unless set to Celsius or Fahrenheit.
- **Calendar:** calendar links (https or webcal; for example a private iCal address from
  Google Calendar, Outlook or Nextcloud) and local `.ics` files, read with KDE's
  KCalendarCore. That handles repeating events, exceptions, moved occurrences and time
  zones, including Outlook's Windows zone names.
  - Links refresh every 15 minutes, files when they change.
  - Each source is capped at 10 MiB. If a source fails, its last good copy stays in use.
  - Shown: the next event (title, when, where), then "Coming up" for the next 7 days,
    through the end of the 7th day. Cancelled events are left out.
  - The wording updates every minute ("Now, until 10:00 AM", "Today", "Tomorrow").
  - The settings list shows a link by its host only, because the full link is a secret.
  - **KDE calendars (Akonadi)**: the calendars set up in Merkuro, KOrganizer or System
    Settings (Google, Nextcloud/CalDAV, Exchange, local files…), all of them. Changes show
    within about a second of Akonadi syncing them. Needs `kdepim-runtime` for the accounts
    themselves. Akonadi is started only while this choice is selected. The tile says "Loading
    KDE calendars…", "No calendars set up in KDE…" or "KDE calendars aren't available" when
    there's nothing to show. In a build without `akonadi-calendar` the choice is disabled.
- **Media:** MPRIS. It follows the playing player, or a paused one if nothing is playing.
  When several are playing, the latest to change wins.
  - The title, artist, album and the player's name are shown; paused shows "Paused in …".
  - Cover art: local files are used directly. `http(s)` art is downloaded once (at most
    2 MiB) to `~/.cache/tessera/art`, which keeps the newest 30 covers.
  - When the player stops or closes, the tile goes back to its icon.

## From the command line
```sh
tessera-ctl push-feed com.example.myapp feed.json     # or "-" to read from stdin
tessera-ctl clear-feed com.example.myapp
tessera-ctl feeds
```
Errors (an invalid feed, or Tessera not running) go to stderr with exit status 1. Bad
arguments give exit status 2.
