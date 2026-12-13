import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

import '../../models/events.dart';
import 'ics.dart';
import 'remote_calendars.dart';

const newCalendarColor = '#0B6E99';

/// The last part of a new calendar's URL: what is left of its name in plain lower case.
String calendarSlug(String name) {
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'agendabrug' : slug;
}

/// Talks CalDAV (RFC 4791) to Nextcloud, or anything else that follows the standard.
///
/// [baseUrl] is the DAV root (`https://cloud.example.org/remote.php/dav/`) or a bare server
/// URL; for the latter `/.well-known/caldav` is tried first and then `/remote.php/dav/`.
class CalDavClient implements RemoteCalendars {
  CalDavClient({
    required String baseUrl,
    required String username,
    required String password,
    Dio? dio,
  }) : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
       _basic = 'Basic ${base64Encode(utf8.encode('$username:$password'))}',
       _bearer = 'Bearer $password',
       _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 60)
      ..responseType = ResponseType.plain
      // Status codes are judged here ourselves (207, 404 on delete, 412 on put).
      ..validateStatus = ((_) => true)
      ..headers['Authorization'] = _basic;
  }

  final Uri _base;
  final Dio _dio;
  final String _basic;
  final String _bearer;
  var _usesBearer = false;

  @override
  Future<List<CalendarInfo>> calendars() async {
    final home = await _home();
    final doc = await _propfind(
      home,
      depth: 1,
      props:
          '<d:resourcetype/><d:displayname/><d:current-user-privilege-set/>'
          '<c:supported-calendar-component-set/>'
          '<x:calendar-color xmlns:x="http://apple.com/ns/ical/"/>',
    );

    final calendars = <CalendarInfo>[];
    for (final response in _all(doc, 'response')) {
      final isCalendar = _all(
        response,
        'resourcetype',
      ).expand((e) => _all(e, 'calendar')).isNotEmpty;
      if (!isCalendar) continue;

      final components = _all(response, 'comp').map((e) => e.getAttribute('name')).toSet();
      if (components.isNotEmpty && !components.contains('VEVENT')) continue;

      // No privilege set in the response = cannot be judged, so the calendar counts as
      // writable.
      final privileges = _all(response, 'current-user-privilege-set');
      final writable =
          privileges.isEmpty ||
          privileges
              .expand((e) => _all(e, 'privilege'))
              .expand((e) => e.childElements)
              .map((e) => e.name.local)
              .any({'write', 'write-content', 'bind', 'all'}.contains);

      final href = _first(response, 'href')?.innerText.trim();
      if (href == null || href.isEmpty) continue;
      final url = home.resolve(href).toString();
      final name = _first(response, 'displayname')?.innerText.trim();
      calendars.add(
        CalendarInfo(
          id: url,
          name: (name == null || name.isEmpty) ? url : name,
          color: _first(response, 'calendar-color')?.innerText.trim(),
          writable: writable,
        ),
      );
    }
    return calendars;
  }

  @override
  Future<List<RemoteEvent>> events(String calendarUrl, DateTime from, DateTime to) async {
    final url = Uri.parse(calendarUrl);
    final start = icsUtc(from);
    final end = icsUtc(to);
    // `expand` makes the server turn every series into its occurrences inside the window,
    // in UTC, so that no recurrence rule has to be interpreted here.
    final response = await _send(
      url,
      method: 'REPORT',
      depth: 1,
      body:
          '<?xml version="1.0" encoding="utf-8"?>'
          '<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
          '<d:prop><d:getetag/><c:calendar-data>'
          '<c:expand start="$start" end="$end"/>'
          '</c:calendar-data></d:prop>'
          '<c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">'
          '<c:time-range start="$start" end="$end"/>'
          '</c:comp-filter></c:comp-filter></c:filter>'
          '</c:calendar-query>',
    );
    final doc = _multistatus(response, 'REPORT $url');

    final events = <RemoteEvent>[];
    for (final item in _all(doc, 'response')) {
      final href = _first(item, 'href')?.innerText.trim();
      final data = _first(item, 'calendar-data')?.innerText;
      if (href == null || href.isEmpty || data == null) continue;
      final object = url.resolve(href).toString();
      final etag = _first(item, 'getetag')?.innerText.trim();
      for (final e in parseIcs(data)) {
        events.add(
          RemoteEvent(
            href: object,
            etag: etag,
            uid: e.uid,
            recurrenceId: e.recurrenceId,
            bridgeId: e.bridgeId,
            cancelled: e.cancelled,
            transparent: e.transparent,
            fields: e.fields,
          ),
        );
      }
    }
    return events;
  }

  @override
  Future<String?> put(String href, String ics, {String? etag}) async {
    Future<Response<String>> send(Map<String, String> precondition) => _guard(
      () => _dio.put<String>(
        href,
        data: ics,
        options: Options(
          headers: {'Content-Type': 'text/calendar; charset=utf-8', ...precondition},
        ),
      ),
    );

    var response = await send(etag == null ? const {} : {'If-Match': etag});
    // 412: changed elsewhere since we read it. Only objects this app owns are written, and
    // for those our content is the truth.
    if (response.statusCode == 412) response = await send(const {});
    _check(response, 'PUT $href');
    return response.headers.value('etag');
  }

  @override
  Future<CalendarInfo> createCalendar(String name) async {
    final home = await _home();
    final slug = calendarSlug(name);
    String xml(String s) =>
        s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    // 405: a collection with that name exists already; try the next one.
    for (var attempt = 1; attempt <= 20; attempt++) {
      final url = home.resolve('${attempt == 1 ? slug : '$slug-$attempt'}/');
      final response = await _guard(
        () => _dio.requestUri<String>(
          url,
          data:
              '<?xml version="1.0" encoding="utf-8"?>'
              '<c:mkcalendar xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" '
              'xmlns:x="http://apple.com/ns/ical/"><d:set><d:prop>'
              '<d:displayname>${xml(name)}</d:displayname>'
              '<x:calendar-color>$newCalendarColor</x:calendar-color>'
              '<c:supported-calendar-component-set><c:comp name="VEVENT"/>'
              '</c:supported-calendar-component-set>'
              '</d:prop></d:set></c:mkcalendar>',
          options: Options(
            method: 'MKCALENDAR',
            headers: {'Content-Type': 'application/xml; charset=utf-8'},
          ),
        ),
      );
      if (response.statusCode == 405) continue;
      _check(response, 'MKCALENDAR $url');
      return CalendarInfo(id: url.toString(), name: name, color: newCalendarColor);
    }
    throw BridgeException(BridgeError.server, statusCode: 405, detail: 'MKCALENDAR $slug');
  }

  Future<Uri> _home() async {
    final root = await _findDavRoot();
    final principal = await _hrefProp(
      root,
      '<d:current-user-principal/>',
      'current-user-principal',
    );
    return _hrefProp(principal, '<c:calendar-home-set/>', 'calendar-home-set');
  }

  @override
  Future<void> delete(String href) async {
    final response = await _guard(() => _dio.delete<String>(href));
    final status = response.statusCode ?? 0;
    if (status == 404 || status == 410) return;
    _check(response, 'DELETE $href');
  }

  Future<Uri> _findDavRoot() async {
    // For a bare server address Nextcloud's own DAV root goes first: its front page
    // answers a PROPFIND with 401 or 405 even for a valid app password, and
    // `/.well-known/caldav` with a redirect that is not followed for this method.
    final candidates = <Uri>[
      if (!_base.path.contains('/dav')) ...[
        _base.resolve('/remote.php/dav/'),
        _base.resolve('/.well-known/caldav'),
      ],
      _base,
    ];
    int? lastStatus;
    BridgeException? refused;
    for (final candidate in candidates) {
      final response = await _send(
        candidate,
        method: 'PROPFIND',
        depth: 0,
        body: _propfindBody('<d:current-user-principal/>'),
        check: false,
      );
      lastStatus = response.statusCode;
      if (lastStatus == 207) return response.realUri;
      // One address refusing says little; only when none of them answers is it the login.
      if (lastStatus == 401 || lastStatus == 403) {
        refused ??= BridgeException(
          BridgeError.auth,
          statusCode: lastStatus,
          detail: 'PROPFIND $candidate → $lastStatus',
        );
      }
    }
    if (refused != null) throw refused;
    throw BridgeException(BridgeError.notFound, statusCode: lastStatus, detail: '$_base');
  }

  Future<Uri> _hrefProp(Uri url, String props, String element) async {
    final doc = await _propfind(url, depth: 0, props: props);
    final href = _all(doc, element)
        .expand((e) => _all(e, 'href'))
        .map((e) => e.innerText.trim())
        .firstWhere((h) => h.isNotEmpty, orElse: () => '');
    if (href.isEmpty) throw BridgeException(BridgeError.notFound, detail: element);
    return url.resolve(href);
  }

  Future<XmlDocument> _propfind(Uri url, {required int depth, required String props}) async =>
      _multistatus(
        await _send(url, method: 'PROPFIND', depth: depth, body: _propfindBody(props)),
        'PROPFIND $url',
      );

  String _propfindBody(String props) =>
      '<?xml version="1.0" encoding="utf-8"?>'
      '<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
      '<d:prop>$props</d:prop></d:propfind>';

  Future<Response<String>> _send(
    Uri url, {
    required String method,
    required int depth,
    required String body,
    bool check = true,
  }) async {
    final response = await _guard(
      () => _dio.requestUri<String>(
        url,
        data: body,
        options: Options(
          method: method,
          headers: {'Depth': '$depth', 'Content-Type': 'application/xml; charset=utf-8'},
        ),
      ),
    );
    if (check) _check(response, '$method $url');
    return response;
  }

  /// A request that never got an answer.
  Future<Response<String>> _guard(Future<Response<String>> Function() request) async {
    Future<Response<String>> run() async {
      try {
        return await request();
      } on DioException catch (e) {
        throw BridgeException(BridgeError.network, detail: e.message ?? e.type.name);
      }
    }

    final response = await run();
    if (response.statusCode != 401 || _usesBearer) return response;
    // Some networks (a filtering proxy at work) drop a Basic `Authorization` header on
    // its way out. Nextcloud takes an app password as a bearer token just as well, so
    // that is tried once; when it gets through it is used from then on.
    _dio.options.headers['Authorization'] = _bearer;
    final second = await run();
    if (second.statusCode == 401) {
      _dio.options.headers['Authorization'] = _basic;
      return response;
    }
    _usesBearer = true;
    return second;
  }

  void _check(Response<String> response, String what) {
    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return;
    throw BridgeException(
      switch (status) {
        401 || 403 => BridgeError.auth,
        404 => BridgeError.notFound,
        _ => BridgeError.server,
      },
      statusCode: status,
      detail: what,
    );
  }

  XmlDocument _multistatus(Response<String> response, String what) {
    try {
      return XmlDocument.parse(response.data ?? '');
    } on XmlException catch (e) {
      throw BridgeException(BridgeError.server, detail: '$what: ${e.message}');
    }
  }

  // Servers pick their own prefixes (d:, D:, none); only the local name counts.
  Iterable<XmlElement> _all(XmlNode node, String local) =>
      node.descendantElements.where((e) => e.name.local == local);

  XmlElement? _first(XmlNode node, String local) => _all(node, local).firstOrNull;
}
