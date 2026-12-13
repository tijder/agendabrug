import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controller.dart';
import '../errors.dart';
import '../l10n/app_localizations.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _server = TextEditingController();

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  void _login() {
    if (_server.text.trim().isEmpty) return;
    ref.read(appProvider.notifier).login(_server.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final state = ref.watch(appProvider);
    final services = ref.watch(servicesProvider);
    final pending = state.pendingLogin;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.sync_alt, size: 48, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                  l10n.appTitle,
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(l10n.loginIntro, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                if (pending == null) ...[
                  TextField(
                    controller: _server,
                    autofocus: true,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: l10n.loginServer,
                      hintText: l10n.loginServerHint,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _login, child: Text(l10n.loginButton)),
                  if (state.loginError case final error?) ...[
                    const SizedBox(height: 12),
                    Text(
                      describeError(l10n, error),
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ] else ...[
                  const Center(child: CircularProgressIndicator()),
                  const SizedBox(height: 16),
                  Text(l10n.loginWaiting, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () => services.openUrl(pending.loginUrl),
                    child: Text(l10n.loginOpenAgain),
                  ),
                  TextButton(
                    onPressed: ref.read(appProvider.notifier).cancelLogin,
                    child: Text(l10n.cancel),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
