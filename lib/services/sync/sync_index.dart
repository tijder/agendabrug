import '../../models/events.dart';

/// Two events that are the same appointment, one on each side.
class Pair {
  Pair({
    required this.link,
    required this.originLocal,
    required this.local,
    required this.localCalendarId,
    required this.remoteKey,
    required this.remoteHref,
    required this.marker,
    required this.start,
    required this.end,
    this.etag,
    this.localHash = '',
    this.remoteHash = '',
  });

  /// `mirror:<calendar url>` or `reverse:<calendar url>`.
  final String link;

  /// True when the event came from the work calendar, false when from Nextcloud.
  final bool originLocal;

  LocalRef local;
  String localCalendarId;
  final String remoteKey;
  final String remoteHref;
  String? etag;

  /// The id both sides know the pair by: `X-AGENDABRUG-ID` remotely, the marker in the
  /// notes locally.
  final String marker;

  /// When the appointment was last seen; tells a deleted event from one that left the
  /// window.
  DateTime start;
  DateTime end;

  /// What each side looked like when the pair was last in sync. Empty means "written by
  /// us, take whatever the next read returns": a server may normalise what it stores,
  /// and that must not read as a change.
  String localHash;
  String remoteHash;

  Map<String, dynamic> toJson() => {
    'link': link,
    'originLocal': originLocal,
    'localId': local.id,
    'externalId': local.externalId,
    'occurrenceMs': local.occurrenceMs,
    'startMs': local.startMs,
    'localCalendarId': localCalendarId,
    'remoteKey': remoteKey,
    'remoteHref': remoteHref,
    'etag': etag,
    'marker': marker,
    'start': start.toUtc().toIso8601String(),
    'end': end.toUtc().toIso8601String(),
    'localHash': localHash,
    'remoteHash': remoteHash,
  };

  factory Pair.fromJson(Map<String, dynamic> json) => Pair(
    link: json['link'] as String,
    originLocal: json['originLocal'] as bool,
    local: LocalRef(
      id: json['localId'] as String,
      externalId: json['externalId'] as String,
      occurrenceMs: json['occurrenceMs'] as int?,
      startMs: json['startMs'] as int?,
    ),
    localCalendarId: json['localCalendarId'] as String,
    remoteKey: json['remoteKey'] as String,
    remoteHref: json['remoteHref'] as String,
    etag: json['etag'] as String?,
    marker: json['marker'] as String,
    start: DateTime.parse(json['start'] as String),
    end: DateTime.parse(json['end'] as String),
    localHash: json['localHash'] as String? ?? '',
    remoteHash: json['remoteHash'] as String? ?? '',
  );
}

abstract interface class SyncIndexStore {
  Future<List<Pair>> load();
  Future<void> save(List<Pair> pairs);
}

class MemorySyncIndexStore implements SyncIndexStore {
  List<Map<String, dynamic>> _stored = [];

  @override
  Future<List<Pair>> load() async => _stored.map(Pair.fromJson).toList();

  @override
  Future<void> save(List<Pair> pairs) async => _stored = pairs.map((p) => p.toJson()).toList();

  void clear() => _stored = [];
}
