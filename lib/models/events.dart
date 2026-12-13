/// A calendar on either side.
class CalendarInfo {
  const CalendarInfo({
    required this.id,
    required this.name,
    this.account,
    this.color,
    this.writable = true,
    this.outOfOfficeSupported = true,
  });

  /// CalDAV: the absolute collection URL. Local: the platform's calendar identifier.
  final String id;
  final String name;

  /// Local only: the account the calendar belongs to ("Exchange", "iCloud").
  final String? account;
  final String? color;
  final bool writable;

  /// Local only: the calendar's account knows "out of office" as an availability.
  final bool outOfOfficeSupported;
}

/// How the user stands towards a meeting in the work calendar.
enum Participation {
  /// No attendees, or the user is the organizer.
  own,
  accepted,
  tentative,
  needsAction,
  declined,
}

/// How an event counts towards the user's free/busy time in the work calendar.
enum Availability { busy, free, tentative, outOfOffice }

/// The part of an event that travels between the two sides.
///
/// Timed events carry UTC instants. All-day events carry UTC midnights that stand for
/// calendar dates, with [end] exclusive (RFC 5545): a one-day event on the 3rd runs from
/// the 3rd to the 4th.
class EventFields {
  const EventFields({
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.location,
    this.url,
    this.tentative = false,
    this.outOfOffice,
    this.free = false,
    this.away = false,
  });

  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;

  /// The meeting link; only ever written towards Nextcloud.
  final String? url;
  final bool tentative;

  /// Work calendar only: shown as "out of office" rather than "busy". Null leaves the
  /// availability of an existing event alone and makes a new one busy.
  final bool? outOfOffice;

  /// Towards Nextcloud: the event does not block time ("show as free").
  final bool free;

  /// Towards Nextcloud: the work calendar shows it as out of office. Nextcloud has no such
  /// state, so it only travels as a note for clients that know it.
  final bool away;

  /// What both sides can hold and hand back: the fields a write-back may change.
  String get coreHash => [
    title.trim(),
    start.toUtc().millisecondsSinceEpoch ~/ 1000,
    end.toUtc().millisecondsSinceEpoch ~/ 1000,
    allDay,
    (location ?? '').trim(),
    outOfOffice ?? '',
  ].join('\u001f');

  /// Changes exactly when the mirrored event has to be written again.
  String get fullHash => [coreHash, url ?? '', tentative, free, away].join('\u001f');

  EventFields copyWith({String? title, String? Function()? location, String? Function()? url}) =>
      EventFields(
        title: title ?? this.title,
        start: start,
        end: end,
        allDay: allDay,
        location: location == null ? this.location : location(),
        url: url == null ? this.url : url(),
        tentative: tentative,
        outOfOffice: outOfOffice,
        free: free,
        away: away,
      );
}

/// How to find an event in the local store again.
class LocalRef {
  const LocalRef({required this.id, required this.externalId, this.occurrenceMs, this.startMs});

  /// The platform's event identifier; shared by every occurrence of a series.
  final String id;

  /// The identifier the calendar server gave the event; shared by a series as well.
  final String externalId;

  /// The original date of this occurrence when it belongs to a series, else null.
  final int? occurrenceMs;

  /// Where the occurrence was last seen; tells the platform where to look for it.
  final int? startMs;

  /// Stable across moves: a single event keeps its key when its time changes, and an
  /// occurrence is named by its original date.
  String get key => occurrenceMs == null ? externalId : '$externalId@$occurrenceMs';
}

/// An event as the local calendar store has it.
class LocalEvent {
  const LocalEvent({
    required this.ref,
    required this.calendarId,
    required this.fields,
    this.notes,
    this.eventUrl,
    this.participation = Participation.own,
    this.editable = true,
    this.cancelled = false,
    this.availability = Availability.busy,
  });

  final LocalRef ref;
  final String calendarId;
  final EventFields fields;
  final String? notes;
  final String? eventUrl;
  final Participation participation;

  /// The user may change it: their own appointment in a writable calendar.
  final bool editable;
  final bool cancelled;

  /// "Show as" in the work calendar.
  final Availability availability;

  String get key => ref.key;

  /// Set on events this app created, so that a lost index or a changed identifier never
  /// produces a duplicate.
  String? get marker => markerIn(notes);
}

final _markerPattern = RegExp(r'\[agendabrug:([0-9a-f]+)\]');

String? markerIn(String? notes) =>
    notes == null ? null : _markerPattern.firstMatch(notes)?.group(1);

String markerNote(String marker) => '[agendabrug:$marker]';

/// One occurrence of an event as the CalDAV server has it.
class RemoteEvent {
  const RemoteEvent({
    required this.href,
    required this.uid,
    required this.fields,
    this.etag,
    this.recurrenceId,
    this.bridgeId,
    this.cancelled = false,
    this.transparent = false,
  });

  /// The absolute URL of the calendar object.
  final String href;
  final String uid;
  final String? etag;

  /// Set when this is one expanded occurrence of a series.
  final String? recurrenceId;

  /// `X-AGENDABRUG-ID`: this app wrote the object.
  final String? bridgeId;
  final EventFields fields;
  final bool cancelled;

  /// Does not block time ("free").
  final bool transparent;

  String get key => recurrenceId == null ? href : '$href#$recurrenceId';
}

/// A short, stable identifier derived from a key (FNV-1a, 64 bit).
String shortId(String input) {
  var hash = 0xcbf29ce484222325;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  String half(int v) => v.toRadixString(16).padLeft(8, '0');
  return half(hash >>> 32) + half(hash & 0xFFFFFFFF);
}
