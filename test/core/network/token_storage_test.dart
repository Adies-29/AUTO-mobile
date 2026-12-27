import 'package:auto/core/network/token_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CorruptKeystoreStorage extends FlutterSecureStorage {
  _CorruptKeystoreStorage({required this.throwOnRead});

  bool throwOnRead;
  int deleteCalls = 0;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) {
      throw PlatformException(
        code: 'BadPaddingException',
        message: 'Keystore corrupted',
      );
    }
    return null;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deleteCalls += 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('InMemoryTokenStorage stores, normalizes, and clears tokens', () async {
    final storage = InMemoryTokenStorage(
      initialAccessToken: '  init-access ',
      initialRefreshToken: '',
    );

    final initial = await storage.readTokens();
    expect(initial.accessToken, equals('init-access'));
    expect(initial.refreshToken, isNull);

    await storage.writeTokens(
      accessToken: 'access-2',
      refreshToken: 'refresh-2',
    );
    final updated = await storage.readTokens();
    expect(updated.accessToken, equals('access-2'));
    expect(updated.refreshToken, equals('refresh-2'));

    await storage.clearTokens();
    final cleared = await storage.readTokens();
    expect(cleared.hasAnyToken, isFalse);
  });

  test('SecureTokenStorage performs one-time migration from SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({
      SecureTokenStorage.legacyAccessTokenPrefsKey: 'legacy-jwt-token',
    });
    FlutterSecureStorage.setMockInitialValues({});

    final storage = SecureTokenStorage();
    final migrated = await storage.readTokens();

    expect(migrated.accessToken, equals('legacy-jwt-token'));
    expect(migrated.refreshToken, isNull);

    // Legacy SharedPreferences key must be removed once migrated
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SecureTokenStorage.legacyAccessTokenPrefsKey), isNull);

    // Secure storage retains the migrated token across reads
    const secure = FlutterSecureStorage();
    expect(
      await secure.read(key: SecureTokenStorage.secureAccessTokenKey),
      equals('legacy-jwt-token'),
    );

    await storage.writeTokens(
      accessToken: 'rotated-access',
      refreshToken: 'rotated-refresh',
    );
    final secondRead = await storage.readTokens();
    expect(secondRead.accessToken, equals('rotated-access'));
    expect(secondRead.refreshToken, equals('rotated-refresh'));

    await storage.clearTokens();
    final cleared = await storage.readTokens();
    expect(cleared.hasAnyToken, isFalse);
  });

  test('SecureTokenStorage recovers cleanly from PlatformException without crashing', () async {
    final corruptStorage = _CorruptKeystoreStorage(throwOnRead: true);
    final storage = SecureTokenStorage(secureStorage: corruptStorage);

    final tokens = await storage.readTokens();
    expect(tokens.accessToken, isNull);
    expect(tokens.refreshToken, isNull);
    expect(corruptStorage.deleteCalls, greaterThanOrEqualTo(2));
  });
}
