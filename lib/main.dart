import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'controller.dart';
import 'services/local/demo_data.dart';
import 'services/local/eventkit_gateway.dart';
import 'services/shell.dart';
import 'services/stores.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final directory = await getApplicationSupportDirectory();
  final files = FileStore(directory);
  final services = Services(
    // Only macOS has the calendar store this app is about. Elsewhere it runs on sample
    // events, which is enough to try the interface and the Nextcloud side.
    local: Platform.isMacOS ? EventKitGateway() : demoGateway(),
    credentials: FileCredentialStore(directory, legacy: KeychainCredentialStore()),
    settings: files,
    index: FileSyncIndex(files),
    shell: Shell(),
  );
  runApp(
    ProviderScope(
      overrides: [servicesProvider.overrideWithValue(services)],
      child: const AgendabrugApp(),
    ),
  );
}
