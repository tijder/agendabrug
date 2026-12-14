import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../controller.dart';
import '../errors.dart';
import '../l10n/app_localizations.dart';
import '../models/events.dart';
import '../models/settings.dart';
import '../services/launch_agent.dart';
import '../status_text.dart';

/// Status at the top, always in view; below it the settings, one tab per direction.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appProvider);
    final app = ref.read(appProvider.notifier);
    final s = state.settings;
    // Unknown (no calendar chosen yet) counts as supported: nothing to warn about.
    final outOfOfficeSupported =
        state.localCalendars
            .where((c) => c.id == s.workTargetCalendarId)
            .firstOrNull
            ?.outOfOfficeSupported ??
        true;
    final meetings = state.lastReport?.meetings ?? const <Participation, int>{};
    final reverseInUse =
        s.mirrorEditable ||
        s.reverse.entries.any((e) => e.value != ReverseMode.off && e.key != s.mirrorCalendarUrl);

    return Scaffold(
      // The list is as wide as the window, so that it scrolls wherever the pointer is; the
      // padding keeps the content in a readable column.
      body: DefaultTabController(
        length: 3,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = math.max(16.0, (box.maxWidth - 720) / 2);
            // Each list is as wide as the window, so that it scrolls wherever the pointer
            // is; the padding keeps the content in a readable column.
            Widget page(List<Widget> children) => ListView(
              padding: EdgeInsets.fromLTRB(side, 0, side, 16),
              children: [_Section(children: children)],
            );
            return Column(
              children: [
                // Stays in view: the state of the sync and the button to start one.
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 16, side, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StatusCard(state: state),
                      if (!state.calendarAccess)
                        _Notice(
                          text: l10n.accessDenied,
                          action: l10n.retry,
                          onAction: app.loadCalendars,
                        ),
                      if (state.calendarError case final error?)
                        _Notice(
                          text: describeError(l10n, error),
                          action: l10n.retry,
                          onAction: app.loadCalendars,
                        ),
                      const SizedBox(height: 4),
                      TabBar(
                        tabs: [
                          Tab(text: l10n.sectionMirror),
                          Tab(text: l10n.sectionReverse),
                          Tab(text: l10n.sectionGeneral),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      page([
                        SwitchListTile(
                          title: Text(l10n.mirrorEnabled),
                          value: s.mirrorEnabled,
                          onChanged: (v) => app.update(s.copyWith(mirrorEnabled: v)),
                        ),
                        if (s.mirrorEnabled) ...[
                          _Label(l10n.mirrorSources),
                          for (final calendar in state.localCalendars)
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Row(
                                children: [
                                  _Dot(calendar.color),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(calendar.name)),
                                ],
                              ),
                              subtitle: calendar.account == null ? null : Text(calendar.account!),
                              value: s.workCalendarIds.contains(calendar.id),
                              onChanged: (on) => app.update(
                                s.copyWith(
                                  workCalendarIds: on!
                                      ? {...s.workCalendarIds, calendar.id}
                                      : s.workCalendarIds.difference({calendar.id}),
                                ),
                              ),
                            ),
                          if (state.localCalendars.isNotEmpty &&
                              !state.localCalendars.any((c) => s.workCalendarIds.contains(c.id)))
                            _Hint(l10n.mirrorNoSource, warning: true),
                          _CalendarPicker(
                            label: l10n.mirrorTarget,
                            hint: l10n.mirrorTargetHint,
                            missing: l10n.mirrorNoTarget,
                            calendars: state.remoteCalendars.where((c) => c.writable).toList(),
                            value: s.mirrorCalendarUrl,
                            onChanged: (id) => app.update(s.copyWith(mirrorCalendarUrl: () => id)),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: TextButton.icon(
                              icon: const Icon(Icons.add),
                              label: Text(l10n.newCalendar),
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (_) => const _NewCalendarDialog(),
                              ),
                            ),
                          ),
                          _Label(l10n.mirrorFilter),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final p in Participation.values)
                                  FilterChip(
                                    label: Text(
                                      meetings.isEmpty
                                          ? _participation(l10n, p)
                                          : '${_participation(l10n, p)} · ${meetings[p] ?? 0}',
                                    ),
                                    selected: s.include.contains(p),
                                    onSelected: (on) => app.update(
                                      s.copyWith(
                                        include: on ? {...s.include, p} : s.include.difference({p}),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _Hint(l10n.mirrorFilterHint),
                          SwitchListTile(
                            title: Text(l10n.mirrorSkipFree),
                            subtitle: Text(l10n.mirrorSkipFreeHint),
                            value: s.mirrorSkipFree,
                            onChanged: (v) => app.update(s.copyWith(mirrorSkipFree: v)),
                          ),
                          SwitchListTile(
                            title: Text(l10n.mirrorEditable),
                            subtitle: Text(l10n.mirrorEditableHint),
                            isThreeLine: true,
                            value: s.mirrorEditable,
                            onChanged: (v) => app.update(s.copyWith(mirrorEditable: v)),
                          ),
                        ],
                      ]),
                      page([
                        _CalendarPicker(
                          label: l10n.reverseTarget,
                          hint: l10n.reverseTargetHint,
                          missing: reverseInUse ? l10n.reverseNoTarget : null,
                          calendars: state.localCalendars.where((c) => c.writable).toList(),
                          value: s.workTargetCalendarId,
                          onChanged: (id) => app.update(s.copyWith(workTargetCalendarId: () => id)),
                        ),
                        _Label(l10n.reverseCalendars),
                        for (final calendar in state.remoteCalendars)
                          ListTile(
                            dense: true,
                            leading: _Dot(calendar.color),
                            title: Text(calendar.name),
                            subtitle: calendar.id == s.mirrorCalendarUrl
                                ? Text(l10n.reverseIsMirror)
                                : null,
                            trailing: calendar.id == s.mirrorCalendarUrl
                                ? null
                                : SegmentedButton<ReverseMode>(
                                    showSelectedIcon: false,
                                    segments: [
                                      ButtonSegment(
                                        value: ReverseMode.off,
                                        label: Text(l10n.reverseOff),
                                      ),
                                      ButtonSegment(
                                        value: ReverseMode.busy,
                                        label: Text(l10n.reverseBusy),
                                      ),
                                      ButtonSegment(
                                        value: ReverseMode.full,
                                        label: Text(l10n.reverseFull),
                                      ),
                                    ],
                                    selected: {s.reverse[calendar.id] ?? ReverseMode.off},
                                    onSelectionChanged: (mode) => app.update(
                                      s.copyWith(reverse: {...s.reverse, calendar.id: mode.single}),
                                    ),
                                  ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: _BusyTitleField(
                            label: l10n.busyTitle,
                            value: s.busyTitle,
                            onChanged: (title) => app.update(
                              ref.read(appProvider).settings.copyWith(busyTitle: title),
                            ),
                          ),
                        ),
                        SwitchListTile(
                          title: Text(l10n.skipAllDay),
                          value: s.skipAllDay,
                          onChanged: (v) => app.update(s.copyWith(skipAllDay: v)),
                        ),
                        SwitchListTile(
                          title: Text(l10n.skipFree),
                          subtitle: Text(l10n.skipFreeHint),
                          value: s.skipFree,
                          onChanged: (v) => app.update(s.copyWith(skipFree: v)),
                        ),
                        SwitchListTile(
                          title: Text(l10n.outOfOffice),
                          subtitle: Text(
                            outOfOfficeSupported
                                ? l10n.outOfOfficeHint
                                : l10n.outOfOfficeUnsupported,
                          ),
                          // The stored choice is kept; it simply does nothing on this calendar.
                          value: s.outOfOffice && outOfOfficeSupported,
                          onChanged: outOfOfficeSupported
                              ? (v) => app.update(s.copyWith(outOfOffice: v))
                              : null,
                        ),
                        SwitchListTile(
                          title: Text(l10n.workHoursOnly),
                          subtitle: Text(l10n.workHoursHint),
                          value: s.workHoursOnly,
                          onChanged: (v) => app.update(s.copyWith(workHoursOnly: v)),
                        ),
                        if (s.workHoursOnly) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (var day = 1; day <= 7; day++)
                                  FilterChip(
                                    // 2024-01-01 was a Monday.
                                    label: Text(
                                      DateFormat.E(l10n.localeName).format(DateTime(2024, 1, day)),
                                    ),
                                    selected: s.workDays.contains(day),
                                    onSelected: (on) => app.update(
                                      s.copyWith(
                                        workDays: on
                                            ? {...s.workDays, day}
                                            : s.workDays.difference({day}),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _NumberTile(
                            label: l10n.workFrom,
                            value: s.workStartMinutes,
                            options: [for (var m = 0; m < s.workEndMinutes; m += 30) m],
                            format: _clock,
                            onChanged: (v) => app.update(s.copyWith(workStartMinutes: v)),
                          ),
                          _NumberTile(
                            label: l10n.workUntil,
                            value: s.workEndMinutes,
                            options: [
                              for (var m = s.workStartMinutes + 30; m <= 24 * 60; m += 30) m,
                            ],
                            format: _clock,
                            onChanged: (v) => app.update(s.copyWith(workEndMinutes: v)),
                          ),
                        ],
                      ]),
                      page([
                        _NumberTile(
                          label: l10n.interval,
                          value: s.intervalMinutes,
                          options: const [5, 15, 30, 60],
                          format: l10n.minutes,
                          onChanged: (v) => app.update(s.copyWith(intervalMinutes: v)),
                        ),
                        _NumberTile(
                          label: l10n.daysBack,
                          value: s.daysBack,
                          options: const [0, 7, 14, 30],
                          onChanged: (v) => app.update(s.copyWith(daysBack: v)),
                        ),
                        _NumberTile(
                          label: l10n.daysAhead,
                          value: s.daysAhead,
                          options: const [30, 60, 90, 180, 365],
                          onChanged: (v) => app.update(s.copyWith(daysAhead: v)),
                        ),
                        if (LaunchAgent.supported)
                          SwitchListTile(
                            title: Text(l10n.launchAtLogin),
                            subtitle: Text(l10n.launchAtLoginHint),
                            value: state.launchAtLogin,
                            onChanged: app.setLaunchAtLogin,
                          ),
                      ]),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

String _clock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

String _participation(AppLocalizations l10n, Participation p) => switch (p) {
  Participation.own => l10n.participationOwn,
  Participation.accepted => l10n.participationAccepted,
  Participation.tentative => l10n.participationTentative,
  Participation.needsAction => l10n.participationNeedsAction,
  Participation.declined => l10n.participationDeclined,
};

class _StatusCard extends ConsumerWidget {
  const _StatusCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final app = ref.read(appProvider.notifier);
    final credentials = state.credentials!;
    final failures = state.lastReport?.failures ?? const [];
    final failed = state.lastError != null || failures.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        statusText(l10n, state),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: failed ? theme.colorScheme.error : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.account(
                          credentials.loginName,
                          Uri.tryParse(credentials.server)?.host ?? credentials.server,
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: () async {
                    final sure = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(l10n.logoutTitle),
                        content: SizedBox(width: 360, child: Text(l10n.logoutBody)),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: Text(l10n.cancel),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: Text(l10n.logout),
                          ),
                        ],
                      ),
                    );
                    if (sure ?? false) await app.logout();
                  },
                  child: Text(l10n.logout),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: state.syncing ? null : app.syncNow,
                  icon: state.syncing || state.pending
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: Text(l10n.syncNow),
                ),
              ],
            ),
            if (failures.isNotEmpty) ...[
              const Divider(height: 24),
              Text(l10n.problems, style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              for (final failure in failures.take(10))
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    [?failure.title, describeError(l10n, failure.error)].join(': '),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(top: 12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.warning = false});

  final String text;

  /// Something is missing and nothing happens until it is chosen.
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: warning ? theme.colorScheme.error : null),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.action, required this.onAction});

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: scheme.errorContainer,
      child: ListTile(
        title: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
        trailing: TextButton(onPressed: onAction, child: Text(action)),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.hex);

  final String? hex;

  @override
  Widget build(BuildContext context) {
    final match = RegExp(r'^#([0-9a-fA-F]{6})').firstMatch(hex ?? '');
    final color = match == null
        ? Theme.of(context).colorScheme.outline
        : Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _CalendarPicker extends StatelessWidget {
  const _CalendarPicker({
    required this.label,
    required this.hint,
    required this.calendars,
    required this.value,
    required this.onChanged,
    this.missing,
  });

  final String label;
  final String hint;

  /// Shown instead of the hint while no calendar is chosen and one is needed.
  final String? missing;
  final List<CalendarInfo> calendars;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // A stored choice that no longer exists shows as "choose", not as a crash.
    final known = calendars.any((c) => c.id == value) ? value : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: DropdownButtonFormField<String?>(
        key: ValueKey('$label|$known|${calendars.length}'),
        initialValue: known,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          helperText: hint,
          helperMaxLines: 3,
          // Only once the list is there: before that nothing can be chosen yet.
          errorText: known == null && calendars.isNotEmpty ? missing : null,
          errorMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(l10n.chooseCalendar)),
          for (final c in calendars)
            DropdownMenuItem<String?>(
              value: c.id,
              child: Text(
                c.account == null ? c.name : '${c.name} · ${c.account}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Asks for a name and creates the calendar in Nextcloud. It stays open while the server
/// is asked, and shows the reason when that fails.
class _NewCalendarDialog extends ConsumerStatefulWidget {
  const _NewCalendarDialog();

  @override
  ConsumerState<_NewCalendarDialog> createState() => _NewCalendarDialogState();
}

class _NewCalendarDialogState extends ConsumerState<_NewCalendarDialog> {
  late final _name = TextEditingController();
  var _busy = false;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_name.text.isEmpty) _name.text = AppLocalizations.of(context)!.newCalendarDefault;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).createMirrorCalendar(_name.text);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.newCalendar),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: l10n.newCalendarName,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _create(),
            ),
            const SizedBox(height: 8),
            Text(l10n.newCalendarHint, style: Theme.of(context).textTheme.bodySmall),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(
                describeError(l10n, error),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _busy ? null : _create, child: Text(l10n.newCalendarCreate)),
      ],
    );
  }
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.format,
  });

  final String label;
  final int value;
  final List<int> options;
  final ValueChanged<int> onChanged;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(label),
    trailing: DropdownButton<int>(
      value: value,
      underline: const SizedBox.shrink(),
      items: [
        for (final option in {...options, value}.toList()..sort())
          DropdownMenuItem(value: option, child: Text(format?.call(option) ?? '$option')),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    ),
  );
}

/// Saves when the field is left or submitted, not on every keystroke: each save rewrites
/// every block in the work calendar.
class _BusyTitleField extends StatefulWidget {
  const _BusyTitleField({required this.label, required this.value, required this.onChanged});

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_BusyTitleField> createState() => _BusyTitleFieldState();
}

class _BusyTitleFieldState extends State<_BusyTitleField> {
  late final _controller = TextEditingController(text: widget.value);
  late final _focus = FocusNode()..addListener(_onFocus);

  void _onFocus() {
    if (!_focus.hasFocus) _commit();
  }

  void _commit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty && text != widget.value) widget.onChanged(text);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focus,
    decoration: InputDecoration(labelText: widget.label, border: const OutlineInputBorder()),
    onSubmitted: (_) => _commit(),
  );
}
