import 'dart:async';

import 'package:flutter/services.dart';

import '../../models/events.dart';
import '../remote/remote_calendars.dart';
import 'local_calendar_gateway.dart';

/// The macOS calendar store, through the platform channel in
/// `macos/Runner/MainFlutterWindow.swift`.
///
/// Times cross the channel as milliseconds since the epoch. An all-day event crosses as
/// calendar dates (`yyyy-MM-dd`, last day inclusive), because "midnight" only means
/// something in the time zone of the Mac.
class EventKitGateway implements LocalCalendarGateway {
  EventKitGateway() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'storeChanged') _changes.add(null);
    });
  }

  static const _channel = MethodChannel('agendabrug/calendar');
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<bool> requestAccess() async => await _invoke<bool>('requestAccess') ?? false;

  @override
  Future<List<CalendarInfo>> calendars() async {
    final list = await _invoke<List<dynamic>>('calendars') ?? const [];
    return [
      for (final c in list.cast<Map<dynamic, dynamic>>())
        CalendarInfo(
          id: c['id'] as String,
          name: c['title'] as String? ?? '',
          account: c['source'] as String?,
          color: c['color'] as String?,
          writable: c['writable'] as bool? ?? false,
          outOfOfficeSupported: c['outOfOffice'] as bool? ?? false,
        ),
    ];
  }

  @override
  Future<List<LocalEvent>> events(Set<String> calendarIds, DateTime from, DateTime to) async {
    final list =
        await _invoke<List<dynamic>>('events', {
          'calendarIds': calendarIds.toList(),
          'from': from.millisecondsSinceEpoch,
          'to': to.millisecondsSinceEpoch,
        }) ??
        const [];
    return [for (final e in list.cast<Map<dynamic, dynamic>>()) eventFromChannel(e)];
  }

  @override
  Future<LocalRef> create(String calendarId, EventFields fields, {String? marker}) async {
    final result = await _invoke<Map<dynamic, dynamic>>('create', {
      'calendarId': calendarId,
      ...fieldsToChannel(fields),
      'notes': ?(marker == null ? null : markerNote(marker)),
    });
    return LocalRef(
      id: result!['id'] as String,
      externalId: result['externalId'] as String,
      startMs: fields.start.millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> update(LocalRef ref, EventFields fields, {String? marker}) =>
      _invoke<void>('update', {
        ..._ref(ref),
        ...fieldsToChannel(fields),
        'notes': ?(marker == null ? null : markerNote(marker)),
      });

  @override
  Future<void> delete(LocalRef ref) => _invoke<void>('delete', _ref(ref));

  Map<String, Object?> _ref(LocalRef ref) => {
    'id': ref.id,
    'externalId': ref.externalId,
    'occurrence': ?ref.occurrenceMs,
    'lastStart': ?ref.startMs,
  };

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw BridgeException(
        e.code == 'denied' ? BridgeError.calendarPermission : BridgeError.unexpected,
        detail: '$method: ${e.message ?? e.code}',
      );
    }
  }
}

Map<String, Object?> fieldsToChannel(EventFields f) => {
  'title': f.title,
  'location': f.location ?? '',
  'allDay': f.allDay,
  'outOfOffice': ?f.outOfOffice,
  if (f.allDay) ...{
    'startDay': _day(f.start),
    // Exclusive end → the last day itself.
    'endDay': _day(f.end.subtract(const Duration(days: 1))),
  } else ...{
    'start': f.start.millisecondsSinceEpoch,
    'end': f.end.millisecondsSinceEpoch,
  },
};

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

LocalEvent eventFromChannel(Map<dynamic, dynamic> e) {
  final allDay = e['allDay'] as bool? ?? false;
  final startMs = e['start'] as int;
  final DateTime start;
  final DateTime end;
  if (allDay) {
    start = DateTime.parse('${e['startDay']}T00:00:00Z');
    end = DateTime.parse('${e['endDay']}T00:00:00Z').add(const Duration(days: 1));
  } else {
    start = DateTime.fromMillisecondsSinceEpoch(startMs, isUtc: true);
    end = DateTime.fromMillisecondsSinceEpoch(e['end'] as int, isUtc: true);
  }
  final location = e['location'] as String?;
  final hasAttendees = e['hasAttendees'] as bool? ?? false;
  final organizerIsMe = e['organizerIsMe'] as bool? ?? false;
  final own = !hasAttendees || organizerIsMe;

  return LocalEvent(
    ref: LocalRef(
      id: e['id'] as String,
      externalId: (e['externalId'] as String?) ?? e['id'] as String,
      occurrenceMs: (e['recurring'] as bool? ?? false) ? e['occurrence'] as int? : null,
      startMs: startMs,
    ),
    calendarId: e['calendarId'] as String,
    fields: EventFields(
      title: e['title'] as String? ?? '',
      start: start,
      end: end,
      allDay: allDay,
      location: location == null || location.isEmpty ? null : location,
      outOfOffice: e['availability'] == 'unavailable',
    ),
    notes: e['notes'] as String?,
    eventUrl: e['url'] as String?,
    participation: own
        ? Participation.own
        : participationOf(e['myStatus'] as String?, tentative: e['availability'] == 'tentative'),
    editable: own && (e['writable'] as bool? ?? false),
    cancelled: e['cancelled'] as bool? ?? false,
    availability: switch (e['availability']) {
      'free' => Availability.free,
      'tentative' => Availability.tentative,
      'unavailable' => Availability.outOfOffice,
      _ => Availability.busy,
    },
  );
}

/// EventKit's answer for the user's own attendee entry. When the store does not say
/// (no entry for the user, or a status it calls unknown), "show as" decides: an Exchange
/// account marks nobody as the current user and reports every status as unknown, but an
/// invitation that is not accepted shows as tentative. It cannot tell "not answered" from
/// "tentatively accepted"; such a meeting counts as not answered. Anything else counts as
/// accepted: showing a meeting too many is the safer mistake than hiding one.
Participation participationOf(String? status, {bool tentative = false}) => switch (status) {
  'accepted' => Participation.accepted,
  'tentative' => Participation.tentative,
  'declined' => Participation.declined,
  'pending' => Participation.needsAction,
  _ => tentative ? Participation.needsAction : Participation.accepted,
};
