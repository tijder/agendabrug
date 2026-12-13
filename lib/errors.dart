import 'package:flutter/foundation.dart';

import 'l10n/app_localizations.dart';
import 'services/remote/remote_calendars.dart';

/// Text for an error, in the user's language. The services have no BuildContext and hold
/// no sentences; they give a code.
String describeError(AppLocalizations l10n, Object error) {
  if (error is! BridgeException) {
    // A bug or a platform failure; its text means nothing to a user.
    debugPrint('[error] unexpected: $error');
    return l10n.errorUnexpected;
  }
  final text = switch (error.code) {
    BridgeError.network => l10n.errorNetwork,
    BridgeError.auth => l10n.errorAuth,
    BridgeError.notFound => l10n.errorNotFound,
    BridgeError.server => l10n.errorServer(error.statusCode ?? 0),
    BridgeError.calendarPermission => l10n.errorCalendarPermission,
    BridgeError.loginTimeout => l10n.errorLoginTimeout,
    BridgeError.safetyStop => l10n.errorSafetyStop(error.detail ?? ''),
    BridgeError.unexpected => l10n.errorUnexpected,
  };
  final showDetail =
      error.detail != null &&
      error.code != BridgeError.safetyStop &&
      error.code != BridgeError.network;
  return showDetail ? '$text — ${error.detail}' : text;
}
