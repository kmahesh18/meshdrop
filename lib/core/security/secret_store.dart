import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;

/// Abstraction for storing sensitive cryptographic material (private keys)
/// outside of ordinary SQLite tables.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Production secret store backed by OS secure storage (Keystore on Android,
/// libsecret on Linux, DPAPI/Credential Manager on Windows).
class FlutterSecureSecretStore implements SecretStore {
  FlutterSecureSecretStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Isolated 0600-permission file secret store used strictly when running with
/// `--data-dir` (multi-instance local testing) or when OS keyring is unavailable
/// in headless environments.
class IsolatedFileSecretStore implements SecretStore {
  IsolatedFileSecretStore(this.directoryPath);

  final String directoryPath;

  File get _file => File(p.join(directoryPath, '.meshdrop_secrets.json'));

  Future<Map<String, String>> _load() async {
    if (!await _file.exists()) return <String, String>{};
    try {
      final raw = await _file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded.map((k, v) => MapEntry(k, v.toString()));
      }
    } catch (_) {
      // Corrupted secret file falls back to empty map.
    }
    return <String, String>{};
  }

  Future<void> _save(Map<String, String> data) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    await _file.writeAsString(jsonEncode(data), flush: true);
    if (Platform.isLinux || Platform.isMacOS) {
      try {
        await Process.run('chmod', ['600', _file.path]);
      } catch (_) {
        // Best-effort POSIX permission hardening.
      }
    }
  }

  @override
  Future<String?> read(String key) async {
    final data = await _load();
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    final data = await _load();
    data[key] = value;
    await _save(data);
  }

  @override
  Future<void> delete(String key) async {
    final data = await _load();
    data.remove(key);
    await _save(data);
  }
}

/// In-memory secret store for deterministic unit and integration tests.
class MemorySecretStore implements SecretStore {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _store.remove(key);
  }
}
