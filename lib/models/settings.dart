import 'events.dart';

/// What a Nextcloud calendar sends to the work calendar.
enum ReverseMode {
  off,

  /// A block with a fixed title and no details.
  busy,

  /// Title, time and location.
  full,
}

class Settings {
  const Settings({
    this.intervalMinutes = 15,
    this.daysBack = 14,
    this.daysAhead = 90,
    this.mirrorEnabled = true,
    this.workCalendarIds = const {},
    this.mirrorCalendarUrl,
    this.include = defaultInclude,
    this.mirrorSkipFree = false,
    this.mirrorEditable = false,
    this.workTargetCalendarId,
    this.reverse = const {},
    this.busyTitle = 'Privé',
    this.skipAllDay = true,
    this.skipFree = true,
    this.outOfOffice = false,
    this.workHoursOnly = true,
    this.workDays = defaultWorkDays,
    this.workStartMinutes = 8 * 60,
    this.workEndMinutes = 18 * 60,
  });

  static const defaultInclude = {
    Participation.own,
    Participation.accepted,
    Participation.tentative,
    Participation.needsAction,
  };

  final int intervalMinutes;
  final int daysBack;
  final int daysAhead;

  /// Work → Nextcloud.
  final bool mirrorEnabled;
  final Set<String> workCalendarIds;
  final String? mirrorCalendarUrl;
  final Set<Participation> include;

  /// Work events shown as "free" stay at work. Also the way to leave out a meeting whose
  /// answer the calendar store does not give: set it to free in the work calendar.
  final bool mirrorSkipFree;

  /// Changes made in the mirror calendar travel back to the work calendar.
  final bool mirrorEditable;

  /// Nextcloud → work: the local calendar that receives blocks and new events.
  final String? workTargetCalendarId;
  final Map<String, ReverseMode> reverse;
  final String busyTitle;

  /// All-day events (birthdays, holidays) do not become blocks.
  final bool skipAllDay;

  /// Events marked "free" in Nextcloud (they do not block time) do not become blocks.
  final bool skipFree;

  /// Blocks and copies in the work calendar show as "out of office" instead of "busy".
  final bool outOfOffice;

  /// Nextcloud → work only shows what falls inside working hours: evenings and weekends
  /// stay private. An event that sticks out is cut off at the edge.
  final bool workHoursOnly;

  /// Weekdays as in [DateTime.weekday]: 1 = Monday … 7 = Sunday.
  final Set<int> workDays;

  /// Minutes after midnight, in the time zone of this machine.
  final int workStartMinutes;
  final int workEndMinutes;

  static const defaultWorkDays = {1, 2, 3, 4, 5};

  Settings copyWith({
    int? intervalMinutes,
    int? daysBack,
    int? daysAhead,
    bool? mirrorEnabled,
    Set<String>? workCalendarIds,
    String? Function()? mirrorCalendarUrl,
    Set<Participation>? include,
    bool? mirrorSkipFree,
    bool? mirrorEditable,
    String? Function()? workTargetCalendarId,
    Map<String, ReverseMode>? reverse,
    String? busyTitle,
    bool? skipAllDay,
    bool? skipFree,
    bool? outOfOffice,
    bool? workHoursOnly,
    Set<int>? workDays,
    int? workStartMinutes,
    int? workEndMinutes,
  }) => Settings(
    intervalMinutes: intervalMinutes ?? this.intervalMinutes,
    daysBack: daysBack ?? this.daysBack,
    daysAhead: daysAhead ?? this.daysAhead,
    mirrorEnabled: mirrorEnabled ?? this.mirrorEnabled,
    workCalendarIds: workCalendarIds ?? this.workCalendarIds,
    mirrorCalendarUrl: mirrorCalendarUrl == null ? this.mirrorCalendarUrl : mirrorCalendarUrl(),
    include: include ?? this.include,
    mirrorSkipFree: mirrorSkipFree ?? this.mirrorSkipFree,
    mirrorEditable: mirrorEditable ?? this.mirrorEditable,
    workTargetCalendarId: workTargetCalendarId == null
        ? this.workTargetCalendarId
        : workTargetCalendarId(),
    reverse: reverse ?? this.reverse,
    busyTitle: busyTitle ?? this.busyTitle,
    skipAllDay: skipAllDay ?? this.skipAllDay,
    skipFree: skipFree ?? this.skipFree,
    outOfOffice: outOfOffice ?? this.outOfOffice,
    workHoursOnly: workHoursOnly ?? this.workHoursOnly,
    workDays: workDays ?? this.workDays,
    workStartMinutes: workStartMinutes ?? this.workStartMinutes,
    workEndMinutes: workEndMinutes ?? this.workEndMinutes,
  );

  Map<String, dynamic> toJson() => {
    'intervalMinutes': intervalMinutes,
    'daysBack': daysBack,
    'daysAhead': daysAhead,
    'mirrorEnabled': mirrorEnabled,
    'workCalendarIds': workCalendarIds.toList(),
    'mirrorCalendarUrl': mirrorCalendarUrl,
    'include': include.map((p) => p.name).toList(),
    'mirrorSkipFree': mirrorSkipFree,
    'mirrorEditable': mirrorEditable,
    'workTargetCalendarId': workTargetCalendarId,
    'reverse': reverse.map((url, mode) => MapEntry(url, mode.name)),
    'busyTitle': busyTitle,
    'skipAllDay': skipAllDay,
    'skipFree': skipFree,
    'outOfOffice': outOfOffice,
    'workHoursOnly': workHoursOnly,
    'workDays': workDays.toList()..sort(),
    'workStartMinutes': workStartMinutes,
    'workEndMinutes': workEndMinutes,
  };

  factory Settings.fromJson(Map<String, dynamic> json) {
    const d = Settings();
    T? named<T extends Enum>(List<T> values, Object? name) =>
        values.where((v) => v.name == name).firstOrNull;
    return Settings(
      intervalMinutes: json['intervalMinutes'] as int? ?? d.intervalMinutes,
      daysBack: json['daysBack'] as int? ?? d.daysBack,
      daysAhead: json['daysAhead'] as int? ?? d.daysAhead,
      mirrorEnabled: json['mirrorEnabled'] as bool? ?? d.mirrorEnabled,
      workCalendarIds: {...?(json['workCalendarIds'] as List?)?.cast<String>()},
      mirrorCalendarUrl: json['mirrorCalendarUrl'] as String?,
      include: json['include'] is List
          ? {for (final name in json['include'] as List) ?named(Participation.values, name)}
          : d.include,
      mirrorSkipFree: json['mirrorSkipFree'] as bool? ?? d.mirrorSkipFree,
      mirrorEditable: json['mirrorEditable'] as bool? ?? d.mirrorEditable,
      workTargetCalendarId: json['workTargetCalendarId'] as String?,
      reverse: {
        for (final entry in (json['reverse'] as Map? ?? const {}).entries)
          entry.key as String: named(ReverseMode.values, entry.value) ?? ReverseMode.off,
      },
      busyTitle: json['busyTitle'] as String? ?? d.busyTitle,
      skipAllDay: json['skipAllDay'] as bool? ?? d.skipAllDay,
      skipFree: json['skipFree'] as bool? ?? d.skipFree,
      outOfOffice: json['outOfOffice'] as bool? ?? d.outOfOffice,
      workHoursOnly: json['workHoursOnly'] as bool? ?? d.workHoursOnly,
      workDays: json['workDays'] is List
          ? {...(json['workDays'] as List).whereType<int>()}
          : d.workDays,
      workStartMinutes: json['workStartMinutes'] as int? ?? d.workStartMinutes,
      workEndMinutes: json['workEndMinutes'] as int? ?? d.workEndMinutes,
    );
  }
}
