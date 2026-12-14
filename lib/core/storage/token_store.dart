import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the JWT is persisted. Production uses the platform keystore/keychain.
abstract class TokenBackend {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

class SecureTokenBackend implements TokenBackend {
  static const _key = 'auth_token';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (e) {
      // A corrupted keystore entry should sign the user out, not crash the app.
      debugPrint('Secure token read failed: $e');
      return null;
    }
  }

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> delete() async {
    try {
      await _storage.delete(key: _key);
    } catch (e) {
      debugPrint('Secure token delete failed: $e');
    }
  }
}

class MemoryTokenBackend implements TokenBackend {
  MemoryTokenBackend([this._token]);
  String? _token;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> delete() async => _token = null;
}

/// Single source of truth for the session token. It is a [ChangeNotifier] so the router
/// can redirect when the user signs in or the session expires.
class TokenStore extends ChangeNotifier {
  TokenStore._();
  static final TokenStore instance = TokenStore._();

  static const _legacyPrefsKey = 'auth_token';

  TokenBackend _backend = SecureTokenBackend();
  String? _token;
  bool _loaded = false;

  /// Synchronous so router redirects don't have to await. Call [load] at startup.
  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<void> load() async {
    var token = await _backend.read();
    if (token == null || token.isEmpty) token = await _migrateLegacyToken();
    _token = token;
    _loaded = true;
    notifyListeners();
  }

  Future<String?> read() async {
    if (!_loaded) await load();
    return _token;
  }

  Future<void> save(String token) async {
    await _backend.write(token);
    _token = token;
    _loaded = true;
    notifyListeners();
  }

  Future<void> clear() async {
    await _backend.delete();
    _token = null;
    _loaded = true;
    notifyListeners();
  }

  // Earlier versions kept the token in plain SharedPreferences. Move it once.
  Future<String?> _migrateLegacyToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_legacyPrefsKey);
      if (legacy == null || legacy.isEmpty) return null;
      await _backend.write(legacy);
      await prefs.remove(_legacyPrefsKey);
      return legacy;
    } catch (e) {
      debugPrint('Legacy token migration failed: $e');
      return null;
    }
  }

  /// Swaps the storage backend (tests use [MemoryTokenBackend]).
  @visibleForTesting
  Future<void> useBackend(TokenBackend backend) async {
    _backend = backend;
    _token = await backend.read();
    _loaded = true;
  }
}
