// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Agendabrug';

  @override
  String get loginIntro =>
      'Keeps your work calendar on this Mac and a calendar in Nextcloud in step.';

  @override
  String get loginServer => 'Nextcloud address';

  @override
  String get loginServerHint => 'cloud.example.org';

  @override
  String get loginButton => 'Log in with Nextcloud';

  @override
  String get loginWaiting => 'Finish logging in in your browser. This window continues by itself.';

  @override
  String get loginOpenAgain => 'Open the browser again';

  @override
  String get cancel => 'Cancel';

  @override
  String get logout => 'Log out';

  @override
  String get logoutTitle => 'Log out of Nextcloud?';

  @override
  String get logoutBody =>
      'Syncing stops until you log in again. What was synced stays in both calendars.';

  @override
  String account(String user, String server) {
    return '$user on $server';
  }

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncing => 'Syncing…';

  @override
  String get statusNever => 'Not synced yet';

  @override
  String get statusPending => 'Change saved; syncing in a moment…';

  @override
  String statusLast(String time) {
    return 'Last sync $time';
  }

  @override
  String get statusNoChanges => 'nothing changed';

  @override
  String statusChanges(int toNextcloud, int toWork) {
    return '$toNextcloud to Nextcloud, $toWork to work';
  }

  @override
  String statusFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count problems',
      one: '1 problem',
    );
    return '$_temp0';
  }

  @override
  String get menuOpen => 'Open Agendabrug…';

  @override
  String get menuQuit => 'Quit';

  @override
  String get accessDenied =>
      'Agendabrug has no access to the calendars on this Mac. Allow it under System Settings → Privacy & Security → Calendars (full access).';

  @override
  String get retry => 'Try again';

  @override
  String get sectionMirror => 'Work → Nextcloud';

  @override
  String get mirrorEnabled => 'Copy work events to Nextcloud';

  @override
  String get mirrorSources => 'Work calendars';

  @override
  String get mirrorNoSource => 'Choose at least one work calendar; nothing is copied now.';

  @override
  String get mirrorNoTarget =>
      'Choose the calendar that receives the work events; nothing is copied now.';

  @override
  String get reverseNoTarget => 'Choose a work calendar; without one no blocks are made.';

  @override
  String get mirrorTarget => 'Nextcloud calendar that receives them';

  @override
  String get mirrorTargetHint =>
      'Use a calendar of its own: this app adds, changes and removes events in it.';

  @override
  String get chooseCalendar => 'Choose a calendar';

  @override
  String get newCalendar => 'New calendar in Nextcloud…';

  @override
  String get newCalendarName => 'Name';

  @override
  String get newCalendarDefault => 'Work';

  @override
  String get newCalendarHint =>
      'The calendar is created in your Nextcloud and chosen to receive the work events.';

  @override
  String get newCalendarCreate => 'Create';

  @override
  String get mirrorFilter => 'Which meetings';

  @override
  String get participationOwn => 'My own';

  @override
  String get participationAccepted => 'Accepted';

  @override
  String get participationTentative => 'Tentative';

  @override
  String get participationNeedsAction => 'Not answered';

  @override
  String get participationDeclined => 'Declined';

  @override
  String get mirrorFilterHint =>
      'The numbers say how many events of the last sync fall under each choice. Tentative and unanswered meetings get a “?” in front of their title. When the work account does not pass on your answer, a meeting that shows as tentative in your calendar counts as not answered.';

  @override
  String get mirrorSkipFree => 'Skip events on which I am free';

  @override
  String get mirrorSkipFreeHint =>
      'Events shown as “free” in the work calendar stay there. Also useful for a meeting you did not answer that still travels: set it to free at work.';

  @override
  String get mirrorEditable => 'Changes in that Nextcloud calendar go back to work';

  @override
  String get mirrorEditableHint =>
      'New events are created in the work calendar below, and changes to your own appointments travel back. Meetings organised by someone else are put back as they were. Accepting, declining and inviting people is not possible from Nextcloud.';

  @override
  String get sectionReverse => 'Nextcloud → work';

  @override
  String get reverseTarget => 'Work calendar that receives them';

  @override
  String get reverseTargetHint => 'Needed for blocks and for changes that go back to work.';

  @override
  String get reverseCalendars => 'Per Nextcloud calendar';

  @override
  String get reverseOff => 'Off';

  @override
  String get reverseBusy => 'Busy block';

  @override
  String get reverseFull => 'With details';

  @override
  String get reverseIsMirror => 'receives the work events';

  @override
  String get busyTitle => 'Title of a busy block';

  @override
  String get skipAllDay => 'Skip all-day events';

  @override
  String get workHoursOnly => 'Only during working hours';

  @override
  String get workHoursHint =>
      'Evenings and weekends stay out of the work calendar. An event that sticks out is cut off at the edge.';

  @override
  String get workFrom => 'From';

  @override
  String get workUntil => 'Until';

  @override
  String get outOfOffice => 'Show as out of office';

  @override
  String get outOfOfficeUnsupported =>
      'The chosen work calendar does not offer “out of office” on this Mac; the blocks show as busy.';

  @override
  String get outOfOfficeHint =>
      'The blocks in the work calendar get the status “out of office” instead of “busy”.';

  @override
  String get skipFree => 'Only events on which I am busy';

  @override
  String get skipFreeHint => 'Events shown as “free” in Nextcloud are skipped.';

  @override
  String get sectionGeneral => 'General';

  @override
  String get interval => 'Sync every';

  @override
  String minutes(int count) {
    return '$count min';
  }

  @override
  String get daysBack => 'Days back';

  @override
  String get daysAhead => 'Days ahead';

  @override
  String get launchAtLogin => 'Start at login';

  @override
  String get launchAtLoginHint =>
      'The app then starts without a window: only the icon in the menu bar appears.';

  @override
  String get problems => 'Problems in the last sync';

  @override
  String get errorNetwork => 'No connection to Nextcloud.';

  @override
  String get errorAuth => 'Nextcloud refused the login. Log out and log in again.';

  @override
  String get errorNotFound => 'Not found on the server.';

  @override
  String errorServer(int status) {
    return 'The server answered with an error ($status).';
  }

  @override
  String get errorCalendarPermission => 'No access to the calendars on this Mac.';

  @override
  String get errorLoginTimeout => 'Logging in took too long. Try again.';

  @override
  String errorSafetyStop(String detail) {
    return 'Stopped: this run wanted to delete most synced events ($detail). Check the chosen calendars; nothing was deleted.';
  }

  @override
  String get errorUnexpected => 'Something unexpected went wrong.';
}
