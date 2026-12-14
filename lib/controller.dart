import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/events.dart';
import 'models/settings.dart';
import 'services/launch_agent.dart';
import 'services/local/local_calendar_gateway.dart';
import 'services/remote/caldav_client.dart';
import 'services/remote/nextcloud_login.dart';
import 'services/remote/remote_calendars.dart';
import 'services/shell.dart';
import 'services/stores.dart';
import 'services/sync/sync_engine.dart';
import 'services/sync/sync_index.dart';

/// Everything the app talks to. `main` supplies the real ones, tests their doubles.
class Services {
  Services({
    required this.local,
    required this.credentials,
    required this.settings,
    required this.index,
    required this.shell,
    RemoteCalendars Function(Credentials)? remote,
    NextcloudLogin? login,
    Future<bool> Function(String url)? openUrl,
    LaunchAgent? launchAgent,
  }) : remote = remote ?? _calDav,
       login = login ?? NextcloudLogin(),
       openUrl = openUrl ?? _launch,
       launchAgent = launchAgent ?? LaunchAgent();

  final LocalCalendarGateway local;
  final CredentialStore credentials;
  final SettingsStore settings;
  final SyncIndexStore index;
  final Shell shell;
  final RemoteCalendars Function(Credentials) remote;
  final NextcloudLogin login;
  final Future<bool> Function(String url) openUrl;
  final LaunchAgent launchAgent;

  static RemoteCalendars _calDav(Credentials c) =>
      CalDavClient(baseUrl: c.server, username: c.loginName, password: c.appPassword);

  static Future<bool> _launch(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

final servicesProvider = Provider<Services>((ref) => throw UnimplementedError('override in main'));

class AppState {
  const AppState({
    this.ready = false,
    this.credentials,
    this.pendingLogin,
    this.loginError,
    this.settings = const Settings(),
    this.calendarAccess = true,
    this.localCalendars = const [],
    this.remoteCalendars = const [],
    this.calendarError,
    this.syncing = false,
    this.pending = false,
    this.lastReport,
    this.lastError,
    this.launchAtLogin = false,
  });

  /// Stored state has been read.
  final bool ready;
  final Credentials? credentials;

  /// The user is signing in in their browser.
  final PendingLogin? pendingLogin;
  final Object? loginError;
  final Settings settings;
  final bool calendarAccess;
  final List<CalendarInfo> localCalendars;
  final List<CalendarInfo> remoteCalendars;

  /// Why the calendar lists could not be loaded.
  final Object? calendarError;
  final bool syncing;

  /// A setting was changed and the run that applies it has not started yet.
  final bool pending;
  final SyncReport? lastReport;

  /// A run that failed as a whole.
  final Object? lastError;
  final bool launchAtLogin;

  AppState copyWith({
    bool? ready,
    Credentials? Function()? credentials,
    PendingLogin? Function()? pendingLogin,
    Object? Function()? loginError,
    Settings? settings,
    bool? calendarAccess,
    List<CalendarInfo>? localCalendars,
    List<CalendarInfo>? remoteCalendars,
    Object? Function()? calendarError,
    bool? syncing,
    bool? pending,
    SyncReport? Function()? lastReport,
    Object? Function()? lastError,
    bool? launchAtLogin,
  }) => AppState(
    ready: ready ?? this.ready,
    credentials: credentials == null ? this.credentials : credentials(),
    pendingLogin: pendingLogin == null ? this.pendingLogin : pendingLogin(),
    loginError: loginError == null ? this.loginError : loginError(),
    settings: settings ?? this.settings,
    calendarAccess: calendarAccess ?? this.calendarAccess,
    localCalendars: localCalendars ?? this.localCalendars,
    remoteCalendars: remoteCalendars ?? this.remoteCalendars,
    calendarError: calendarError == null ? this.calendarError : calendarError(),
    syncing: syncing ?? this.syncing,
    pending: pending ?? this.pending,
    lastReport: lastReport == null ? this.lastReport : lastReport(),
    lastError: lastError == null ? this.lastError : lastError(),
    launchAtLogin: launchAtLogin ?? this.launchAtLogin,
  );
}

final appProvider = NotifierProvider<AppController, AppState>(AppController.new);

class AppController extends Notifier<AppState> {
  late Services _s;
  RemoteCalendars? _remote;
  Timer? _timer;
  Timer? _debounce;
  StreamSubscription<void>? _changes;
  var _loginAttempt = 0;
  var _again = false;
  DateTime _quietUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  AppState build() {
    _s = ref.watch(servicesProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _debounce?.cancel();
      _changes?.cancel();
    });
    _s.shell.onSyncNow = syncNow;
    return const AppState();
  }

  /// Reads what was stored and, when the user is logged in, starts syncing.
  Future<void> start() async {
    final credentials = await _s.credentials.read();
    final settings = await _s.settings.load();
    await _s.launchAgent.refresh();
    state = state.copyWith(
      ready: true,
      credentials: () => credentials,
      settings: settings,
      launchAtLogin: await _s.launchAgent.enabled,
    );
    _changes = _s.local.changes.listen((_) => _storeChanged());
    if (credentials == null) {
      await _s.shell.show();
    } else {
      await _connect(credentials);
    }
  }

  // ----------------------------------------------------------------- login

  Future<void> login(String server) async {
    final attempt = ++_loginAttempt;
    state = state.copyWith(loginError: () => null);
    try {
      final pending = await _s.login.start(server);
      if (attempt != _loginAttempt) return;
      state = state.copyWith(pendingLogin: () => pending);
      await _s.openUrl(pending.loginUrl);
      final credentials = await _s.login.wait(pending, cancelled: () => attempt != _loginAttempt);
      if (attempt != _loginAttempt) return;
      await _s.credentials.write(credentials);
      state = state.copyWith(credentials: () => credentials, pendingLogin: () => null);
      await _connect(credentials);
    } catch (e) {
      if (attempt != _loginAttempt) return;
      state = state.copyWith(pendingLogin: () => null, loginError: () => e);
    }
  }

  void cancelLogin() {
    _loginAttempt++;
    state = state.copyWith(pendingLogin: () => null);
  }

  /// Forgets the app password. What was synced stays where it is.
  Future<void> logout() async {
    _timer?.cancel();
    _remote = null;
    await _s.credentials.clear();
    state = state.copyWith(
      credentials: () => null,
      remoteCalendars: const [],
      lastReport: () => null,
      lastError: () => null,
    );
  }

  Future<void> _connect(Credentials credentials) async {
    _remote = _s.remote(credentials);
    await loadCalendars();
    _schedule();
    unawaited(syncNow());
  }

  // ------------------------------------------------------------- calendars

  /// Makes a calendar in Nextcloud and lets it receive the work events. Throws when the
  /// server refuses, so that the dialog can say why.
  Future<void> createMirrorCalendar(String name) async {
    final remote = _remote;
    if (remote == null) return;
    final calendar = await remote.createCalendar(name.trim());
    await loadCalendars();
    await update(state.settings.copyWith(mirrorCalendarUrl: () => calendar.id));
  }

  Future<void> loadCalendars() async {
    final remote = _remote;
    if (remote == null) return;
    // Each side on its own: a server that does not answer must not hide the calendars of
    // this Mac, nor the other way round.
    Object? error;
    try {
      final access = await _s.local.requestAccess();
      final local = access ? await _s.local.calendars() : const <CalendarInfo>[];
      state = state.copyWith(calendarAccess: access, localCalendars: local);
    } catch (e) {
      error = e;
    }
    try {
      state = state.copyWith(remoteCalendars: await remote.calendars());
    } catch (e) {
      error ??= e;
    }
    state = state.copyWith(calendarError: () => error);
  }

  // -------------------------------------------------------------- settings

  Future<void> update(Settings settings) async {
    final intervalChanged = settings.intervalMinutes != state.settings.intervalMinutes;
    state = state.copyWith(settings: settings, pending: _remote != null);
    await _s.settings.save(settings);
    if (intervalChanged) _schedule();
    // A burst of clicks becomes one run.
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), syncNow);
  }

  Future<void> setLaunchAtLogin(bool on) async {
    await _s.launchAgent.setEnabled(on);
    state = state.copyWith(launchAtLogin: await _s.launchAgent.enabled);
  }

  // ------------------------------------------------------------------ sync

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(minutes: state.settings.intervalMinutes), (_) => syncNow());
  }

  /// The calendar store reports every change, our own writes included. Right after a run
  /// that wrote to it the report is ours, and reacting to it would only start another run.
  void _storeChanged() {
    if (state.syncing || DateTime.now().isBefore(_quietUntil)) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 10), syncNow);
  }

  Future<void> syncNow() async {
    // This run applies whatever was waiting for one.
    _debounce?.cancel();
    final remote = _remote;
    if (remote == null || state.syncing) {
      _again = remote != null;
      state = state.copyWith(pending: false);
      return;
    }
    state = state.copyWith(syncing: true, pending: false);
    try {
      final report = await SyncEngine(
        local: _s.local,
        remote: remote,
        index: _s.index,
      ).run(state.settings);
      if (report.localCreated + report.localUpdated + report.localDeleted > 0) {
        _quietUntil = DateTime.now().add(const Duration(seconds: 20));
      }
      state = state.copyWith(syncing: false, lastReport: () => report, lastError: () => null);
    } catch (e) {
      state = state.copyWith(syncing: false, lastError: () => e);
    }
    if (_again) {
      _again = false;
      unawaited(syncNow());
    }
  }
}
