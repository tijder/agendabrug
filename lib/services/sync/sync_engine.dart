import 'package:clock/clock.dart';

import '../../models/events.dart';
import '../../models/settings.dart';
import '../local/local_calendar_gateway.dart';
import '../remote/ics.dart';
import '../remote/remote_calendars.dart';
import 'sync_index.dart';
import 'teams_link.dart';

const tentativePrefix = '? ';

class SyncFailure {
  const SyncFailure(this.error, {this.title});

  final Object error;

  /// The event that could not be written, when there was one.
  final String? title;
}

/// What one run did.
class SyncReport {
  SyncReport(this.at);

  final DateTime at;
  int remoteCreated = 0;
  int remoteUpdated = 0;
  int remoteDeleted = 0;
  int localCreated = 0;
  int localUpdated = 0;
  int localDeleted = 0;
  final List<SyncFailure> failures = [];

  /// How the user stands towards the events of the source calendars inside the window,
  /// counted before the filter: what each choice in the filter is about.
  final Map<Participation, int> meetings = {};

  int get changes =>
      remoteCreated + remoteUpdated + remoteDeleted + localCreated + localUpdated + localDeleted;
}

/// Keeps the work calendar and Nextcloud in step.
///
/// Two kinds of link. The **mirror** copies work events into one Nextcloud calendar,
/// filtered on how the user answered the invitation; when it is editable, changes to the
/// user's own appointments and new events travel back. A **reverse** link turns the
/// events of one Nextcloud calendar into blocks or copies in the work calendar.
///
/// Rules that keep it predictable:
/// - The side an event was created on owns it. For a mirrored work event a change on both
///   sides is settled in favour of work; an event created in Nextcloud is always written
///   from Nextcloud.
/// - Nothing this app wrote is ever read back as a source: remote objects carry
///   `X-AGENDABRUG-ID`, local events a marker in their notes. The same ids let a lost
///   index find its pairs again instead of creating duplicates.
/// - A run that would delete most of what a link manages deletes nothing and reports
///   [BridgeError.safetyStop]: that pattern is a revoked permission or a wrong calendar
///   far more often than a clean-up.
class SyncEngine {
  SyncEngine({required this.local, required this.remote, required this.index});

  final LocalCalendarGateway local;
  final RemoteCalendars remote;
  final SyncIndexStore index;

  Future<SyncReport> run(Settings settings) async {
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = today.subtract(Duration(days: settings.daysBack));
    final to = today.add(Duration(days: settings.daysAhead + 1));
    final report = SyncReport(now);
    final pairs = await index.load();

    final mirrorUrl = settings.mirrorEnabled ? settings.mirrorCalendarUrl : null;
    final reverse = {
      for (final entry in settings.reverse.entries)
        if (entry.value != ReverseMode.off &&
            entry.key != settings.mirrorCalendarUrl &&
            settings.workTargetCalendarId != null)
          entry.key: entry.value,
    };

    final calendarIds = {
      if (mirrorUrl != null) ...settings.workCalendarIds,
      if (reverse.isNotEmpty || (mirrorUrl != null && settings.mirrorEditable))
        ?settings.workTargetCalendarId,
    };
    final locals = calendarIds.isEmpty
        ? const <LocalEvent>[]
        : await local.events(calendarIds, from, to);
    final run = _Run(settings, from, to, report, pairs, locals);

    try {
      // A mirror that points at another calendar starts afresh; the old copies stay.
      pairs.removeWhere((p) => p.link.startsWith('mirror:') && p.link != 'mirror:$mirrorUrl');
      if (mirrorUrl != null) await _guard(run, () => _mirror(run, mirrorUrl));

      for (final entry in reverse.entries) {
        await _guard(run, () => _reverse(run, entry.key, entry.value));
      }
      await _guard(run, () => _removeDroppedReverseLinks(run, reverse.keys.toSet()));
    } finally {
      await index.save(pairs);
    }
    return report;
  }

  /// One link failing (calendar gone, server down) must not stop the others.
  Future<void> _guard(_Run run, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      run.report.failures.add(SyncFailure(e));
    }
  }

  /// One event failing must not stop the rest of its link.
  Future<void> _each(_Run run, String? title, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      run.report.failures.add(SyncFailure(e, title: title));
    }
  }

  // ---------------------------------------------------------------- mirror

  Future<void> _mirror(_Run run, String url) async {
    final s = run.settings;
    final link = 'mirror:$url';
    final editable = s.mirrorEditable && s.workTargetCalendarId != null;
    final remotes = await remote.events(url, run.from, run.to);
    final remoteByKey = {for (final r in remotes) r.key: r};
    final seenLocal = <String>{};
    final seenRemote = <String>{};
    final localDeletes = <(Pair, LocalEvent)>[];
    final missingRemote = <(Pair, LocalEvent)>[];
    final missingLocal = <(Pair, RemoteEvent?)>[];
    // Copies of Nextcloud events are never a source, with or without their marker.
    final copies = {
      for (final p in run.pairs)
        if (!p.originLocal) p.local.key,
    };
    var managed = 0;

    bool source(LocalEvent l) =>
        s.workCalendarIds.contains(l.calendarId) &&
        l.marker == null &&
        !copies.contains(l.key) &&
        !l.cancelled &&
        !(s.mirrorSkipFree && l.availability == Availability.free);
    bool wanted(LocalEvent l) => source(l) && s.include.contains(l.participation);
    for (final l in run.locals.where(source)) {
      run.report.meetings.update(l.participation, (n) => n + 1, ifAbsent: () => 1);
    }

    for (final pair in run.pairs.where((p) => p.link == link).toList()) {
      managed++;
      final l = run.localFor(pair);
      final r = remoteByKey[pair.remoteKey];
      if (l != null) seenLocal.add(l.key);
      if (r != null) seenRemote.add(r.key);

      if (pair.originLocal) {
        if (l == null && s.workCalendarIds.contains(pair.localCalendarId)) {
          // Gone from work, unless the window simply moved past it.
          if (!run.keepsOutside(pair)) missingLocal.add((pair, r));
          continue;
        }
        if (l == null || !wanted(l)) {
          // Declined, filtered out, or its calendar is no longer a source.
          await _each(run, r?.fields.title, () => _deleteRemote(run, pair, r));
          continue;
        }
        final want = mirrorFields(l);
        if (r == null) {
          missingRemote.add((pair, l));
          continue;
        }
        final localChanged = pair.localHash.isNotEmpty && want.fullHash != pair.localHash;
        final remoteChanged = pair.remoteHash.isNotEmpty && r.fields.coreHash != pair.remoteHash;
        if (localChanged || (remoteChanged && !(editable && l.editable))) {
          // Work wins, and a meeting someone else owns is put back as it was.
          await _each(run, want.title, () async {
            await _putMirror(pair, l, want, etag: r.etag);
            run.report.remoteUpdated++;
          });
        } else if (remoteChanged) {
          await _each(run, r.fields.title, () async {
            await local.update(l.ref, _withoutPrefix(r.fields));
            pair
              ..localHash = ''
              ..remoteHash = r.fields.coreHash
              ..etag = r.etag
              ..start = r.fields.start
              ..end = r.fields.end;
            run.report.localUpdated++;
          });
        } else {
          pair
            ..localHash = want.fullHash
            ..remoteHash = r.fields.coreHash
            ..etag = r.etag
            ..start = want.start
            ..end = want.end;
        }
      } else {
        // Created in Nextcloud, copied to work. Nextcloud owns it.
        if (!editable) continue;
        if (r == null) {
          if (run.keepsOutside(pair)) continue;
          if (l != null) {
            localDeletes.add((pair, l));
          } else {
            run.pairs.remove(pair);
          }
          continue;
        }
        await _each(run, r.fields.title, () => _writeLocalCopy(run, pair, l, r, r.fields));
      }
    }

    // The mirrored copy is gone from Nextcloud: the user deleted it there. For their own
    // appointment in an editable mirror that deletes it at work; otherwise it comes back.
    for (final (pair, l) in missingRemote) {
      if (editable && l.editable) {
        localDeletes.add((pair, l));
      } else {
        await _each(run, l.fields.title, () async {
          await _putMirror(pair, l, mirrorFields(l));
          run.report.remoteCreated++;
        });
      }
    }
    await _deleteLocal(run, localDeletes, managed);
    if (_tooMany(run, missingLocal.length, managed)) {
      // Every pair stays, so a later run can still decide.
    } else {
      for (final (pair, r) in missingLocal) {
        await _each(run, r?.fields.title, () => _deleteRemote(run, pair, r));
      }
    }

    // New at work.
    final remoteByBridge = {
      for (final r in remotes)
        if (r.bridgeId != null && !seenRemote.contains(r.key)) r.bridgeId!: r,
    };
    for (final l in run.locals) {
      if (seenLocal.contains(l.key) || !wanted(l)) continue;
      final want = mirrorFields(l);
      final id = shortId(l.key);
      final existing = remoteByBridge[id];
      final href = existing?.href ?? _objectUrl(url, id);
      final pair = Pair(
        link: link,
        originLocal: true,
        local: l.ref,
        localCalendarId: l.calendarId,
        remoteKey: href,
        remoteHref: href,
        marker: id,
        start: want.start,
        end: want.end,
      );
      await _each(run, want.title, () async {
        await _putMirror(pair, l, want, etag: existing?.etag);
        run.pairs.add(pair);
        if (existing == null) {
          run.report.remoteCreated++;
        } else if (existing.fields.fullHash != want.fullHash) {
          run.report.remoteUpdated++;
        }
        seenRemote.add(href);
      });
    }

    // New in the mirror calendar.
    if (!editable) return;
    for (final r in remotes) {
      if (seenRemote.contains(r.key) || r.bridgeId != null || r.cancelled) continue;
      await _each(run, r.fields.title, () => _createLocalCopy(run, link, r, r.fields));
    }
  }

  Future<void> _deleteRemote(_Run run, Pair pair, RemoteEvent? r) async {
    if (r != null) {
      await remote.delete(r.href);
      run.report.remoteDeleted++;
    }
    run.pairs.remove(pair);
  }

  Future<void> _putMirror(Pair pair, LocalEvent l, EventFields want, {String? etag}) async {
    final newEtag = await remote.put(
      pair.remoteHref,
      buildIcs(uid: 'agendabrug-${pair.marker}', fields: want, bridgeId: pair.marker),
      etag: etag,
    );
    pair
      ..local = l.ref
      ..localCalendarId = l.calendarId
      ..etag = newEtag
      ..localHash = want.fullHash
      ..remoteHash = ''
      ..start = want.start
      ..end = want.end;
  }

  // --------------------------------------------------------------- reverse

  Future<void> _reverse(_Run run, String url, ReverseMode mode) async {
    final s = run.settings;
    final link = 'reverse:$url';
    // What of each event falls inside working hours; an event wholly outside is left out.
    final visible = <String, EventFields>{};
    final remotes = (await remote.events(url, run.from, run.to)).where((r) {
      if (r.bridgeId != null ||
          r.cancelled ||
          (s.skipFree && r.transparent) ||
          (s.skipAllDay && r.fields.allDay)) {
        return false;
      }
      final part = workHoursPart(r.fields, s);
      if (part != null) visible[r.key] = part;
      return part != null;
    }).toList();
    final remoteByKey = {for (final r in remotes) r.key: r};
    final seenRemote = <String>{};
    final localDeletes = <(Pair, LocalEvent)>[];
    var managed = 0;

    EventFields want(RemoteEvent r) {
      final part = visible[r.key]!;
      final title = mode == ReverseMode.busy ? s.busyTitle : _withoutPrefix(part).title;
      return EventFields(
        title: title,
        start: part.start,
        end: part.end,
        allDay: part.allDay,
        location: mode == ReverseMode.busy ? null : part.location,
        outOfOffice: s.outOfOffice,
      );
    }

    for (final pair in run.pairs.where((p) => p.link == link).toList()) {
      managed++;
      final l = run.localFor(pair);
      final r = remoteByKey[pair.remoteKey];
      if (r == null) {
        if (run.keepsOutside(pair)) continue;
        if (l != null) {
          localDeletes.add((pair, l));
        } else {
          run.pairs.remove(pair);
        }
        continue;
      }
      seenRemote.add(r.key);
      await _each(run, r.fields.title, () => _writeLocalCopy(run, pair, l, r, want(r)));
    }
    await _deleteLocal(run, localDeletes, managed);

    for (final r in remotes) {
      if (seenRemote.contains(r.key)) continue;
      await _each(run, r.fields.title, () => _createLocalCopy(run, link, r, want(r)));
    }
  }

  /// A reverse link that was switched off takes its blocks with it.
  Future<void> _removeDroppedReverseLinks(_Run run, Set<String> activeUrls) async {
    final active = {for (final url in activeUrls) 'reverse:$url'};
    for (final pair
        in run.pairs
            .where((p) => p.link.startsWith('reverse:') && !active.contains(p.link))
            .toList()) {
      await _each(run, null, () async {
        await local.delete(pair.local);
        run.pairs.remove(pair);
        run.report.localDeleted++;
      });
    }
  }

  // ------------------------------------------------- copies in the work calendar

  /// Keeps the work-side copy of a Nextcloud event equal to [want].
  Future<void> _writeLocalCopy(
    _Run run,
    Pair pair,
    LocalEvent? l,
    RemoteEvent r,
    EventFields want,
  ) async {
    final target = run.settings.workTargetCalendarId!;
    if (l == null) {
      // Deleted at work; Nextcloud still has it, so it returns. When the target calendar
      // changed, the copy in the old one goes.
      if (pair.localCalendarId != target) await local.delete(pair.local);
      pair
        ..local = await local.create(target, want, marker: pair.marker)
        ..localCalendarId = target
        ..localHash = ''
        ..remoteHash = want.coreHash;
      run.report.localCreated++;
    } else if (want.coreHash != pair.remoteHash ||
        (pair.localHash.isNotEmpty && l.fields.coreHash != pair.localHash)) {
      await local.update(l.ref, want, marker: pair.marker);
      pair
        ..localHash = ''
        ..remoteHash = want.coreHash;
      run.report.localUpdated++;
    } else {
      pair.localHash = l.fields.coreHash;
    }
    pair
      ..etag = r.etag
      ..start = want.start
      ..end = want.end;
  }

  Future<void> _createLocalCopy(_Run run, String link, RemoteEvent r, EventFields want) async {
    final target = run.settings.workTargetCalendarId!;
    final id = shortId('$link|${r.key}');
    final existing = run.localByMarker[id];
    final ref = existing?.ref ?? await local.create(target, want, marker: id);
    if (existing == null) run.report.localCreated++;
    run.pairs.add(
      Pair(
        link: link,
        originLocal: false,
        local: ref,
        localCalendarId: existing?.calendarId ?? target,
        remoteKey: r.key,
        remoteHref: r.href,
        etag: r.etag,
        marker: id,
        start: want.start,
        end: want.end,
        // An adopted copy gets compared (and corrected) on the next run.
        localHash: '',
        remoteHash: existing == null ? want.coreHash : '',
      ),
    );
  }

  Future<void> _deleteLocal(_Run run, List<(Pair, LocalEvent)> deletes, int managed) async {
    if (_tooMany(run, deletes.length, managed)) return;
    for (final (pair, l) in deletes) {
      await _each(run, l.fields.title, () async {
        await local.delete(l.ref);
        run.pairs.remove(pair);
        run.report.localDeleted++;
      });
    }
  }

  bool _tooMany(_Run run, int deletes, int managed) {
    if (deletes <= 3 || deletes * 2 <= managed) return false;
    run.report.failures.add(
      SyncFailure(BridgeException(BridgeError.safetyStop, detail: '$deletes/$managed')),
    );
    return true;
  }

  String _objectUrl(String calendarUrl, String id) =>
      '${calendarUrl.endsWith('/') ? calendarUrl : '$calendarUrl/'}agendabrug-$id.ics';
}

/// What a work event looks like in Nextcloud: title, time, location, the Teams link and
/// whether it shows as free, busy, tentative or out of office.
/// An invitation that is not accepted yet is marked as tentative.
EventFields mirrorFields(LocalEvent l) {
  // The "?" is for an invitation that still wants an answer; an event the user merely
  // shows as tentative is tentative in Nextcloud too, under its own title.
  final unanswered =
      l.participation == Participation.tentative || l.participation == Participation.needsAction;
  final tentative = unanswered || l.availability == Availability.tentative;
  return EventFields(
    title: unanswered ? '$tentativePrefix${l.fields.title}' : l.fields.title,
    start: l.fields.start,
    end: l.fields.end,
    allDay: l.fields.allDay,
    location: l.fields.location,
    url: teamsLink([l.eventUrl, l.fields.location, l.notes]),
    tentative: tentative,
    free: l.availability == Availability.free,
    away: l.availability == Availability.outOfOffice,
  );
}

/// The part of an event that the work calendar may show: what falls inside the working
/// hours of a working day, in the time zone of this machine. Null when nothing does.
///
/// An evening appointment that starts at 17:30 becomes a block until closing time, so
/// that the work calendar never tells how long the evening lasts. An event that covers
/// several working days becomes one block from its first working hour to its last. An
/// all-day event is kept whole when it touches a working day.
EventFields? workHoursPart(EventFields f, Settings s) {
  if (!s.workHoursOnly) return f;
  if (f.allDay) {
    // Dates travel as UTC midnights, so the weekday is that of the date itself.
    for (var day = f.start; day.isBefore(f.end); day = day.add(const Duration(days: 1))) {
      if (s.workDays.contains(day.weekday)) return f;
    }
    return null;
  }

  final start = f.start.toLocal();
  final end = f.end.toLocal();
  DateTime? first;
  DateTime? last;
  for (
    var day = DateTime(start.year, start.month, start.day);
    day.isBefore(end);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    if (!s.workDays.contains(day.weekday)) continue;
    final open = DateTime(day.year, day.month, day.day, 0, s.workStartMinutes);
    final close = DateTime(day.year, day.month, day.day, 0, s.workEndMinutes);
    final from = start.isAfter(open) ? start : open;
    final to = end.isBefore(close) ? end : close;
    if (from.isBefore(to)) {
      first ??= from;
      last = to;
    }
  }
  if (first == null || last == null) return null;
  return EventFields(
    title: f.title,
    start: first.toUtc(),
    end: last.toUtc(),
    location: f.location,
    url: f.url,
    tentative: f.tentative,
  );
}

EventFields _withoutPrefix(EventFields f) => f.title.startsWith(tentativePrefix)
    ? f.copyWith(title: f.title.substring(tentativePrefix.length))
    : f;

class _Run {
  _Run(this.settings, this.from, this.to, this.report, this.pairs, this.locals)
    : localByKey = {for (final l in locals) l.key: l},
      localByMarker = {
        for (final l in locals)
          if (l.marker != null) l.marker!: l,
      };

  final Settings settings;
  final DateTime from;
  final DateTime to;
  final SyncReport report;
  final List<Pair> pairs;
  final List<LocalEvent> locals;
  final Map<String, LocalEvent> localByKey;
  final Map<String, LocalEvent> localByMarker;

  /// The local half of a pair. An event this app created may come back from the server
  /// under another identifier; its marker finds it again.
  LocalEvent? localFor(Pair pair) {
    final byKey = localByKey[pair.local.key];
    if (byKey != null) return byKey;
    final byMarker = pair.originLocal ? null : localByMarker[pair.marker];
    if (byMarker != null) pair.local = byMarker.ref;
    return byMarker;
  }

  /// The pair lies outside the window, so neither side reports it and its absence means
  /// nothing. A pair in the past is forgotten (its events stay as history), one in the
  /// future is kept for when the window reaches it.
  bool keepsOutside(Pair pair) {
    if (!pair.end.isAfter(from)) {
      pairs.remove(pair);
      return true;
    }
    return !pair.start.isBefore(to);
  }
}
