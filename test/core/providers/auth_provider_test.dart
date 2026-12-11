import 'dart:convert';
import 'dart:io';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AuthProvider.login persists JWT token and user state, and handles 401 cleanly', () async {
    final mockHttp = MockClient((request) async {
      expect(request.url.path, equals('/api/v1/auth/login'));
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['password'] == 'Driver123!') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-access-1',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver Dummy',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(apiClient: apiClient);

    await expectLater(
      () => auth.login('driver@auto.local', 'wrong'),
      throwsA(isA<ApiException>()),
    );
    expect(auth.isLoggedIn, isFalse);

    await auth.login('driver@auto.local', 'Driver123!');
    expect(auth.isLoggedIn, isTrue);
    expect(auth.accessToken, equals('jwt-access-1'));
    expect(auth.user?.email, equals('driver@auto.local'));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ApiClient.accessTokenPrefsKey), equals('jwt-access-1'));
    apiClient.dispose();
  });

  test('AuthProvider.register submits data and detects 409 conflict', () async {
    final mockHttp = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['email'] == 'dup@auto.local') {
        return http.Response(jsonEncode({'message': 'Email sudah terdaftar'}), 409);
      }
      return http.Response(
        jsonEncode({
          'accessToken': 'jwt-reg-1',
          'user': {
            'id': '33333333-3333-4333-8333-333333333333',
            'name': body['name'],
            'email': body['email'],
            'role': 'DRIVER',
          },
        }),
        201,
      );
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(apiClient: apiClient);

    await expectLater(
      () => auth.register('Test', 'dup@auto.local', 'Driver123!'),
      throwsA(predicate<ApiException>((e) => e.isConflict)),
    );

    await auth.register('Budi', 'budi@auto.local', 'Driver123!', phone: '08123456789');
    expect(auth.isLoggedIn, isTrue);
    expect(auth.user?.name, equals('Budi'));
    apiClient.dispose();
  });

  test('AuthProvider.restoreSession validates token, clears on 401, and keeps offline session when unreachable', () async {
    SharedPreferences.setMockInitialValues({
      ApiClient.accessTokenPrefsKey: 'saved-token',
      ApiClient.cachedUserPrefsKey: jsonEncode({
        'id': '11111111-1111-4111-8111-111111111111',
        'name': 'Driver Offline',
        'email': 'driver@auto.local',
        'role': 'DRIVER',
      }),
    });

    // 1. Offline / network unreachable -> preserves local session
    final offlineClient = ApiClient(
      httpClient: MockClient((_) async => throw const SocketException('Network down')),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final offlineAuth = AuthProvider(apiClient: offlineClient);
    await offlineAuth.restoreSession();

    expect(offlineAuth.isLoggedIn, isTrue);
    expect(offlineAuth.isOfflineSession, isTrue);
    expect(offlineAuth.user?.email, equals('driver@auto.local'));
    offlineClient.dispose();

    // 2. 401 Unauthorized -> clears stored token and signs out
    final rejectedClient = ApiClient(
      httpClient: MockClient((request) async {
        expect(request.headers['Authorization'], equals('Bearer saved-token'));
        return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
      }),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    var cleanedUp = false;
    final rejectedAuth = AuthProvider(
      apiClient: rejectedClient,
      onLogoutCleanup: () async {
        cleanedUp = true;
      },
    );
    await rejectedAuth.restoreSession();

    expect(rejectedAuth.isLoggedIn, isFalse);
    expect(rejectedAuth.accessToken, isNull);

    // 3. Logout triggers cleanup callback
    await rejectedAuth.logout();
    expect(cleanedUp, isTrue);
    rejectedClient.dispose();
  });

  test('AuthProvider.handleUnauthorized is idempotent under concurrent runtime 401s', () async {
    var cleanupCount = 0;
    var navCount = 0;

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'valid-jwt-1',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver Test',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'message': 'Token expired'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(
      apiClient: apiClient,
      onLogoutCleanup: () async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        cleanupCount += 1;
      },
      onSessionExpiredNavigation: () {
        navCount += 1;
      },
    );
    apiClient.attachUnauthorizedHandler(auth.handleUnauthorized);

    await auth.login('driver@auto.local', 'Driver123!');
    expect(auth.isLoggedIn, isTrue);

    // Parallel runtime 401s should only execute cleanup & navigation once
    await expectLater(
      Future.wait([
        apiClient.get('/api/v1/vehicles'),
        apiClient.get('/api/v1/maintenance/vehicles/22222222-2222-4222-8222-222222222222'),
      ]),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );

    expect(auth.isLoggedIn, isFalse);
    expect(auth.accessToken, isNull);
    expect(auth.errorMessage, contains('Sesi telah berakhir'));
    expect(cleanupCount, equals(1));
    expect(navCount, equals(1));

    // Subsequent 401 after logout stays no-op
    await auth.handleUnauthorized();
    expect(cleanupCount, equals(1));
    apiClient.dispose();
  });
}
