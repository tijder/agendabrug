import '../../models/events.dart';
import 'ics.dart';
import 'remote_calendars.dart';

/// A CalDAV server in memory. It stores the calendar objects as text and reads them back
/// through the same parser the real client uses.
class MemoryRemote implements RemoteCalendars {
  MemoryRemote({List<CalendarInfo>? calendars})
    : _calendars =
          calendars ??
          const [
            CalendarInfo(id: 'https://cloud.example/cal/work/', name: 'Work'),
            CalendarInfo(id: 'https://cloud.example/cal/personal/', name: 'Personal'),
          ];

  List<CalendarInfo> _calendars;
  final Map<String, (String ics, String etag)> objects = {};
  var _version = 0;
  var _next = 0;

  /// Every event in a calendar, regardless of the window.
  List<RemoteEvent> all(String calendarUrl) => [
    for (final entry in objects.entries)
      if (entry.key.startsWith(calendarUrl))
        for (final e in parseIcs(entry.value.$1))
          RemoteEvent(
            href: entry.key,
            etag: entry.value.$2,
            uid: e.uid,
            recurrenceId: e.recurrenceId,
            bridgeId: e.bridgeId,
            cancelled: e.cancelled,
            transparent: e.transparent,
            fields: e.fields,
          ),
  ];

  RemoteEvent? byTitle(String calendarUrl, String title) =>
      all(calendarUrl).where((e) => e.fields.title == title).firstOrNull;

  /// Adds an event as if the user made it in Nextcloud; returns its href.
  String add(String calendarUrl, EventFields fields) {
    final uid = 'user-${_next++}';
    final href = '$calendarUrl$uid.ics';
    objects[href] = (buildIcs(uid: uid, fields: fields), '"${_version++}"');
    return href;
  }

  /// Changes an event as if the user did so in Nextcloud, keeping uid and bridge id.
  void edit(String href, EventFields fields) {
    final old = parseIcs(objects[href]!.$1).single;
    objects[href] = (
      buildIcs(uid: old.uid, fields: fields, bridgeId: old.bridgeId),
      '"${_version++}"',
    );
  }

  @override
  Future<List<CalendarInfo>> calendars() async => _calendars;

  @override
  Future<List<RemoteEvent>> events(String calendarUrl, DateTime from, DateTime to) async => [
    for (final e in all(calendarUrl))
      if (e.fields.end.isAfter(from) && e.fields.start.isBefore(to)) e,
  ];

  @override
  Future<String?> put(String href, String ics, {String? etag}) async {
    final tag = '"${_version++}"';
    objects[href] = (ics, tag);
    return tag;
  }

  @override
  Future<void> delete(String href) async => objects.remove(href);

  @override
  Future<CalendarInfo> createCalendar(String name) async {
    final calendar = CalendarInfo(id: 'https://cloud.example/cal/new-${_next++}/', name: name);
    _calendars = [..._calendars, calendar];
    return calendar;
  }
}
