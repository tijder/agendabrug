import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'controller.dart';
import 'l10n/app_localizations.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'status_text.dart';

class AgendabrugApp extends ConsumerStatefulWidget {
  const AgendabrugApp({super.key});

  @override
  ConsumerState<AgendabrugApp> createState() => _AgendabrugAppState();
}

class _AgendabrugAppState extends ConsumerState<AgendabrugApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(appProvider.notifier).start());
  }

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) => ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B6E99), brightness: brightness),
      visualDensity: VisualDensity.compact,
    );
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: const _Root(),
    );
  }
}

class _Root extends ConsumerWidget {
  const _Root();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appProvider);

    // The menu bar shows the same status line as the window, in the same language.
    ref.listen(appProvider, (_, next) => _updateMenu(ref, l10n, next));
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateMenu(ref, l10n, state));

    if (!state.ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return state.credentials == null ? const LoginScreen() : const HomeScreen();
  }

  void _updateMenu(WidgetRef ref, AppLocalizations l10n, AppState state) {
    ref
        .read(servicesProvider)
        .shell
        .setMenu(
          status: statusText(l10n, state),
          sync: l10n.syncNow,
          open: l10n.menuOpen,
          quit: l10n.menuQuit,
          busy: state.syncing || state.credentials == null,
        );
  }
}
