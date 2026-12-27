import 'dart:convert';
import 'dart:io';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/network/token_storage.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AuthProvider.login and verifyEmail persist accessToken, refreshToken, roles, and permissions', () async {
    final storage = InMemoryTokenStorage();
    final mockHttp = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (request.url.path == '/api/v1/auth/login') {
        if (body['password'] == 'Driver123!') {
          return http.Response(
            jsonEncode({
              'accessToken': 'jwt-access-1',
              'refreshToken': 'rt-login-1',
              'user': {
                'id': '11111111-1111-4111-8111-111111111111',
                'name': 'Driver Dummy',
                'email': 'driver@auto.local',
                'role': 'DRIVER',
                'roles': ['driver'],
                'permissions': ['vehicle.view.own', 'vehicle.identify'],
                'isActive': true,
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
      }
      if (request.url.path == '/api/v1/auth/verify-email') {
        expect(body['email'], equals('otp@auto.local'));
        expect(body['code'], equals('123456'));
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-verified-1',
            'refreshToken': 'rt-verified-1',
            'user': {
              'id': '22222222-2222-4222-8222-222222222222',
              'name': 'OTP User',
              'email': 'otp@auto.local',
              'role': 'DRIVER',
              'roles': ['driver'],
              'permissions': ['vehicle.identify'],
              'isActive': true,
            },
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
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
    expect(auth.refreshToken, equals('rt-login-1'));
    expect(auth.user?.email, equals('driver@auto.local'));
    expect(auth.user?.role, equals('DRIVER'));
    expect(auth.user?.roles, equals(['driver']));
    expect(auth.user?.permissions, equals(['vehicle.view.own', 'vehicle.identify']));
    expect(auth.user?.isActive, isTrue);

    final savedAfterLogin = await storage.readTokens();
    expect(savedAfterLogin.accessToken, equals('jwt-access-1'));
    expect(savedAfterLogin.refreshToken, equals('rt-login-1'));

    await auth.verifyEmail('otp@auto.local', '123456');
    expect(auth.accessToken, equals('jwt-verified-1'));
    expect(auth.refreshToken, equals('rt-verified-1'));
    expect(auth.user?.email, equals('otp@auto.local'));
    expect(auth.user?.permissions, equals(['vehicle.identify']));
    apiClient.dispose();
  });

  test(
    'AuthProvider.loginWithGoogle exchanges Firebase token for backend session',
    () async {
      final storage = InMemoryTokenStorage();
      final mockHttp = MockClient((request) async {
        expect(request.url.path, equals('/api/v1/auth/google'));
        expect(
          jsonDecode(request.body),
          equals({'idToken': 'firebase-id-token'}),
        );
        return http.Response(
          jsonEncode({
            'accessToken': 'google-access',
            'refreshToken': 'google-refresh',
            'user': {
              'id': '44444444-4444-4444-8444-444444444444',
              'name': 'Google Driver',
              'email': 'driver@gmail.com',
              'role': 'DRIVER',
              'roles': ['driver'],
              'permissions': ['vehicle.identify'],
              'isActive': true,
            },
          }),
          200,
        );
      });
      final apiClient = ApiClient(
        httpClient: mockHttp,
        tokenStorage: storage,
        baseUrlProvider: () => 'http://localhost:3000',
      );
      final auth = AuthProvider(apiClient: apiClient);

      await auth.loginWithGoogle('firebase-id-token');

      expect(auth.isLoggedIn, isTrue);
      expect(auth.accessToken, equals('google-access'));
      expect(auth.refreshToken, equals('google-refresh'));
      expect(auth.user?.email, equals('driver@gmail.com'));
      expect((await storage.readTokens()).accessToken, equals('google-access'));
      apiClient.dispose();
    },
  );

  test('AuthProvider.register submits data, detects 409 conflict, and handles OTP or direct token responses', () async {
    final storage = InMemoryTokenStorage();
    final mockHttp = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['email'] == 'dup@auto.local') {
        return http.Response(jsonEncode({'message': 'Email sudah terdaftar'}), 409);
      }
      if (body['email'] == 'otp-flow@auto.local') {
        return http.Response(
          jsonEncode({
            'email': 'otp-flow@auto.local',
            'message': 'Kode OTP verifikasi telah dikirim ke email',
          }),
          201,
        );
      }
      return http.Response(
        jsonEncode({
          'accessToken': 'jwt-reg-1',
          'refreshToken': 'rt-reg-1',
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
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(apiClient: apiClient);

    await expectLater(
      () => auth.register('Test', 'dup@auto.local', 'Driver123!'),
      throwsA(predicate<ApiException>((e) => e.isConflict)),
    );

    await auth.register('OTP User', 'otp-flow@auto.local', 'Driver123!');
    expect(auth.isLoggedIn, isFalse);

    await auth.register('Budi', 'budi@auto.local', 'Driver123!', phone: '08123456789');
    expect(auth.isLoggedIn, isTrue);
    expect(auth.user?.name, equals('Budi'));
    expect(auth.refreshToken, equals('rt-reg-1'));
    apiClient.dispose();
  });

  test('AuthProvider.restoreSession silently refreshes expired accessToken via /auth/refresh and handles offline/401', () async {
    SharedPreferences.setMockInitialValues({
      ApiClient.cachedUserPrefsKey: jsonEncode({
        'id': '11111111-1111-4111-8111-111111111111',
        'name': 'Driver Cached',
        'email': 'driver@auto.local',
        'role': 'DRIVER',
      }),
    });

    // 1. Offline / network unreachable -> preserves local session
    final offlineStorage = InMemoryTokenStorage(
      initialAccessToken: 'saved-token',
      initialRefreshToken: 'saved-refresh',
    );
    final offlineClient = ApiClient(
      httpClient: MockClient((_) async => throw const SocketException('Network down')),
      tokenStorage: offlineStorage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final offlineAuth = AuthProvider(apiClient: offlineClient);
    await offlineAuth.restoreSession();

    expect(offlineAuth.isLoggedIn, isTrue);
    expect(offlineAuth.isOfflineSession, isTrue);
    expect(offlineAuth.user?.email, equals('driver@auto.local'));
    offlineClient.dispose();

    // 2. Expired accessToken + valid refreshToken -> silent refresh + retry /auth/me -> logged in
    final silentStorage = InMemoryTokenStorage(
      initialAccessToken: 'expired-access',
      initialRefreshToken: 'valid-refresh',
    );
    var silentRefreshCalls = 0;
    final silentClient = ApiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/v1/auth/me') {
          if (request.headers['Authorization'] == 'Bearer expired-access') {
            return http.Response(jsonEncode({'message': 'Expired'}), 401);
          }
          expect(request.headers['Authorization'], equals('Bearer refreshed-access'));
          return http.Response(
            jsonEncode({
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver Fresh',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
              'roles': ['driver'],
              'permissions': ['vehicle.identify'],
              'isActive': true,
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/auth/refresh') {
          silentRefreshCalls += 1;
          return http.Response(
            jsonEncode({
              'accessToken': 'refreshed-access',
              'refreshToken': 'refreshed-rt',
              'user': {
                'id': '11111111-1111-4111-8111-111111111111',
                'name': 'Driver Fresh',
                'email': 'driver@auto.local',
                'role': 'DRIVER',
                'roles': ['driver'],
                'permissions': ['vehicle.identify'],
              },
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      }),
      tokenStorage: silentStorage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final silentAuth = AuthProvider(apiClient: silentClient);
    await silentAuth.restoreSession();

    expect(silentRefreshCalls, equals(1));
    expect(silentAuth.isLoggedIn, isTrue);
    expect(silentAuth.isOfflineSession, isFalse);
    expect(silentAuth.accessToken, equals('refreshed-access'));
    expect(silentAuth.refreshToken, equals('refreshed-rt'));
    expect(silentAuth.user?.name, equals('Driver Fresh'));
    expect(silentAuth.user?.permissions, equals(['vehicle.identify']));
    silentClient.dispose();

    // 3. Rejected /auth/refresh (401) -> clears stored tokens and signs out
    final rejectedStorage = InMemoryTokenStorage(
      initialAccessToken: 'saved-token',
      initialRefreshToken: 'revoked-refresh',
    );
    final rejectedClient = ApiClient(
      httpClient: MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
      }),
      tokenStorage: rejectedStorage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final rejectedAuth = AuthProvider(apiClient: rejectedClient);
    await rejectedAuth.restoreSession();

    expect(rejectedAuth.isLoggedIn, isFalse);
    expect(rejectedAuth.accessToken, isNull);
    expect(rejectedAuth.refreshToken, isNull);
    expect(rejectedAuth.errorMessage, contains('Sesi telah berakhir'));
    rejectedClient.dispose();
  });

  test('AuthProvider syncs updated user permissions & role on silent runtime refresh', () async {
    final storage = InMemoryTokenStorage();
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-v1',
            'refreshToken': 'rt-v1',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
              'roles': ['driver'],
              'permissions': ['vehicle.view.own'],
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/auth/refresh') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-v2',
            'refreshToken': 'rt-v2',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Admin Promoted',
              'email': 'driver@auto.local',
              'role': 'ADMIN',
              'roles': ['admin'],
              'permissions': ['all.manage'],
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/vehicles') {
        if (request.headers['Authorization'] == 'Bearer jwt-v1') {
          return http.Response(jsonEncode({'message': 'Expired'}), 401);
        }
        return http.Response(jsonEncode([]), 200);
      }
      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(apiClient: apiClient);

    await auth.login('driver@auto.local', 'Driver123!');
    expect(auth.user?.role, equals('DRIVER'));

    await apiClient.get('/api/v1/vehicles');

    expect(auth.user?.role, equals('ADMIN'));
    expect(auth.user?.roles, equals(['admin']));
    expect(auth.user?.permissions, equals(['all.manage']));
    apiClient.dispose();
  });

  test('AuthProvider.handleUnauthorized is idempotent under concurrent runtime 401s when refresh fails', () async {
    var cleanupCount = 0;
    var navCount = 0;
    final storage = InMemoryTokenStorage();

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'valid-jwt-1',
            'refreshToken': 'rt-1',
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
      tokenStorage: storage,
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

    // Parallel runtime 401s share single refresh attempt (fails 401) and run cleanup/navigation once
    await expectLater(
      Future.wait([
        apiClient.get('/api/v1/vehicles'),
        apiClient.get('/api/v1/maintenance/vehicles/22222222-2222-4222-8222-222222222222'),
      ]),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );

    expect(auth.isLoggedIn, isFalse);
    expect(auth.accessToken, isNull);
    expect(auth.refreshToken, isNull);
    expect(auth.errorMessage, contains('Sesi telah berakhir'));
    expect(cleanupCount, equals(1));
    expect(navCount, equals(1));

    // Subsequent 401 after logout stays no-op
    await auth.handleUnauthorized();
    expect(cleanupCount, equals(1));
    apiClient.dispose();
  });

  test('AuthProvider.logout calls POST /auth/logout with refreshToken and cleans up even when offline', () async {
    var logoutCalls = 0;
    var cleanupCalls = 0;
    var failNetwork = false;
    final storage = InMemoryTokenStorage();

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-logout-1',
            'refreshToken': 'rt-logout-1',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/auth/logout') {
        logoutCalls += 1;
        expect(request.headers['Authorization'], equals('Bearer jwt-logout-1'));
        expect(jsonDecode(request.body), equals({'refreshToken': 'rt-logout-1'}));
        if (failNetwork) {
          throw const SocketException('Offline during logout');
        }
        return http.Response(
          jsonEncode({'loggedOut': true, 'message': 'Logout berhasil'}),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(
      apiClient: apiClient,
      onLogoutCleanup: () async {
        cleanupCalls += 1;
      },
    );

    await auth.login('driver@auto.local', 'Driver123!');
    await auth.logout();

    expect(logoutCalls, equals(1));
    expect(cleanupCalls, equals(1));
    expect(auth.isLoggedIn, isFalse);
    expect(auth.accessToken, isNull);
    expect(auth.refreshToken, isNull);
    expect((await storage.readTokens()).hasAnyToken, isFalse);

    // Verify offline network failure on /auth/logout still clears local session cleanly
    failNetwork = true;
    await auth.login('driver@auto.local', 'Driver123!');
    await auth.logout();

    expect(logoutCalls, equals(2));
    expect(cleanupCalls, equals(2));
    expect(auth.isLoggedIn, isFalse);
    expect((await storage.readTokens()).hasAnyToken, isFalse);
    apiClient.dispose();
  });

  test('AuthProvider.logoutAllDevices allows 1x refresh on 401, calls POST /auth/logout-all, and clears local state', () async {
    var logoutAllCalls = 0;
    var refreshCalls = 0;
    var cleanupCalls = 0;
    final storage = InMemoryTokenStorage();

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-expired',
            'refreshToken': 'rt-valid',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/auth/refresh') {
        refreshCalls += 1;
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-fresh',
            'refreshToken': 'rt-fresh',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/auth/logout-all') {
        logoutAllCalls += 1;
        if (request.headers['Authorization'] == 'Bearer jwt-expired') {
          return http.Response(jsonEncode({'message': 'Expired'}), 401);
        }
        expect(request.headers['Authorization'], equals('Bearer jwt-fresh'));
        return http.Response(
          jsonEncode({'loggedOut': true, 'revokedCount': 3}),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final auth = AuthProvider(
      apiClient: apiClient,
      onLogoutCleanup: () async {
        cleanupCalls += 1;
      },
    );
    apiClient.attachUnauthorizedHandler(auth.handleUnauthorized);

    await auth.login('driver@auto.local', 'Driver123!');
    final revoked = await auth.logoutAllDevices();

    expect(revoked, equals(3));
    expect(refreshCalls, equals(1));
    expect(logoutAllCalls, equals(2));
    expect(cleanupCalls, equals(1));
    expect(auth.isLoggedIn, isFalse);
    expect(auth.errorMessage, isNull);
    expect((await storage.readTokens()).hasAnyToken, isFalse);
    apiClient.dispose();
  });
}
