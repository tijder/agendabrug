import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_nl.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[delegate, ...GlobalMaterialLocalizations.delegates];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('nl')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Agendabrug'**
  String get appTitle;

  /// No description provided for @loginIntro.
  ///
  /// In en, this message translates to:
  /// **'Keeps your work calendar on this Mac and a calendar in Nextcloud in step.'**
  String get loginIntro;

  /// No description provided for @loginServer.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud address'**
  String get loginServer;

  /// No description provided for @loginServerHint.
  ///
  /// In en, this message translates to:
  /// **'cloud.example.org'**
  String get loginServerHint;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Log in with Nextcloud'**
  String get loginButton;

  /// No description provided for @loginWaiting.
  ///
  /// In en, this message translates to:
  /// **'Finish logging in in your browser. This window continues by itself.'**
  String get loginWaiting;

  /// No description provided for @loginOpenAgain.
  ///
  /// In en, this message translates to:
  /// **'Open the browser again'**
  String get loginOpenAgain;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @logoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Log out of Nextcloud?'**
  String get logoutTitle;

  /// No description provided for @logoutBody.
  ///
  /// In en, this message translates to:
  /// **'Syncing stops until you log in again. What was synced stays in both calendars.'**
  String get logoutBody;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'{user} on {server}'**
  String account(String user, String server);

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncing;

  /// No description provided for @statusNever.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get statusNever;

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Change saved; syncing in a moment…'**
  String get statusPending;

  /// No description provided for @statusLast.
  ///
  /// In en, this message translates to:
  /// **'Last sync {time}'**
  String statusLast(String time);

  /// No description provided for @statusNoChanges.
  ///
  /// In en, this message translates to:
  /// **'nothing changed'**
  String get statusNoChanges;

  /// No description provided for @statusChanges.
  ///
  /// In en, this message translates to:
  /// **'{toNextcloud} to Nextcloud, {toWork} to work'**
  String statusChanges(int toNextcloud, int toWork);

  /// No description provided for @statusFailures.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 problem} other{{count} problems}}'**
  String statusFailures(int count);

  /// No description provided for @menuOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Agendabrug…'**
  String get menuOpen;

  /// No description provided for @menuQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get menuQuit;

  /// No description provided for @accessDenied.
  ///
  /// In en, this message translates to:
  /// **'Agendabrug has no access to the calendars on this Mac. Allow it under System Settings → Privacy & Security → Calendars (full access).'**
  String get accessDenied;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @sectionMirror.
  ///
  /// In en, this message translates to:
  /// **'Work → Nextcloud'**
  String get sectionMirror;

  /// No description provided for @mirrorEnabled.
  ///
  /// In en, this message translates to:
  /// **'Copy work events to Nextcloud'**
  String get mirrorEnabled;

  /// No description provided for @mirrorSources.
  ///
  /// In en, this message translates to:
  /// **'Work calendars'**
  String get mirrorSources;

  /// No description provided for @mirrorNoSource.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one work calendar; nothing is copied now.'**
  String get mirrorNoSource;

  /// No description provided for @mirrorNoTarget.
  ///
  /// In en, this message translates to:
  /// **'Choose the calendar that receives the work events; nothing is copied now.'**
  String get mirrorNoTarget;

  /// No description provided for @reverseNoTarget.
  ///
  /// In en, this message translates to:
  /// **'Choose a work calendar; without one no blocks are made.'**
  String get reverseNoTarget;

  /// No description provided for @mirrorTarget.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud calendar that receives them'**
  String get mirrorTarget;

  /// No description provided for @mirrorTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Use a calendar of its own: this app adds, changes and removes events in it.'**
  String get mirrorTargetHint;

  /// No description provided for @chooseCalendar.
  ///
  /// In en, this message translates to:
  /// **'Choose a calendar'**
  String get chooseCalendar;

  /// No description provided for @newCalendar.
  ///
  /// In en, this message translates to:
  /// **'New calendar in Nextcloud…'**
  String get newCalendar;

  /// No description provided for @newCalendarName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get newCalendarName;

  /// No description provided for @newCalendarDefault.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get newCalendarDefault;

  /// No description provided for @newCalendarHint.
  ///
  /// In en, this message translates to:
  /// **'The calendar is created in your Nextcloud and chosen to receive the work events.'**
  String get newCalendarHint;

  /// No description provided for @newCalendarCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get newCalendarCreate;

  /// No description provided for @mirrorFilter.
  ///
  /// In en, this message translates to:
  /// **'Which meetings'**
  String get mirrorFilter;

  /// No description provided for @participationOwn.
  ///
  /// In en, this message translates to:
  /// **'My own'**
  String get participationOwn;

  /// No description provided for @participationAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get participationAccepted;

  /// No description provided for @participationTentative.
  ///
  /// In en, this message translates to:
  /// **'Tentative'**
  String get participationTentative;

  /// No description provided for @participationNeedsAction.
  ///
  /// In en, this message translates to:
  /// **'Not answered'**
  String get participationNeedsAction;

  /// No description provided for @participationDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get participationDeclined;

  /// No description provided for @mirrorFilterHint.
  ///
  /// In en, this message translates to:
  /// **'The numbers say how many events of the last sync fall under each choice. Tentative and unanswered meetings get a “?” in front of their title. When the work account does not pass on your answer, a meeting that shows as tentative in your calendar counts as not answered.'**
  String get mirrorFilterHint;

  /// No description provided for @mirrorSkipFree.
  ///
  /// In en, this message translates to:
  /// **'Skip events on which I am free'**
  String get mirrorSkipFree;

  /// No description provided for @mirrorSkipFreeHint.
  ///
  /// In en, this message translates to:
  /// **'Events shown as “free” in the work calendar stay there. Also useful for a meeting you did not answer that still travels: set it to free at work.'**
  String get mirrorSkipFreeHint;

  /// No description provided for @mirrorEditable.
  ///
  /// In en, this message translates to:
  /// **'Changes in that Nextcloud calendar go back to work'**
  String get mirrorEditable;

  /// No description provided for @mirrorEditableHint.
  ///
  /// In en, this message translates to:
  /// **'New events are created in the work calendar below, and changes to your own appointments travel back. Meetings organised by someone else are put back as they were. Accepting, declining and inviting people is not possible from Nextcloud.'**
  String get mirrorEditableHint;

  /// No description provided for @sectionReverse.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud → work'**
  String get sectionReverse;

  /// No description provided for @reverseTarget.
  ///
  /// In en, this message translates to:
  /// **'Work calendar that receives them'**
  String get reverseTarget;

  /// No description provided for @reverseTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Needed for blocks and for changes that go back to work.'**
  String get reverseTargetHint;

  /// No description provided for @reverseCalendars.
  ///
  /// In en, this message translates to:
  /// **'Per Nextcloud calendar'**
  String get reverseCalendars;

  /// No description provided for @reverseOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get reverseOff;

  /// No description provided for @reverseBusy.
  ///
  /// In en, this message translates to:
  /// **'Busy block'**
  String get reverseBusy;

  /// No description provided for @reverseFull.
  ///
  /// In en, this message translates to:
  /// **'With details'**
  String get reverseFull;

  /// No description provided for @reverseIsMirror.
  ///
  /// In en, this message translates to:
  /// **'receives the work events'**
  String get reverseIsMirror;

  /// No description provided for @busyTitle.
  ///
  /// In en, this message translates to:
  /// **'Title of a busy block'**
  String get busyTitle;

  /// No description provided for @skipAllDay.
  ///
  /// In en, this message translates to:
  /// **'Skip all-day events'**
  String get skipAllDay;

  /// No description provided for @workHoursOnly.
  ///
  /// In en, this message translates to:
  /// **'Only during working hours'**
  String get workHoursOnly;

  /// No description provided for @workHoursHint.
  ///
  /// In en, this message translates to:
  /// **'Evenings and weekends stay out of the work calendar. An event that sticks out is cut off at the edge.'**
  String get workHoursHint;

  /// No description provided for @workFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get workFrom;

  /// No description provided for @workUntil.
  ///
  /// In en, this message translates to:
  /// **'Until'**
  String get workUntil;

  /// No description provided for @outOfOffice.
  ///
  /// In en, this message translates to:
  /// **'Show as out of office'**
  String get outOfOffice;

  /// No description provided for @outOfOfficeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The chosen work calendar does not offer “out of office” on this Mac; the blocks show as busy.'**
  String get outOfOfficeUnsupported;

  /// No description provided for @outOfOfficeHint.
  ///
  /// In en, this message translates to:
  /// **'The blocks in the work calendar get the status “out of office” instead of “busy”.'**
  String get outOfOfficeHint;

  /// No description provided for @skipFree.
  ///
  /// In en, this message translates to:
  /// **'Only events on which I am busy'**
  String get skipFree;

  /// No description provided for @skipFreeHint.
  ///
  /// In en, this message translates to:
  /// **'Events shown as “free” in Nextcloud are skipped.'**
  String get skipFreeHint;

  /// No description provided for @sectionGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get sectionGeneral;

  /// No description provided for @interval.
  ///
  /// In en, this message translates to:
  /// **'Sync every'**
  String get interval;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutes(int count);

  /// No description provided for @daysBack.
  ///
  /// In en, this message translates to:
  /// **'Days back'**
  String get daysBack;

  /// No description provided for @daysAhead.
  ///
  /// In en, this message translates to:
  /// **'Days ahead'**
  String get daysAhead;

  /// No description provided for @launchAtLogin.
  ///
  /// In en, this message translates to:
  /// **'Start at login'**
  String get launchAtLogin;

  /// No description provided for @launchAtLoginHint.
  ///
  /// In en, this message translates to:
  /// **'The app then starts without a window: only the icon in the menu bar appears.'**
  String get launchAtLoginHint;

  /// No description provided for @problems.
  ///
  /// In en, this message translates to:
  /// **'Problems in the last sync'**
  String get problems;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection to Nextcloud.'**
  String get errorNetwork;

  /// No description provided for @errorAuth.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud refused the login. Log out and log in again.'**
  String get errorAuth;

  /// No description provided for @errorNotFound.
  ///
  /// In en, this message translates to:
  /// **'Not found on the server.'**
  String get errorNotFound;

  /// No description provided for @errorServer.
  ///
  /// In en, this message translates to:
  /// **'The server answered with an error ({status}).'**
  String errorServer(int status);

  /// No description provided for @errorCalendarPermission.
  ///
  /// In en, this message translates to:
  /// **'No access to the calendars on this Mac.'**
  String get errorCalendarPermission;

  /// No description provided for @errorLoginTimeout.
  ///
  /// In en, this message translates to:
  /// **'Logging in took too long. Try again.'**
  String get errorLoginTimeout;

  /// No description provided for @errorSafetyStop.
  ///
  /// In en, this message translates to:
  /// **'Stopped: this run wanted to delete most synced events ({detail}). Check the chosen calendars; nothing was deleted.'**
  String errorSafetyStop(String detail);

  /// No description provided for @errorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something unexpected went wrong.'**
  String get errorUnexpected;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'nl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'nl':
      return AppLocalizationsNl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
