# Agendabrug

A small menu bar app for macOS that keeps a work calendar and a Nextcloud calendar in step,
in both directions.

It exists for the situation where the work calendar (Exchange) can only be reached from the
work Mac, so that Nextcloud cannot subscribe to it. The Mac already has the calendar: the
app reads it from the macOS calendar store (EventKit) and talks CalDAV to Nextcloud. The
work server is never contacted directly.

## What it does

**Work → Nextcloud.** The events of the work calendars you pick are copied into one
Nextcloud calendar.

- You choose which meetings travel, by your own answer: your own appointments, accepted,
  tentative, not answered, declined. Declined is off by default. After a sync each choice
  shows how many events fall under it.
- Some accounts (Exchange) do not pass your answer on to macOS. A meeting that shows as
  tentative in your calendar then counts as not answered; the others count as accepted.
- Events shown as free at work can be left out. That is also the way to keep out a meeting
  whose answer macOS does not know: set it to free in the work calendar.
- Tentative and unanswered meetings get a `?` in front of their title and
  `STATUS:TENTATIVE`. When you accept or decline, Nextcloud follows.
- Only the title, time, location and the Teams join link leave the Mac. No description, no
  attendees.

**Nextcloud → work.** Per Nextcloud calendar you choose *off*, *busy block* (a block with a
fixed title and no details, so that colleagues see you are taken) or *with details*.

The calendar that receives the work events can also be made **editable**: events you
create there are created at work, and changes to your *own* appointments travel back.

The window stays out of the way: closing it leaves the icon in the menu bar, where the
last result and "Sync now" live. The app syncs on a timer, and right away when the macOS
calendar changes.

## Limits you should know

- **Accepting, declining and inviting people is not possible from Nextcloud.** EventKit
  gives read access to your answer, not write access.
- **A meeting someone else organises is read-only.** Change its copy in Nextcloud and the
  next run puts it back.
- **The side an event was created on owns it.** An event you created in Nextcloud is
  always written from Nextcloud; delete it there, not at work.
- **Series are synced as separate occurrences** inside the window (14 days back, 90 ahead
  by default). Outside the window nothing is created; what slides out at the back stays
  as history.
- **It only runs while the Mac is on**, and it only sees what the macOS Calendar app has.
  Add the work account under System Settings → Internet Accounts first, with Calendars
  switched on.
- A run that would delete most of what it manages deletes nothing and reports a problem
  instead. That pattern is a revoked permission or a wrong calendar far more often than a
  clean-up.

Use a Nextcloud calendar of its own for the work events: the app adds, changes and removes
events in it.

## Install

Download `agendabrug-macos.zip` from the releases (or from the artifacts of a build),
unzip it and move the app to Applications.

The app is **not signed by Apple**; there is no developer account behind it. That has
three consequences:

1. The first start is refused. Open System Settings → Privacy & Security, scroll down and
   choose **Open Anyway**. A Mac managed by an employer may not allow this.
2. macOS ties the calendar permission to the build. After an update it asks again.
3. Asked for calendar access, choose **full access**: the app has to read events.

Then: enter the address of your Nextcloud, log in in the browser that opens, and pick the
calendars. The app receives an app password (visible and revocable in Nextcloud under
Settings → Security → Devices & sessions as "Agendabrug"), stored in a file only you can read
(`~/Library/Application Support/nl.g4d.agendabrug/credentials.json`, mode 0600). It is not in
the keychain: for an app without an Apple signature the keychain asks for your password at
every start.

## How it works

```
macOS calendar store ── EventKit ── platform channel ──┐
  (macos/Runner/MainFlutterWindow.swift)                │
                                                  SyncEngine ── CalDAV ── Nextcloud
  settings.json, index.json (app support dir) ──────────┘
```

- `lib/services/sync/sync_engine.dart` holds the rules; its header comment is the place to
  start. It works on two interfaces, `LocalCalendarGateway` and `RemoteCalendars`, each
  with an in-memory implementation, so the whole engine is tested without a Mac or a
  server.
- Every pair of events is remembered in an index (identifiers and hashes, no contents).
  Events the app wrote carry an id — `X-AGENDABRUG-ID` in Nextcloud, `[agendabrug:…]` in
  the notes at work — so that nothing it wrote is ever read back as a source, and a lost
  index finds its pairs again instead of creating duplicates.
- Recurrence rules are never interpreted: EventKit returns occurrences, and the CalDAV
  query asks the server to `expand` them.
- The menu bar icon, hiding the window and EventKit are native Swift in one file;
  "start at login" is a LaunchAgent the app writes itself
  (`lib/services/launch_agent.dart`).

## Development

Flutter version: see `.flutter-version`.

```sh
flutter test --exclude-tags golden      # everything except the rendered screens
flutter test --tags golden --update-goldens test/screenshots/   # render the screens to PNG
flutter gen-l10n                        # after editing lib/l10n/*.arb
```

The app icon is drawn in `assets/icon/icon.svg`. After a change, render the sizes again:

```sh
for s in 16 32 64 128 256 512 1024; do
  magick -background none -density 300 assets/icon/icon.svg -resize ${s}x${s} -depth 8 \
    PNG32:macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$s.png
done
```

```sh
flutter run -d linux                    # the interface on sample events, real Nextcloud
```

On Linux the app runs on sample events instead of a calendar store: enough to work on the
interface and the Nextcloud side. The Swift half only compiles on macOS; CI builds it on
every push (`.github/workflows/build.yml`), and a tag `v1.2.3` publishes a release.

## License

GPL-3.0, see `LICENSE`.
