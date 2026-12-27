import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StoredAuthTokens {
  const StoredAuthTokens({
    this.accessToken,
    this.refreshToken,
  });

  final String? accessToken;
  final String? refreshToken;

  bool get hasAccessToken => accessToken != null && accessToken!.isNotEmpty;
  bool get hasRefreshToken => refreshToken != null && refreshToken!.isNotEmpty;
  bool get hasAnyToken => hasAccessToken || hasRefreshToken;
}

abstract class TokenStorage {
  Future<StoredAuthTokens> readTokens();
  Future<void> writeTokens({String? accessToken, String? refreshToken});
  Future<void> clearTokens();
}

/// Pure in-memory token storage for isolated unit and concurrency tests.
class InMemoryTokenStorage implements TokenStorage {
  InMemoryTokenStorage({
    String? initialAccessToken,
    String? initialRefreshToken,
  })  : _accessToken = _normalizeToken(initialAccessToken),
        _refreshToken = _normalizeToken(initialRefreshToken);

  String? _accessToken;
  String? _refreshToken;

  @override
  Future<StoredAuthTokens> readTokens() async {
    return StoredAuthTokens(
      accessToken: _accessToken,
      refreshToken: _refreshToken,
    );
  }

  @override
  Future<void> writeTokens({String? accessToken, String? refreshToken}) async {
    _accessToken = _normalizeToken(accessToken);
    _refreshToken = _normalizeToken(refreshToken);
  }

  @override
  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
  }
}

/// SharedPreferences-backed token storage used as test fallback when callers instantiate
/// `ApiClient()` inside `flutter test` without mocking `flutter_secure_storage`.
@visibleForTesting
class SharedPrefsTokenStorage implements TokenStorage {
  SharedPrefsTokenStorage({
    Future<SharedPreferences> Function()? sharedPreferencesProvider,
  }) : _sharedPreferencesProvider =
            sharedPreferencesProvider ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _sharedPreferencesProvider;

  @override
  Future<StoredAuthTokens> readTokens() async {
    try {
      final prefs = await _sharedPreferencesProvider();
      return StoredAuthTokens(
        accessToken: _normalizeToken(
          prefs.getString(SecureTokenStorage.legacyAccessTokenPrefsKey),
        ),
        refreshToken: _normalizeToken(
          prefs.getString(SecureTokenStorage.legacyRefreshTokenPrefsKey),
        ),
      );
    } catch (_) {
      return const StoredAuthTokens();
    }
  }

  @override
  Future<void> writeTokens({String? accessToken, String? refreshToken}) async {
    final normalizedAccess = _normalizeToken(accessToken);
    final normalizedRefresh = _normalizeToken(refreshToken);
    try {
      final prefs = await _sharedPreferencesProvider();
      if (normalizedAccess == null) {
        await prefs.remove(SecureTokenStorage.legacyAccessTokenPrefsKey);
      } else {
        await prefs.setString(
          SecureTokenStorage.legacyAccessTokenPrefsKey,
          normalizedAccess,
        );
      }
      if (normalizedRefresh == null) {
        await prefs.remove(SecureTokenStorage.legacyRefreshTokenPrefsKey);
      } else {
        await prefs.setString(
          SecureTokenStorage.legacyRefreshTokenPrefsKey,
          normalizedRefresh,
        );
      }
    } catch (_) {}
  }

  @override
  Future<void> clearTokens() async {
    try {
      final prefs = await _sharedPreferencesProvider();
      await Future.wait([
        prefs.remove(SecureTokenStorage.legacyAccessTokenPrefsKey),
        prefs.remove(SecureTokenStorage.legacyRefreshTokenPrefsKey),
      ]);
    } catch (_) {}
  }
}

/// Secure keystore/keychain token storage backed by [FlutterSecureStorage]
/// with one-time migration from legacy [SharedPreferences] keys and safe
/// recovery if the platform keystore throws a [PlatformException].
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences> Function()? sharedPreferencesProvider,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
            ),
        _sharedPreferencesProvider =
            sharedPreferencesProvider ?? SharedPreferences.getInstance;

  static const String secureAccessTokenKey = 'auto_secure_access_token';
  static const String secureRefreshTokenKey = 'auto_secure_refresh_token';
  static const String legacyAccessTokenPrefsKey = 'auth_access_token';
  static const String legacyRefreshTokenPrefsKey = 'auth_refresh_token';

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> Function() _sharedPreferencesProvider;

  @override
  Future<StoredAuthTokens> readTokens() async {
    var access = _normalizeToken(await _safeRead(secureAccessTokenKey));
    var refresh = _normalizeToken(await _safeRead(secureRefreshTokenKey));

    try {
      final prefs = await _sharedPreferencesProvider();
      final legacyAccess = _normalizeToken(prefs.getString(legacyAccessTokenPrefsKey));
      final legacyRefresh = _normalizeToken(prefs.getString(legacyRefreshTokenPrefsKey));

      if (access == null && legacyAccess != null) {
        final migrated = await _safeWrite(secureAccessTokenKey, legacyAccess);
        access = legacyAccess;
        if (migrated) {
          await prefs.remove(legacyAccessTokenPrefsKey);
        }
      } else if (access != null && prefs.containsKey(legacyAccessTokenPrefsKey)) {
        await prefs.remove(legacyAccessTokenPrefsKey);
      }

      if (refresh == null && legacyRefresh != null) {
        final migrated = await _safeWrite(secureRefreshTokenKey, legacyRefresh);
        refresh = legacyRefresh;
        if (migrated) {
          await prefs.remove(legacyRefreshTokenPrefsKey);
        }
      } else if (refresh != null && prefs.containsKey(legacyRefreshTokenPrefsKey)) {
        await prefs.remove(legacyRefreshTokenPrefsKey);
      }
    } catch (_) {
      // SharedPreferences unavailable in isolated contexts; ignore cleanly
    }

    return StoredAuthTokens(
      accessToken: access,
      refreshToken: refresh,
    );
  }

  @override
  Future<void> writeTokens({String? accessToken, String? refreshToken}) async {
    await _safeWrite(secureAccessTokenKey, _normalizeToken(accessToken));
    await _safeWrite(secureRefreshTokenKey, _normalizeToken(refreshToken));
    await _removeLegacyPrefs();
  }

  @override
  Future<void> clearTokens() async {
    await _safeDelete(secureAccessTokenKey);
    await _safeDelete(secureRefreshTokenKey);
    await _removeLegacyPrefs();
  }

  Future<String?> _safeRead(String key) async {
    try {
      return await _secureStorage.read(key: key);
    } on PlatformException {
      await _resetCorruptSecureKeys();
      return null;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _safeWrite(String key, String? value) async {
    if (value == null) {
      return _safeDelete(key);
    }

    try {
      await _secureStorage.write(key: key, value: value);
      return true;
    } on PlatformException {
      await _resetCorruptSecureKeys();
      try {
        await _secureStorage.write(key: key, value: value);
        return true;
      } catch (_) {
        return false;
      }
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _safeDelete(String key) async {
    try {
      await _secureStorage.delete(key: key);
      return true;
    } on PlatformException {
      await _resetCorruptSecureKeys();
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _resetCorruptSecureKeys() async {
    try {
      await _secureStorage.delete(key: secureAccessTokenKey);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: secureRefreshTokenKey);
    } catch (_) {}
  }

  Future<void> _removeLegacyPrefs() async {
    try {
      final prefs = await _sharedPreferencesProvider();
      await Future.wait([
        if (prefs.containsKey(legacyAccessTokenPrefsKey))
          prefs.remove(legacyAccessTokenPrefsKey),
        if (prefs.containsKey(legacyRefreshTokenPrefsKey))
          prefs.remove(legacyRefreshTokenPrefsKey),
      ]);
    } catch (_) {
      // Ignore storage persistence errors cleanly during tests
    }
  }
}

String? _normalizeToken(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
