import 'package:flutter/services.dart';

/// The menu bar icon and the window, through the platform channel in
/// `macos/Runner/MainFlutterWindow.swift`. Where that channel does not exist (Linux,
/// tests) every call is a no-op.
class Shell {
  Shell() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'syncNow') onSyncNow?.call();
    });
  }

  static const _channel = MethodChannel('agendabrug/shell');

  /// "Sync now" was chosen in the menu bar.
  void Function()? onSyncNow;

  Future<void> setMenu({
    required String status,
    required String sync,
    required String open,
    required String quit,
    required bool busy,
  }) => _invoke('setMenu', {
    'status': status,
    'sync': sync,
    'open': open,
    'quit': quit,
    'busy': busy,
  });

  Future<void> show() => _invoke('show');

  Future<void> quit() => _invoke('quit');

  Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // No menu bar on this platform.
    }
  }
}
