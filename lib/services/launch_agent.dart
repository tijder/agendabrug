import 'dart:io';

/// "Start at login" as a LaunchAgent: a small file in `~/Library/LaunchAgents` that tells
/// macOS to start the app when the user logs in. It needs no helper app and no signature,
/// and removing the file undoes it.
class LaunchAgent {
  static const label = 'nl.g4d.agendabrug';

  static bool get supported => Platform.isMacOS;

  File get _file => File('${Platform.environment['HOME']}/Library/LaunchAgents/$label.plist');

  Future<bool> get enabled async => supported && await _file.exists();

  Future<void> setEnabled(bool on) async {
    if (!supported) return;
    if (!on) {
      if (await _file.exists()) await _file.delete();
      return;
    }
    await _file.parent.create(recursive: true);
    await _file.writeAsString(plist(Platform.resolvedExecutable));
  }

  /// The app may have been moved since the agent was written.
  Future<void> refresh() async {
    if (await enabled &&
        !(await _file.readAsString()).contains(_escape(Platform.resolvedExecutable))) {
      await setEnabled(true);
    }
  }

  /// `AGENDABRUG_HIDDEN` makes the window stay closed: at login only the menu bar icon
  /// appears.
  static String plist(String executable) =>
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
      '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
      '<plist version="1.0">\n'
      '<dict>\n'
      '\t<key>Label</key>\n\t<string>$label</string>\n'
      '\t<key>ProgramArguments</key>\n\t<array>\n\t\t<string>${_escape(executable)}</string>\n\t</array>\n'
      '\t<key>EnvironmentVariables</key>\n\t<dict>\n'
      '\t\t<key>AGENDABRUG_HIDDEN</key>\n\t\t<string>1</string>\n\t</dict>\n'
      '\t<key>RunAtLoad</key>\n\t<true/>\n'
      '\t<key>LimitLoadToSessionType</key>\n\t<string>Aqua</string>\n'
      '\t<key>ProcessType</key>\n\t<string>Interactive</string>\n'
      '</dict>\n'
      '</plist>\n';

  static String _escape(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}
