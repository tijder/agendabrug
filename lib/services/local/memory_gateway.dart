import 'dart:async';

import '../../models/events.dart';
import 'local_calendar_gateway.dart';

/// A calendar store in memory: the test double, and what the app runs on where there is
/// no EventKit (Linux), so that the interface can be tried without a Mac.
class MemoryLocalGateway implements LocalCalendarGateway {
  MemoryLocalGateway({List<CalendarInfo>? calendars})
    : _calendars = calendars ?? const [CalendarInfo(id: 'work', name: 'Work', account: 'Demo')];

  final List<CalendarInfo> _calendars;
  final Map<String, LocalEvent> _events = {};
  final _changes = StreamController<void>.broadcast();
  var _next = 0;
  bool granted = true;

  List<LocalEvent> get all => _events.values.toList();

  LocalEvent? byTitle(String title) =>
      _events.values.where((e) => e.fields.title == title).firstOrNull;

  /// Adds or replaces an event, as if the user did so in their calendar.
  void put(LocalEvent event) => _events[event.key] = event;

  void remove(String key) => _events.remove(key);

  /// Shorthand for a plain event.
  LocalEvent add(
    String id,
    String title,
    DateTime start, {
    Duration length = const Duration(hours: 1),
    String calendarId = 'work',
    Participation participation = Participation.own,
    bool? editable,
    String? notes,
    String? location,
    int? occurrenceMs,
    Availability availability = Availability.busy,
  }) {
    final event = LocalEvent(
      ref: LocalRef(
        id: id,
        externalId: id,
        occurrenceMs: occurrenceMs,
        startMs: start.millisecondsSinceEpoch,
      ),
      calendarId: calendarId,
      fields: EventFields(
        title: title,
        start: start.toUtc(),
        end: start.add(length).toUtc(),
        location: location,
      ),
      notes: notes,
      participation: participation,
      editable: editable ?? participation == Participation.own,
      availability: availability,
    );
    put(event);
    return event;
  }

  @override
  Future<bool> requestAccess() async => granted;

  @override
  Future<List<CalendarInfo>> calendars() async => _calendars;

  @override
  Future<List<LocalEvent>> events(Set<String> calendarIds, DateTime from, DateTime to) async => [
    for (final e in _events.values)
      if (calendarIds.contains(e.calendarId) &&
          e.fields.end.isAfter(from) &&
          e.fields.start.isBefore(to))
        e,
  ];

  @override
  Future<LocalRef> create(String calendarId, EventFields fields, {String? marker}) async {
    final id = 'created-${_next++}';
    final ref = LocalRef(id: id, externalId: id, startMs: fields.start.millisecondsSinceEpoch);
    _events[ref.key] = LocalEvent(
      ref: ref,
      calendarId: calendarId,
      fields: _stored(fields, false),
      notes: marker == null ? null : markerNote(marker),
    );
    _changes.add(null);
    return ref;
  }

  @override
  Future<void> update(LocalRef ref, EventFields fields, {String? marker}) async {
    final old = _events[ref.key];
    if (old == null) return;
    _events[ref.key] = LocalEvent(
      ref: old.ref,
      calendarId: old.calendarId,
      fields: _stored(fields, old.fields.outOfOffice ?? false),
      notes: marker == null ? old.notes : markerNote(marker),
      eventUrl: old.eventUrl,
      participation: old.participation,
      editable: old.editable,
    );
    _changes.add(null);
  }

  @override
  Future<void> delete(LocalRef ref) async {
    if (_events.remove(ref.key) != null) _changes.add(null);
  }

  @override
  Stream<void> get changes => _changes.stream;

  /// The local store holds no meeting link and no tentative flag of its own.
  /// Like the real store, it always knows an availability: [was] unless the write says.
  EventFields _stored(EventFields f, bool was) => EventFields(
    title: f.title,
    start: f.start,
    end: f.end,
    allDay: f.allDay,
    location: f.location,
    outOfOffice: f.outOfOffice ?? was,
  );
}
