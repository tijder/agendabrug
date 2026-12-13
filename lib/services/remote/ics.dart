import 'package:clock/clock.dart';

import '../../models/events.dart';

const _prodId = '-//g4d.nl//Agendabrug//EN';
const bridgeIdProperty = 'X-AGENDABRUG-ID';

/// Builds a VCALENDAR with a single VEVENT (RFC 5545). Timed events go out as UTC, so no
/// VTIMEZONE is needed; all-day events as dates.
String buildIcs({
  required String uid,
  required EventFields fields,
  String? bridgeId,
  DateTime? now,
}) {
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:$_prodId',
    'CALSCALE:GREGORIAN',
    'BEGIN:VEVENT',
    'UID:$uid',
    'DTSTAMP:${_utc(now ?? clock.now())}',
    if (fields.allDay) ...[
      'DTSTART;VALUE=DATE:${_date(fields.start)}',
      'DTEND;VALUE=DATE:${_date(fields.end)}',
    ] else ...[
      'DTSTART:${_utc(fields.start)}',
      'DTEND:${_utc(fields.end)}',
    ],
    'SUMMARY:${escapeIcsText(fields.title)}',
    if (fields.location case final location? when location.isNotEmpty)
      'LOCATION:${escapeIcsText(location)}',
    if (fields.url case final url? when url.isNotEmpty) ...[
      'URL:$url',
      // Most calendar apps only make a link in the description clickable.
      'DESCRIPTION:${escapeIcsText(url)}',
    ],
    'STATUS:${fields.tentative ? 'TENTATIVE' : 'CONFIRMED'}',
    'TRANSP:${fields.free ? 'TRANSPARENT' : 'OPAQUE'}',
    // What Outlook and Exchange write; Nextcloud keeps it and ignores it.
    'X-MICROSOFT-CDO-BUSYSTATUS:${fields.free
        ? 'FREE'
        : fields.away
        ? 'OOF'
        : fields.tentative
        ? 'TENTATIVE'
        : 'BUSY'}',
    if (bridgeId != null) '$bridgeIdProperty:$bridgeId',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return '${lines.map(foldIcsLine).join('\r\n')}\r\n';
}

String _two(int v) => v.toString().padLeft(2, '0');

String _date(DateTime d) => '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';

String _utc(DateTime d) {
  final u = d.toUtc();
  return '${_date(u)}T${_two(u.hour)}${_two(u.minute)}${_two(u.second)}Z';
}

/// A timestamp for a CalDAV `time-range` or `expand`.
String icsUtc(DateTime d) => _utc(d);

/// RFC 5545 §3.3.11: escape backslash, semicolon and comma, line endings become `\n`.
String escapeIcsText(String s) => s
    .replaceAll('\\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\n');

String unescapeIcsText(String s) {
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '\\' && i + 1 < s.length) {
      final next = s[++i];
      out.write(next == 'n' || next == 'N' ? '\n' : next);
    } else {
      out.write(c);
    }
  }
  return out.toString();
}

/// RFC 5545 §3.1: fold lines longer than 75 octets with CRLF + space. Counting is done in
/// UTF-8 octets and a line is never broken in the middle of a character.
String foldIcsLine(String line) {
  final out = StringBuffer();
  var octets = 0;
  for (final rune in line.runes) {
    final size = rune < 0x80
        ? 1
        : rune < 0x800
        ? 2
        : rune < 0x10000
        ? 3
        : 4;
    if (octets + size > 75) {
      out.write('\r\n ');
      octets = 1; // the space of the continuation line counts too
    }
    out.writeCharCode(rune);
    octets += size;
  }
  return out.toString();
}

/// One VEVENT as read from a calendar object.
class ParsedEvent {
  const ParsedEvent({
    required this.uid,
    required this.fields,
    this.recurrenceId,
    this.bridgeId,
    this.cancelled = false,
    this.transparent = false,
  });

  final String uid;
  final EventFields fields;
  final String? recurrenceId;
  final String? bridgeId;
  final bool cancelled;
  final bool transparent;
}

/// Reads every VEVENT out of calendar data. Meant for what a server returns for a
/// `calendar-query` with `expand`: occurrences in UTC or as dates, no recurrence rules
/// left to interpret. A time that still names a time zone is read as local time, which is
/// right as long as the calendar and this machine share a zone.
List<ParsedEvent> parseIcs(String data) {
  final lines = <String>[];
  for (final raw in data.split(RegExp(r'\r\n|\n|\r'))) {
    if ((raw.startsWith(' ') || raw.startsWith('\t')) && lines.isNotEmpty) {
      lines.last += raw.substring(1);
    } else if (raw.isNotEmpty) {
      lines.add(raw);
    }
  }

  final events = <ParsedEvent>[];
  Map<String, _Property>? current;
  var nested = 0;
  for (final line in lines) {
    final property = _Property.parse(line);
    if (property == null) continue;
    if (property.name == 'BEGIN') {
      if (property.value.toUpperCase() == 'VEVENT') {
        current = {};
      } else if (current != null) {
        nested++; // VALARM and friends
      }
    } else if (property.name == 'END') {
      if (property.value.toUpperCase() == 'VEVENT') {
        if (_event(current) case final event?) events.add(event);
        current = null;
        nested = 0;
      } else if (current != null && nested > 0) {
        nested--;
      }
    } else if (current != null && nested == 0) {
      current.putIfAbsent(property.name, () => property);
    }
  }
  return events;
}

ParsedEvent? _event(Map<String, _Property>? p) {
  if (p == null) return null;
  final uid = p['UID']?.value;
  final dtStart = p['DTSTART'];
  if (uid == null || dtStart == null) return null;
  final allDay = dtStart.isDate;
  final start = dtStart.time;
  if (start == null) return null;
  final end =
      p['DTEND']?.time ??
      _afterDuration(start, p['DURATION']?.value) ??
      (allDay ? start.add(const Duration(days: 1)) : start);
  String? text(String name) {
    final value = p[name]?.value;
    return value == null || value.isEmpty ? null : unescapeIcsText(value);
  }

  return ParsedEvent(
    uid: uid,
    recurrenceId: p['RECURRENCE-ID']?.value,
    bridgeId: p[bridgeIdProperty]?.value,
    cancelled: p['STATUS']?.value.toUpperCase() == 'CANCELLED',
    transparent: p['TRANSP']?.value.toUpperCase() == 'TRANSPARENT',
    fields: EventFields(
      title: text('SUMMARY') ?? '',
      start: start,
      end: end,
      allDay: allDay,
      location: text('LOCATION'),
      url: p['URL']?.value,
      tentative: p['STATUS']?.value.toUpperCase() == 'TENTATIVE',
      free: p['TRANSP']?.value.toUpperCase() == 'TRANSPARENT',
      away: p['X-MICROSOFT-CDO-BUSYSTATUS']?.value.toUpperCase() == 'OOF',
    ),
  );
}

final _durationPattern = RegExp(
  r'^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
);

DateTime? _afterDuration(DateTime start, String? value) {
  final match = value == null ? null : _durationPattern.firstMatch(value.toUpperCase());
  if (match == null) return null;
  int part(int i) => int.tryParse(match.group(i) ?? '') ?? 0;
  return start.add(
    Duration(days: part(1) * 7 + part(2), hours: part(3), minutes: part(4), seconds: part(5)),
  );
}

class _Property {
  _Property(this.name, this.params, this.value);

  final String name;
  final Map<String, String> params;
  final String value;

  static _Property? parse(String line) {
    // The value starts at the first colon outside a quoted parameter value.
    var quoted = false;
    var colon = -1;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') quoted = !quoted;
      if (c == ':' && !quoted) {
        colon = i;
        break;
      }
    }
    if (colon < 0) return null;
    final head = line.substring(0, colon).split(';');
    return _Property(head.first.toUpperCase(), {
      for (final param in head.skip(1))
        if (param.indexOf('=') case final eq when eq > 0)
          param.substring(0, eq).toUpperCase(): param.substring(eq + 1).replaceAll('"', ''),
    }, line.substring(colon + 1));
  }

  bool get isDate => params['VALUE']?.toUpperCase() == 'DATE' || !value.contains('T');

  DateTime? get time {
    final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$').firstMatch(value);
    if (m == null) return null;
    int n(int i) => int.parse(m.group(i)!);
    if (m.group(4) == null) return DateTime.utc(n(1), n(2), n(3));
    return m.group(7) != null
        ? DateTime.utc(n(1), n(2), n(3), n(4), n(5), n(6))
        : DateTime(n(1), n(2), n(3), n(4), n(5), n(6)).toUtc();
  }
}
