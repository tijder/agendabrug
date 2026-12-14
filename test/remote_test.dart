import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:agendabrug/models/events.dart';
import 'package:agendabrug/services/local/eventkit_gateway.dart';
import 'package:agendabrug/services/launch_agent.dart';
import 'package:agendabrug/services/remote/caldav_client.dart';
import 'package:agendabrug/services/remote/ics.dart';
import 'package:agendabrug/services/remote/nextcloud_login.dart';
import 'package:agendabrug/services/remote/remote_calendars.dart';
import 'package:agendabrug/services/stores.dart';
import 'package:agendabrug/services/sync/teams_link.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers requests from a table and remembers what was asked.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.respond);

  final (int, String, Map<String, String>) Function(RequestOptions, String body) respond;
  final requests = <(String method, Uri url, String body, Map<String, dynamic> headers)>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = requestStream == null
        ? ''
        : utf8.decode((await requestStream.toList()).expand((b) => b).toList());
    requests.add((options.method, options.uri, body, options.headers));
    final (status, data, headers) = respond(options, body);
    return ResponseBody.fromString(
      data,
      status,
      headers: {
        for (final h in headers.entries) h.key: [h.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('ics', () {
    test('round trip of a timed event with awkward text', () {
      final fields = EventFields(
        title: 'Budget; Q4, "final"\nsecond line — ünïcode ' * 3,
        start: DateTime.utc(2026, 12, 15, 9),
        end: DateTime.utc(2026, 12, 15, 10, 30),
        location: 'Room 1, floor 2',
        url: 'https://teams.microsoft.com/l/meetup-join/abc',
        tentative: true,
      );
      final ics = buildIcs(uid: 'u1', fields: fields, bridgeId: 'b1');
      for (final line in ics.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
      final parsed = parseIcs(ics).single;
      expect(parsed.uid, 'u1');
      expect(parsed.bridgeId, 'b1');
      expect(parsed.fields.fullHash, fields.fullHash);
      expect(parsed.fields.title, fields.title);
    });

    test('all-day events are dates with an exclusive end', () {
      final fields = EventFields(
        title: 'Day off',
        start: DateTime.utc(2026, 12, 24),
        end: DateTime.utc(2026, 12, 26),
        allDay: true,
      );
      final ics = buildIcs(uid: 'u', fields: fields);
      expect(ics, contains('DTSTART;VALUE=DATE:20261224'));
      expect(ics, contains('DTEND;VALUE=DATE:20261226'));
      expect(parseIcs(ics).single.fields.coreHash, fields.coreHash);
    });

    test('reads what a server sends: alarms, duration, status, parameters', () {
      final events = parseIcs(
        'BEGIN:VCALENDAR\n'
        'BEGIN:VEVENT\n'
        'UID:a\n'
        'DTSTART;TZID="Europe/Amsterdam":20261215T100000\n'
        'DURATION:PT1H30M\n'
        'SUMMARY;LANGUAGE=nl:Tandarts\\, controle\n'
        'TRANSP:TRANSPARENT\n'
        'BEGIN:VALARM\nTRIGGER:-PT15M\nDESCRIPTION:not the event\nSUMMARY:alarm\nEND:VALARM\n'
        'END:VEVENT\n'
        'BEGIN:VEVENT\nUID:b\nDTSTART:20261216T090000Z\nDTEND:20261216T100000Z\n'
        'STATUS:CANCELLED\nRECURRENCE-ID:20261216T090000Z\nEND:VEVENT\n'
        'END:VCALENDAR\n',
      );
      expect(events, hasLength(2));
      expect(events[0].fields.title, 'Tandarts, controle');
      expect(events[0].transparent, isTrue);
      expect(events[0].fields.end.difference(events[0].fields.start).inMinutes, 90);
      expect(events[1].cancelled, isTrue);
      expect(events[1].recurrenceId, '20261216T090000Z');
    });
  });

  test('teams link is found in notes, location or url', () {
    expect(teamsLink([null, 'Room 4']), isNull);
    expect(
      teamsLink(['x <https://teams.microsoft.com/l/meetup-join/19%3a_x/0?context=%7b%7d> y']),
      'https://teams.microsoft.com/l/meetup-join/19%3a_x/0?context=%7b%7d',
    );
    expect(
      teamsLink([null, 'https://teams.microsoft.com/meet/123456?p=abc']),
      'https://teams.microsoft.com/meet/123456?p=abc',
    );
  });

  group('caldav', () {
    const multistatus =
        '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" '
        'xmlns:cal="urn:ietf:params:xml:ns:caldav" xmlns:x1="http://apple.com/ns/ical/">';

    FakeAdapter server() => FakeAdapter((options, body) {
      final path = options.uri.path;
      if (options.method == 'PROPFIND' && body.contains('current-user-principal')) {
        return (
          207,
          '$multistatus<d:response><d:href>/remote.php/dav/</d:href><d:propstat><d:prop>'
              '<d:current-user-principal><d:href>/remote.php/dav/principals/users/g/</d:href>'
              '</d:current-user-principal></d:prop></d:propstat></d:response></d:multistatus>',
          {},
        );
      }
      if (options.method == 'PROPFIND' && body.contains('calendar-home-set')) {
        return (
          207,
          '$multistatus<d:response><d:href>$path</d:href><d:propstat><d:prop>'
              '<cal:calendar-home-set><d:href>/remote.php/dav/calendars/g/</d:href>'
              '</cal:calendar-home-set></d:prop></d:propstat></d:response></d:multistatus>',
          {},
        );
      }
      if (options.method == 'PROPFIND') {
        String calendar(String name, String title, String privileges, {String comp = 'VEVENT'}) =>
            '<d:response><d:href>/remote.php/dav/calendars/g/$name/</d:href><d:propstat><d:prop>'
            '<d:resourcetype><d:collection/><cal:calendar/></d:resourcetype>'
            '<d:displayname>$title</d:displayname>'
            '<x1:calendar-color>#0082c9</x1:calendar-color>'
            '<cal:supported-calendar-component-set><cal:comp name="$comp"/>'
            '</cal:supported-calendar-component-set>'
            '<d:current-user-privilege-set>$privileges</d:current-user-privilege-set>'
            '</d:prop></d:propstat></d:response>';
        const write = '<d:privilege><d:read/></d:privilege><d:privilege><d:write/></d:privilege>';
        const read = '<d:privilege><d:read/></d:privilege>';
        return (
          207,
          '$multistatus<d:response><d:href>/remote.php/dav/calendars/g/</d:href><d:propstat>'
              '<d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat>'
              '</d:response>'
              '${calendar('work', 'Werk', write)}'
              '${calendar('holidays', 'Feestdagen', read)}'
              '${calendar('tasks', 'Taken', write, comp: 'VTODO')}'
              '</d:multistatus>',
          {},
        );
      }
      if (options.method == 'REPORT') {
        return (
          207,
          '$multistatus<d:response><d:href>/remote.php/dav/calendars/g/work/series.ics</d:href>'
              '<d:propstat><d:prop><d:getetag>"e1"</d:getetag><cal:calendar-data>'
              'BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:s\nRECURRENCE-ID:20261215T090000Z\n'
              'DTSTART:20261215T090000Z\nDTEND:20261215T100000Z\nSUMMARY:Gym &amp; sauna\n'
              'END:VEVENT\nBEGIN:VEVENT\nUID:s\nRECURRENCE-ID:20261222T090000Z\n'
              'DTSTART:20261222T090000Z\nDTEND:20261222T100000Z\nSUMMARY:Gym &amp; sauna\n'
              'END:VEVENT\nEND:VCALENDAR\n'
              '</cal:calendar-data></d:prop></d:propstat></d:response></d:multistatus>',
          {},
        );
      }
      if (options.method == 'PUT') {
        return options.headers['If-Match'] == '"stale"'
            ? (412, '', <String, String>{})
            : (204, '', {'etag': '"new"'});
      }
      if (options.method == 'DELETE') return (404, '', <String, String>{});
      if (options.method == 'MKCALENDAR') {
        // "werk" is taken.
        return (path.endsWith('/werk-agenda/') ? 405 : 201, '', <String, String>{});
      }
      return (500, '', <String, String>{});
    });

    CalDavClient client(FakeAdapter adapter, {String base = 'https://cloud.example'}) =>
        CalDavClient(
          baseUrl: base,
          username: 'g',
          password: 'secret',
          dio: Dio()..httpClientAdapter = adapter,
        );

    test('discovers the calendars and their rights', () async {
      final adapter = server();
      final calendars = await client(adapter).calendars();
      expect(calendars.map((c) => (c.name, c.writable)), [('Werk', true), ('Feestdagen', false)]);
      expect(calendars.first.id, 'https://cloud.example/remote.php/dav/calendars/g/work/');
      expect(
        adapter.requests.first.$4['Authorization'],
        'Basic ${base64Encode(utf8.encode('g:secret'))}',
      );
    });

    test('asks for expanded occurrences in the window', () async {
      final adapter = server();
      final events = await client(adapter).events(
        'https://cloud.example/remote.php/dav/calendars/g/work/',
        DateTime.utc(2026, 12, 1),
        DateTime.utc(2027, 1, 1),
      );
      final (method, _, body, headers) = adapter.requests.single;
      expect(method, 'REPORT');
      expect(headers['Depth'], '1');
      expect(body, contains('<c:expand start="20261201T000000Z" end="20270101T000000Z"/>'));
      expect(body, contains('<c:time-range start="20261201T000000Z" end="20270101T000000Z"/>'));
      expect(events, hasLength(2));
      expect(events.first.fields.title, 'Gym & sauna');
      expect(events.first.etag, '"e1"');
      expect(events.map((e) => e.key).toSet(), hasLength(2));
      expect(events.first.href, 'https://cloud.example/remote.php/dav/calendars/g/work/series.ics');
    });

    test('a stale etag is retried without precondition; a missing object deletes fine', () async {
      final adapter = server();
      final c = client(adapter);
      expect(await c.put('https://cloud.example/x.ics', 'ICS', etag: '"stale"'), '"new"');
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.last.$4.containsKey('If-Match'), isFalse);
      await c.delete('https://cloud.example/x.ics');
    });

    test('creates a calendar, moving on when the name is taken', () async {
      final adapter = server();
      final calendar = await client(adapter).createCalendar('Werk <agenda>');
      expect(calendar.id, 'https://cloud.example/remote.php/dav/calendars/g/werk-agenda-2/');
      expect(calendar.name, 'Werk <agenda>');
      final made = adapter.requests.where((r) => r.$1 == 'MKCALENDAR').toList();
      expect(made, hasLength(2));
      expect(made.last.$3, contains('<d:displayname>Werk &lt;agenda&gt;</d:displayname>'));
      expect(made.last.$3, contains('<c:comp name="VEVENT"/>'));
      expect(calendarSlug('  Ünïcode!! '), 'n-code');
      expect(calendarSlug('!!!'), 'agendabrug');
    });

    test('a front page that refuses does not stop the search for the DAV root', () async {
      final inner = server();
      final adapter = FakeAdapter((options, body) {
        if (options.uri.path == '/') return (401, '{"message":""}', {});
        if (options.uri.path == '/.well-known/caldav') return (301, '', {});
        return inner.respond(options, body);
      });
      final calendars = await client(adapter).calendars();
      expect(calendars, hasLength(2));
      expect(adapter.requests.first.$2.path, '/remote.php/dav/');
    });

    test('falls back to a bearer token when the Basic header does not get through', () async {
      final inner = server();
      final adapter = FakeAdapter((options, body) {
        final auth = '${options.headers['Authorization']}';
        // What Nextcloud answers when no usable login arrives.
        if (auth != 'Bearer secret') return (options.uri.path == '/' ? 405 : 401, '', {});
        return inner.respond(options, body);
      });
      final c = client(adapter);
      expect(await c.calendars(), hasLength(2));
      // From then on the token is used straight away.
      final before = adapter.requests.length;
      await c.put('https://cloud.example/x.ics', 'ICS');
      expect(adapter.requests.length, before + 1);
      expect(adapter.requests.last.$4['Authorization'], 'Bearer secret');
    });

    test('a refused login is an auth error', () async {
      final adapter = FakeAdapter((_, _) => (401, '', {}));
      await expectLater(
        client(adapter).calendars(),
        throwsA(
          isA<BridgeException>()
              .having((e) => e.code, 'code', BridgeError.auth)
              .having((e) => e.detail, 'detail', contains('/remote.php/dav/ → 401')),
        ),
      );
    });
  });

  test('login flow v2: start, wait for the browser, receive an app password', () async {
    var polls = 0;
    final adapter = FakeAdapter((options, body) {
      const json = {'content-type': 'application/json'};
      if (options.uri.path == '/index.php/login/v2') {
        return (
          200,
          jsonEncode({
            'poll': {'token': 'tok', 'endpoint': 'https://cloud.example/login/v2/poll'},
            'login': 'https://cloud.example/login/v2/flow/abc',
          }),
          json,
        );
      }
      expect(body, 'token=tok');
      return ++polls < 3
          ? (404, '[]', json)
          : (
              200,
              jsonEncode({
                'server': 'https://cloud.example/',
                'loginName': 'gerben',
                'appPassword': 'app-pass',
              }),
              json,
            );
    });
    final login = NextcloudLogin(dio: Dio()..httpClientAdapter = adapter);

    final pending = await login.start(' cloud.example/ ');
    expect(adapter.requests.single.$2.toString(), 'https://cloud.example/index.php/login/v2');
    expect(pending.loginUrl, 'https://cloud.example/login/v2/flow/abc');

    final credentials = await login.wait(pending, interval: Duration.zero);
    expect(polls, 3);
    expect(credentials.server, 'https://cloud.example');
    expect(credentials.loginName, 'gerben');
    expect(credentials.appPassword, 'app-pass');
  });

  group('eventkit wire format', () {
    Map<String, Object?> base(Map<String, Object?> extra) => {
      'id': 'local-1',
      'externalId': 'ext-1',
      'calendarId': 'cal',
      'title': 'Meeting',
      'start': DateTime.utc(2026, 12, 15, 9).millisecondsSinceEpoch,
      'end': DateTime.utc(2026, 12, 15, 10).millisecondsSinceEpoch,
      'allDay': false,
      'startDay': '2026-12-15',
      'endDay': '2026-12-15',
      'recurring': false,
      'hasAttendees': true,
      'organizerIsMe': false,
      'myStatus': 'accepted',
      'writable': true,
      ...extra,
    };

    test('participation and who may edit', () {
      Participation of(Map<String, Object?> extra) => eventFromChannel(base(extra)).participation;
      expect(of({}), Participation.accepted);
      expect(of({'myStatus': 'tentative'}), Participation.tentative);
      expect(of({'myStatus': 'pending'}), Participation.needsAction);
      expect(of({'myStatus': 'declined'}), Participation.declined);
      // The store does not say: show the meeting rather than hide it.
      expect(of({'myStatus': 'none'}), Participation.accepted);
      // An Exchange account names nobody as the current user; an invitation that is not
      // accepted shows as tentative there.
      expect(of({'myStatus': 'none', 'availability': 'tentative'}), Participation.needsAction);
      expect(of({'myStatus': 'unknown', 'availability': 'tentative'}), Participation.needsAction);
      expect(of({'myStatus': 'unknown', 'availability': 'busy'}), Participation.accepted);
      // The user's own answer, when the store has it, goes before "show as".
      expect(of({'availability': 'tentative'}), Participation.accepted);
      expect(of({'organizerIsMe': true, 'myStatus': 'pending'}), Participation.own);
      expect(of({'hasAttendees': false, 'myStatus': 'none'}), Participation.own);

      expect(eventFromChannel(base({})).editable, isFalse);
      expect(eventFromChannel(base({'hasAttendees': false})).editable, isTrue);
      expect(eventFromChannel(base({'hasAttendees': false, 'writable': false})).editable, isFalse);
    });

    test('an occurrence is keyed by its original date, a single event by its id', () {
      expect(eventFromChannel(base({})).key, 'ext-1');
      final occurrence = eventFromChannel(base({'recurring': true, 'occurrence': 1234}));
      expect(occurrence.key, 'ext-1@1234');
    });

    test('all-day events cross as dates', () {
      final event = eventFromChannel(
        base({'allDay': true, 'startDay': '2026-12-24', 'endDay': '2026-12-25'}),
      );
      expect(event.fields.start, DateTime.utc(2026, 12, 24));
      expect(event.fields.end, DateTime.utc(2026, 12, 26));
      final back = fieldsToChannel(event.fields);
      expect(back['startDay'], '2026-12-24');
      expect(back['endDay'], '2026-12-25');
      expect(back.containsKey('start'), isFalse);
      // Availability only crosses when the caller has an opinion.
      final plain = EventFields(
        title: 'x',
        start: DateTime.utc(2026),
        end: DateTime.utc(2026, 1, 2),
      );
      expect(fieldsToChannel(plain).containsKey('outOfOffice'), isFalse);
      expect(fieldsToChannel(event.fields)['outOfOffice'], isFalse);
      expect(eventFromChannel(base({'availability': 'unavailable'})).fields.outOfOffice, isTrue);
      expect(eventFromChannel(base({'availability': 'free'})).availability, Availability.free);
      expect(eventFromChannel(base({})).availability, Availability.busy);
    });
  });

  group('credential file', () {
    const credentials = Credentials(
      server: 'https://cloud.example',
      loginName: 'gerben',
      appPassword: 'app-pass',
    );
    late Directory directory;
    setUp(() => directory = Directory.systemTemp.createTempSync('agendabrug-test'));
    tearDown(() => directory.deleteSync(recursive: true));

    test('keeps the login in a file only the user can read', () async {
      final store = FileCredentialStore(directory);
      expect(await store.read(), isNull);
      await store.write(credentials);
      expect((await store.read())!.appPassword, 'app-pass');
      final file = File('${directory.path}/credentials.json');
      expect(file.statSync().modeString(), 'rw-------');
      await store.clear();
      expect(await store.read(), isNull);
    }, testOn: '!windows');

    test('moves a login out of the old store, once', () async {
      final old = MemoryCredentialStore(credentials);
      final store = FileCredentialStore(directory, legacy: old);
      expect((await store.read())!.loginName, 'gerben');
      expect(await old.read(), isNull);
      expect((await FileCredentialStore(directory).read())!.loginName, 'gerben');
    });
  });

  test('launch agent starts the app hidden', () {
    final plist = LaunchAgent.plist('/Applications/A & B/agendabrug.app/Contents/MacOS/agendabrug');
    expect(
      plist,
      contains('<string>/Applications/A &amp; B/agendabrug.app/Contents/MacOS/agendabrug</string>'),
    );
    expect(plist, contains('AGENDABRUG_HIDDEN'));
    expect(plist, contains('<key>RunAtLoad</key>'));
  });
}
