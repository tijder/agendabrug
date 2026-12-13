import '../../models/events.dart';

/// The calendar store of the machine the app runs on (EventKit on macOS).
abstract interface class LocalCalendarGateway {
  /// Asks for access to the calendars; false when the user refused.
  Future<bool> requestAccess();

  Future<List<CalendarInfo>> calendars();

  /// Every event and every occurrence of a series that overlaps the window.
  Future<List<LocalEvent>> events(Set<String> calendarIds, DateTime from, DateTime to);

  /// [marker] goes into the notes, see [markerNote].
  Future<LocalRef> create(String calendarId, EventFields fields, {String? marker});

  /// Changes title, time and location of this event (or this one occurrence). The notes
  /// are only touched when [marker] is given.
  Future<void> update(LocalRef ref, EventFields fields, {String? marker});

  /// An event that is already gone is not an error.
  Future<void> delete(LocalRef ref);

  /// Fires when anything in the store changed, our own writes included.
  Stream<void> get changes;
}
