// Renders the screens to PNG so that the layout can be judged without running the app:
//
//   flutter test --tags golden --update-goldens test/screenshots/
@Tags(['golden'])
library;

import 'dart:io';

import 'package:agendabrug/app.dart';
import 'package:agendabrug/controller.dart';
import 'package:agendabrug/models/events.dart';
import 'package:agendabrug/models/settings.dart';
import 'package:agendabrug/services/local/demo_data.dart';
import 'package:agendabrug/services/remote/memory_remote.dart';
import 'package:agendabrug/services/remote/nextcloud_login.dart';
import 'package:agendabrug/services/shell.dart';
import 'package:agendabrug/services/stores.dart';
import 'package:agendabrug/services/sync/sync_index.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.view(File('$fonts/$name').readAsBytesSync().buffer);
  final roboto = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    roboto.addFont(read(f));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(read('MaterialIcons-Regular.otf'))).load();
}

const _work = 'https://cloud.example/cal/work/';
const _personal = 'https://cloud.example/cal/personal/';

Services _services({required bool loggedIn}) => Services(
  local: demoGateway(),
  credentials: MemoryCredentialStore(
    loggedIn
        ? const Credentials(server: 'https://cloud.example', loginName: 'gerben', appPassword: 'x')
        : null,
  ),
  settings: MemorySettingsStore(
    const Settings(
      workCalendarIds: {'work'},
      mirrorCalendarUrl: _work,
      workTargetCalendarId: 'home',
      reverse: {_personal: ReverseMode.busy},
    ),
  ),
  index: MemorySyncIndexStore(),
  shell: Shell(),
  remote: (_) =>
      MemoryRemote(
        calendars: const [
          CalendarInfo(id: _work, name: 'Werk', color: '#0082c9'),
          CalendarInfo(id: _personal, name: 'Persoonlijk', color: '#e9322d'),
          CalendarInfo(id: 'https://cloud.example/cal/family/', name: 'Gezin', color: '#2ca02c'),
        ],
      )..add(
        _personal,
        EventFields(
          title: 'Dentist',
          start: DateTime.now().add(const Duration(days: 2)).toUtc(),
          end: DateTime.now().add(const Duration(days: 2, hours: 1)).toUtc(),
        ),
      ),
  openUrl: (_) async => true,
);

void main() {
  setUpAll(_loadFonts);

  for (final (name, loggedIn, locale, tab) in [
    ('home', true, const Locale('nl'), null),
    ('home_reverse', true, const Locale('nl'), 'Nextcloud → werk'),
    ('home_general', true, const Locale('nl'), 'Algemeen'),
    ('login', false, const Locale('en'), null),
  ]) {
    testWidgets(name, (tester) async {
      tester.view
        ..physicalSize = const Size(900, 1500)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [servicesProvider.overrideWithValue(_services(loggedIn: loggedIn))],
          child: const AgendabrugApp(),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      if (tab != null) {
        await tester.tap(find.text(tab));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await expectLater(find.byType(AgendabrugApp), matchesGoldenFile('goldens/$name.png'));

      // Unmount, so that the sync timer is cancelled.
      await tester.pumpWidget(const SizedBox());
    });
  }
}
