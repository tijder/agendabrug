import 'package:intl/intl.dart';

import 'controller.dart';
import 'errors.dart';
import 'l10n/app_localizations.dart';

/// One line that says how the sync is doing; shown in the window and in the menu bar.
String statusText(AppLocalizations l10n, AppState state) {
  if (state.syncing) return l10n.syncing;
  if (state.pending) return l10n.statusPending;
  if (state.lastError case final error?) return describeError(l10n, error);
  final report = state.lastReport;
  if (report == null) return l10n.statusNever;
  final toNextcloud = report.remoteCreated + report.remoteUpdated + report.remoteDeleted;
  final toWork = report.localCreated + report.localUpdated + report.localDeleted;
  return [
    l10n.statusLast(DateFormat.Hm(l10n.localeName).format(report.at)),
    report.changes == 0 ? l10n.statusNoChanges : l10n.statusChanges(toNextcloud, toWork),
    if (report.failures.isNotEmpty) l10n.statusFailures(report.failures.length),
  ].join(' · ');
}
