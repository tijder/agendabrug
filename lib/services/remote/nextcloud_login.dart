import 'dart:async';

import 'package:dio/dio.dart';

import 'remote_calendars.dart';

/// What the app needs to talk to Nextcloud: an app password, never the real one.
class Credentials {
  const Credentials({required this.server, required this.loginName, required this.appPassword});

  final String server;
  final String loginName;
  final String appPassword;

  Map<String, dynamic> toJson() => {
    'server': server,
    'loginName': loginName,
    'appPassword': appPassword,
  };

  factory Credentials.fromJson(Map<String, dynamic> json) => Credentials(
    server: json['server'] as String,
    loginName: json['loginName'] as String,
    appPassword: json['appPassword'] as String,
  );
}

/// A login that the user is finishing in their browser.
class PendingLogin {
  const PendingLogin({required this.loginUrl, required this.pollUrl, required this.token});

  /// Open this in a browser.
  final String loginUrl;
  final String pollUrl;
  final String token;
}

/// Nextcloud's Login Flow v2: the user signs in in their own browser (two-factor and
/// single sign-on included) and the server hands this app an app password that can be
/// revoked under Settings → Security.
class NextcloudLogin {
  NextcloudLogin({Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      ..validateStatus = ((_) => true)
      // The name the session gets in Nextcloud's list of devices.
      ..headers['User-Agent'] = 'Agendabrug';
  }

  final Dio _dio;

  /// Accepts `cloud.example.org` as well as a full URL.
  static String normalizeServer(String input) {
    var server = input.trim();
    if (!server.contains('://')) server = 'https://$server';
    while (server.endsWith('/')) {
      server = server.substring(0, server.length - 1);
    }
    return server;
  }

  Future<PendingLogin> start(String server) async {
    final url = '${normalizeServer(server)}/index.php/login/v2';
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(url);
    } on DioException catch (e) {
      throw BridgeException(BridgeError.network, detail: e.message ?? e.type.name);
    }
    final data = response.data;
    if (response.statusCode != 200 || data is! Map || data['poll'] is! Map) {
      throw BridgeException(BridgeError.notFound, statusCode: response.statusCode, detail: url);
    }
    final poll = data['poll'] as Map;
    return PendingLogin(
      loginUrl: data['login'] as String,
      pollUrl: poll['endpoint'] as String,
      token: poll['token'] as String,
    );
  }

  /// Waits until the user has granted access. The server answers 404 until then, and the
  /// token is valid for twenty minutes.
  Future<Credentials> wait(
    PendingLogin pending, {
    Duration interval = const Duration(seconds: 2),
    Duration timeout = const Duration(minutes: 20),
    bool Function()? cancelled,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (cancelled?.call() ?? false) break;
      try {
        final response = await _dio.post<dynamic>(
          pending.pollUrl,
          data: {'token': pending.token},
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
        final data = response.data;
        if (response.statusCode == 200 && data is Map && data['appPassword'] is String) {
          return Credentials(
            server: normalizeServer(data['server'] as String),
            loginName: data['loginName'] as String,
            appPassword: data['appPassword'] as String,
          );
        }
      } on DioException {
        // A dropped connection while waiting is not the end of the login.
      }
      await Future<void>.delayed(interval);
    }
    throw const BridgeException(BridgeError.loginTimeout);
  }
}
