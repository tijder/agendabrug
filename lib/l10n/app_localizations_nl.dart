// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get appTitle => 'Agendabrug';

  @override
  String get loginIntro => 'Houdt je werkagenda op deze Mac en een agenda in Nextcloud gelijk.';

  @override
  String get loginServer => 'Adres van Nextcloud';

  @override
  String get loginServerHint => 'cloud.example.org';

  @override
  String get loginButton => 'Inloggen met Nextcloud';

  @override
  String get loginWaiting => 'Rond het inloggen af in je browser. Dit venster gaat vanzelf verder.';

  @override
  String get loginOpenAgain => 'Browser opnieuw openen';

  @override
  String get cancel => 'Annuleren';

  @override
  String get logout => 'Uitloggen';

  @override
  String get logoutTitle => 'Uitloggen bij Nextcloud?';

  @override
  String get logoutBody =>
      'Het synchroniseren stopt tot je opnieuw inlogt. Wat al gesynchroniseerd is blijft in beide agenda\'s staan.';

  @override
  String account(String user, String server) {
    return '$user op $server';
  }

  @override
  String get syncNow => 'Nu synchroniseren';

  @override
  String get syncing => 'Bezig met synchroniseren…';

  @override
  String get statusNever => 'Nog niet gesynchroniseerd';

  @override
  String get statusPending => 'Wijziging opgeslagen; synchroniseren start zo…';

  @override
  String statusLast(String time) {
    return 'Laatste sync $time';
  }

  @override
  String get statusNoChanges => 'niets gewijzigd';

  @override
  String statusChanges(int toNextcloud, int toWork) {
    return '$toNextcloud naar Nextcloud, $toWork naar werk';
  }

  @override
  String statusFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count problemen',
      one: '1 probleem',
    );
    return '$_temp0';
  }

  @override
  String get menuOpen => 'Agendabrug openen…';

  @override
  String get menuQuit => 'Stoppen';

  @override
  String get accessDenied =>
      'Agendabrug heeft geen toegang tot de agenda\'s op deze Mac. Sta het toe onder Systeeminstellingen → Privacy en beveiliging → Agenda\'s (volledige toegang).';

  @override
  String get retry => 'Opnieuw proberen';

  @override
  String get sectionMirror => 'Werk → Nextcloud';

  @override
  String get mirrorEnabled => 'Werkafspraken naar Nextcloud kopiëren';

  @override
  String get mirrorSources => 'Werkagenda\'s';

  @override
  String get mirrorNoSource => 'Kies minstens één werkagenda; nu wordt er niets gekopieerd.';

  @override
  String get mirrorNoTarget =>
      'Kies de agenda die de werkafspraken ontvangt; nu wordt er niets gekopieerd.';

  @override
  String get reverseNoTarget => 'Kies een werkagenda; zonder worden er geen blokken gemaakt.';

  @override
  String get mirrorTarget => 'Nextcloud-agenda die ze ontvangt';

  @override
  String get mirrorTargetHint =>
      'Gebruik een eigen agenda hiervoor: deze app voegt er afspraken aan toe, wijzigt en verwijdert ze.';

  @override
  String get chooseCalendar => 'Kies een agenda';

  @override
  String get newCalendar => 'Nieuwe agenda in Nextcloud…';

  @override
  String get newCalendarName => 'Naam';

  @override
  String get newCalendarDefault => 'Werk';

  @override
  String get newCalendarHint =>
      'De agenda wordt in je Nextcloud aangemaakt en gekozen als ontvanger van de werkafspraken.';

  @override
  String get newCalendarCreate => 'Aanmaken';

  @override
  String get mirrorFilter => 'Welke meetings';

  @override
  String get participationOwn => 'Van mezelf';

  @override
  String get participationAccepted => 'Geaccepteerd';

  @override
  String get participationTentative => 'Onder voorbehoud';

  @override
  String get participationNeedsAction => 'Niet beantwoord';

  @override
  String get participationDeclined => 'Afgewezen';

  @override
  String get mirrorFilterHint =>
      'De getallen zeggen hoeveel afspraken van de laatste sync onder elke keuze vallen. Meetings onder voorbehoud en onbeantwoorde meetings krijgen een ‘?’ voor de titel. Geeft het werk-account je antwoord niet door, dan telt een meeting die als ‘onder voorbehoud’ in je agenda staat als niet beantwoord.';

  @override
  String get mirrorSkipFree => 'Afspraken waarop ik vrij ben overslaan';

  @override
  String get mirrorSkipFreeHint =>
      'Afspraken die in de werkagenda op ‘vrij’ (beschikbaar) staan blijven daar. Ook handig voor een meeting waarop je niet hebt geantwoord en die toch meekomt: zet hem op het werk op vrij.';

  @override
  String get mirrorEditable => 'Wijzigingen in die Nextcloud-agenda gaan terug naar het werk';

  @override
  String get mirrorEditableHint =>
      'Nieuwe afspraken worden aangemaakt in de werkagenda hieronder, en wijzigingen in je eigen afspraken gaan terug. Meetings van iemand anders worden teruggezet zoals ze waren. Accepteren, afwijzen en mensen uitnodigen kan niet vanuit Nextcloud.';

  @override
  String get sectionReverse => 'Nextcloud → werk';

  @override
  String get reverseTarget => 'Werkagenda die ze ontvangt';

  @override
  String get reverseTargetHint =>
      'Nodig voor blokken en voor wijzigingen die teruggaan naar het werk.';

  @override
  String get reverseCalendars => 'Per Nextcloud-agenda';

  @override
  String get reverseOff => 'Uit';

  @override
  String get reverseBusy => 'Bezet-blok';

  @override
  String get reverseFull => 'Met details';

  @override
  String get reverseIsMirror => 'ontvangt de werkafspraken';

  @override
  String get busyTitle => 'Titel van een bezet-blok';

  @override
  String get skipAllDay => 'Afspraken van een hele dag overslaan';

  @override
  String get workHoursOnly => 'Alleen binnen werktijd';

  @override
  String get workHoursHint =>
      'Avonden en weekenden blijven buiten de werkagenda. Een afspraak die uitsteekt wordt op de rand afgekapt.';

  @override
  String get workFrom => 'Van';

  @override
  String get workUntil => 'Tot';

  @override
  String get outOfOffice => 'Tonen als afwezig';

  @override
  String get outOfOfficeUnsupported =>
      'De gekozen werkagenda biedt op deze Mac geen ‘afwezig’; de blokken tonen als bezet.';

  @override
  String get outOfOfficeHint =>
      'De blokken in de werkagenda krijgen de status ‘afwezig’ (out of office) in plaats van ‘bezet’.';

  @override
  String get skipFree => 'Alleen afspraken waarop ik bezet ben';

  @override
  String get skipFreeHint => 'Afspraken die in Nextcloud op ‘vrij’ staan worden overgeslagen.';

  @override
  String get sectionGeneral => 'Algemeen';

  @override
  String get interval => 'Synchroniseer elke';

  @override
  String minutes(int count) {
    return '$count min';
  }

  @override
  String get daysBack => 'Dagen terug';

  @override
  String get daysAhead => 'Dagen vooruit';

  @override
  String get launchAtLogin => 'Starten bij inloggen';

  @override
  String get launchAtLoginHint =>
      'De app start dan zonder venster: alleen het icoon in de menubalk verschijnt.';

  @override
  String get problems => 'Problemen bij de laatste sync';

  @override
  String get errorNetwork => 'Geen verbinding met Nextcloud.';

  @override
  String get errorAuth => 'Nextcloud weigerde de login. Log uit en opnieuw in.';

  @override
  String get errorNotFound => 'Niet gevonden op de server.';

  @override
  String errorServer(int status) {
    return 'De server antwoordde met een fout ($status).';
  }

  @override
  String get errorCalendarPermission => 'Geen toegang tot de agenda\'s op deze Mac.';

  @override
  String get errorLoginTimeout => 'Het inloggen duurde te lang. Probeer het opnieuw.';

  @override
  String errorSafetyStop(String detail) {
    return 'Gestopt: deze ronde wilde de meeste gesynchroniseerde afspraken verwijderen ($detail). Controleer de gekozen agenda\'s; er is niets verwijderd.';
  }

  @override
  String get errorUnexpected => 'Er ging iets onverwachts mis.';
}
