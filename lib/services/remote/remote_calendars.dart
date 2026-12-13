import '../../models/events.dart';

/// The calendars on the CalDAV server.
abstract interface class RemoteCalendars {
  Future<List<CalendarInfo>> calendars();

  /// Every event that overlaps the window, series expanded into their occurrences.
  Future<List<RemoteEvent>> events(String calendarUrl, DateTime from, DateTime to);

  /// Writes a calendar object and returns its new etag, if the server gave one. With
  /// [etag] the write only succeeds on that version; a mismatch is retried without it by
  /// the implementation, because the caller only ever writes objects it owns.
  Future<String?> put(String href, String ics, {String? etag});

  /// An object that is already gone is not an error.
  Future<void> delete(String href);

  /// Makes a new, empty calendar for events and returns it.
  Future<CalendarInfo> createCalendar(String name);
}

enum BridgeError {
  network,
  auth,
  notFound,
  server,
  calendarPermission,
  loginTimeout,

  /// A run wanted to delete most of what it manages; nothing was deleted.
  safetyStop,
  unexpected,
}

class BridgeException implements Exception {
  const BridgeException(this.code, {this.statusCode, this.detail});

  final BridgeError code;
  final int? statusCode;

  /// Technical detail (a URL, an XML error); language-neutral.
  final String? detail;

  @override
  String toString() => 'BridgeException(${code.name}, $statusCode): ${detail ?? ''}';
}
