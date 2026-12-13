import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/settings.dart';
import 'remote/nextcloud_login.dart';
import 'sync/sync_index.dart';

/// Where the app password lives.
abstract interface class CredentialStore {
  Future<Credentials?> read();
  Future<void> write(Credentials credentials);
  Future<void> clear();
}

/// The app password in a file only the user can read (mode 0600), in the app's support
/// directory.
///
/// Not the keychain, on purpose. macOS ties a keychain item to the signature of the app
/// that wrote it, and this app is not signed by Apple: its signature is different in
/// every build, so the keychain asked for the login password at every start, twice. What
/// is kept here is an app password, which can be revoked in Nextcloud at any time.
class FileCredentialStore implements CredentialStore {
  FileCredentialStore(this.directory, {this.legacy});

  final Directory directory;

  /// Where an earlier version kept the login; read once, moved here and removed there.
  final CredentialStore? legacy;

  File get _file => File('${directory.path}/credentials.json');

  @override
  Future<Credentials?> read() async {
    try {
      if (await _file.exists()) {
        return Credentials.fromJson(jsonDecode(await _file.readAsString()) as Map<String, dynamic>);
      }
    } on Object {
      return null;
    }
    try {
      final old = await legacy?.read();
      if (old == null) return null;
      await write(old);
      await legacy?.clear();
      return old;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(Credentials credentials) async {
    await directory.create(recursive: true);
    // Empty first, closed off, and only then filled: the secret is never readable by
    // anyone else, not even for a moment.
    await _file.writeAsString('', flush: true);
    if (!Platform.isWindows) await Process.run('chmod', ['600', _file.path]);
    await _file.writeAsString(jsonEncode(credentials.toJson()), flush: true);
  }

  @override
  Future<void> clear() async {
    if (await _file.exists()) await _file.delete();
  }
}

/// The system keychain, as used until the login moved to [FileCredentialStore]. On macOS
/// the classic (file-based) keychain: the data-protection keychain needs an entitlement
/// that only an Apple-signed build can carry.
class KeychainCredentialStore implements CredentialStore {
  static const _key = 'nextcloud';
  final _storage = const FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<Credentials?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return Credentials.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(Credentials credentials) =>
      _storage.write(key: _key, value: jsonEncode(credentials.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore([this._value]);

  Credentials? _value;

  @override
  Future<Credentials?> read() async => _value;

  @override
  Future<void> write(Credentials credentials) async => _value = credentials;

  @override
  Future<void> clear() async => _value = null;
}

abstract interface class SettingsStore {
  Future<Settings> load();
  Future<void> save(Settings settings);
}

class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this._value = const Settings()]);

  Settings _value;

  @override
  Future<Settings> load() async => _value;

  @override
  Future<void> save(Settings settings) async => _value = settings;
}

/// Settings and the sync index as two JSON files in the app's support directory. Neither
/// holds a secret; the index holds identifiers and hashes, no event contents.
class FileStore implements SettingsStore {
  FileStore(this.directory);

  final Directory directory;

  File get _settings => File('${directory.path}/settings.json');
  File get _index => File('${directory.path}/index.json');

  @override
  Future<Settings> load() async => switch (await _read(_settings)) {
    final Map<String, dynamic> json => Settings.fromJson(json),
    _ => const Settings(),
  };

  @override
  Future<void> save(Settings settings) => _write(_settings, settings.toJson());

  Future<void> saveIndex(List<Pair> pairs) => _write(_index, pairs.map((p) => p.toJson()).toList());

  Future<List<Pair>> loadIndex() async => switch (await _read(_index)) {
    final List<dynamic> list => [
      for (final item in list) Pair.fromJson(item as Map<String, dynamic>),
    ],
    _ => [],
  };

  Future<void> clearIndex() async {
    if (await _index.exists()) await _index.delete();
  }

  /// A file that cannot be read is treated as absent: the settings fall back to their
  /// defaults and a lost index is rebuilt from the markers on both sides.
  Future<Object?> _read(File file) async {
    try {
      return await file.exists() ? jsonDecode(await file.readAsString()) : null;
    } on Object {
      return null;
    }
  }

  /// Written next to the file and moved over it, so that a crash never leaves half a file.
  Future<void> _write(File file, Object json) async {
    await directory.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(json), flush: true);
    await temp.rename(file.path);
  }
}

/// The index half of [FileStore] under the name the engine asks for.
class FileSyncIndex implements SyncIndexStore {
  FileSyncIndex(this._store);

  final FileStore _store;

  @override
  Future<List<Pair>> load() => _store.loadIndex();

  @override
  Future<void> save(List<Pair> pairs) => _store.saveIndex(pairs);
}
