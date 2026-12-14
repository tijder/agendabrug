# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A macOS menu bar app (Flutter + one Swift file) that keeps a work calendar and a Nextcloud
calendar in step, in both directions. It reads the work calendar from the macOS calendar
store (EventKit) and talks CalDAV to Nextcloud. `README.md` describes the behaviour and its
limits from the user's side; keep it in step when behaviour changes.

## Commands

The Flutter version is pinned in `.flutter-version` (CI installs exactly that one).

```sh
flutter analyze
flutter test --exclude-tags golden                      # what CI runs
flutter test test/sync_engine_test.dart                 # one file
flutter test test/sync_engine_test.dart --plain-name 'the filter is a setting'   # one test
flutter gen-l10n                                        # after editing lib/l10n/*.arb
dart format lib test                                    # page width 100
flutter run -d linux                                    # interface on sample events, real Nextcloud
flutter test --tags golden --update-goldens test/screenshots/   # render the screens to PNG
```

- A plain `flutter test` fails on the golden tests unless the goldens were just rendered on
  this machine: `test/screenshots/goldens/` is gitignored and the images carry the time of
  the run. That failure says nothing about a change; use `--exclude-tags golden`.
- The generated `lib/l10n/app_localizations*.dart` files are committed. CI runs
  `flutter gen-l10n` and fails when they differ from the `.arb` files.
- CI (`.github/workflows/build.yml`) analyses, tests and builds the macOS app on every push
  to `main`; a tag `v1.2.3` publishes a release, with the version taken from the tag.

## The Swift half cannot be built or run here

`macos/Runner/MainFlutterWindow.swift` holds everything native: the EventKit bridge
(channel `agendabrug/calendar`), the menu bar icon and window hiding (channel
`agendabrug/shell`). It only compiles on macOS, so on Linux it is checked by CI alone, and
what EventKit really returns can only be seen on the user's Mac.

Consequences:

- Put logic on the Dart side of the channel where possible. `eventFromChannel` and
  `fieldsToChannel` in `lib/services/local/eventkit_gateway.dart` are plain functions over
  the channel maps and are tested in `test/remote_test.dart` ("eventkit wire format").
- Do not assume what EventKit reports. Known from the user's Exchange account: no attendee
  is marked `isCurrentUser` and every `participantStatus` is unknown, so the user's answer
  is not available; only "show as" (availability) is. `participationOf` falls back on that.
- On anything but macOS, `lib/main.dart` swaps in `demoGateway()` (sample events).

## Architecture

```
macOS calendar store ── EventKit ── platform channel ──┐
                                                  SyncEngine ── CalDAV ── Nextcloud
  settings.json, index.json (app support dir) ──────────┘
```

- **`lib/services/sync/sync_engine.dart`** holds all sync rules; read its header comment
  first. It depends only on two interfaces, `LocalCalendarGateway` and `RemoteCalendars`.
  Each has an in-memory implementation (`MemoryLocalGateway`, `MemoryRemote`), so
  `test/sync_engine_test.dart` exercises the whole engine without a Mac or a server. New
  sync behaviour gets a test there; tests end with `expectSettled`, which asserts that a
  second run changes nothing.
- **Two kinds of link.** The *mirror* copies work events into one Nextcloud calendar,
  filtered by `Settings.include` on `Participation`; optionally editable, so changes travel
  back. A *reverse* link turns a Nextcloud calendar into busy blocks or copies at work.
- **The index** (`sync_index.dart`, `Pair`) remembers each pair of events by identifiers and
  hashes, no contents. An empty hash means "written by us, accept whatever the next read
  returns", because a server may normalise what it stores.
- **Markers.** Everything the app wrote carries an id: `X-AGENDABRUG-ID` in Nextcloud,
  `[agendabrug:…]` in the notes at work. Marked events are never read back as a source, and
  a lost index finds its pairs again through them instead of creating duplicates.
- **Ownership.** The side an event was created on owns it. For a mirrored work event, work
  wins a conflict; an event created in Nextcloud is always written from Nextcloud.
- **Safety stop.** A run that would delete most of what a link manages deletes nothing and
  reports `BridgeError.safetyStop`.
- **Recurrence is never interpreted.** EventKit returns occurrences and the CalDAV query
  asks the server to `expand`; each occurrence is its own pair (`LocalRef.key`,
  `RemoteEvent.key`).
- **What leaves the Mac** is decided in `mirrorFields`: title, time, location, the Teams
  link and "show as". No description, no attendees.
- **Wiring.** `lib/main.dart` builds a `Services` bundle (`lib/services/stores.dart`) and
  hands it to Riverpod; `lib/controller.dart` owns app state, the timer, debouncing and
  `syncNow`. Tests and the screenshot tests pass memory implementations through the same
  `Services`.
- **Credentials** are a Nextcloud app password in a 0600 file in the app support directory,
  deliberately not the keychain: the app is signed ad hoc, so its signature differs per
  build and the keychain would prompt at every start.

## Conventions

- Code, comments and commit messages are in English; commits follow `feat:` / `fix:` /
  `chore:` prefixes. The interface is localised in English and Dutch (`lib/l10n/*.arb`).
- Comments explain why a rule exists, not what the line does; match that when adding rules.
