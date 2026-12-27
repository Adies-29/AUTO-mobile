import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/network/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('ApiClient triggers onUnauthorized for protected endpoints on 401 when no refreshToken exists', () async {
    var unauthorizedCalls = 0;

    final mockHttp = MockClient((request) async {
      return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: InMemoryTokenStorage(),
      baseUrlProvider: () => 'http://localhost:3000',
      onUnauthorized: () async {
        unauthorizedCalls += 1;
      },
    );

    await expectLater(
      () => apiClient.get('/api/v1/vehicles'),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );
    await expectLater(
      () => apiClient.patch('/api/v1/maintenance/123/status', body: {'status': 'COMPLETED'}),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );

    expect(unauthorizedCalls, equals(2));
    apiClient.dispose();
  });

  test('ApiClient skips refresh and onUnauthorized for public /auth/* endpoints', () async {
    var unauthorizedCalls = 0;
    var totalHttpCalls = 0;

    final mockHttp = MockClient((request) async {
      totalHttpCalls += 1;
      return http.Response(jsonEncode({'message': 'Invalid credentials'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: InMemoryTokenStorage(
        initialAccessToken: 'old-access',
        initialRefreshToken: 'old-refresh',
      ),
      baseUrlProvider: () => 'http://localhost:3000',
      onUnauthorized: () async {
        unauthorizedCalls += 1;
      },
    );
    await apiClient.loadStoredTokens();

    const publicPaths = [
      '/api/v1/auth/login',
      '/api/v1/auth/register',
      '/api/v1/auth/verify-email',
      '/api/v1/auth/resend-otp',
      '/api/v1/auth/refresh',
    ];
    for (final path in publicPaths) {
      await expectLater(
        () => apiClient.post(path, body: {'email': 'a@b.c'}),
        throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
      );
    }

    // Exactly 1 HTTP call per public endpoint (no auto-refresh retry on 401)
    expect(totalHttpCalls, equals(publicPaths.length));
    expect(unauthorizedCalls, equals(0));
    apiClient.dispose();
  });

  test('ApiClient auto-refreshes once on 401, persists rotated tokens, and retries REST & multipart requests', () async {
    var refreshCalls = 0;
    final storage = InMemoryTokenStorage(
      initialAccessToken: 'jwt-v1',
      initialRefreshToken: 'rt-v1',
    );
    Map<String, dynamic>? refreshedPayload;

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/refresh') {
        refreshCalls += 1;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['refreshToken'], equals('rt-v1'));
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-v2',
            'refreshToken': 'rt-v2',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
              'roles': ['driver'],
              'permissions': ['vehicle.identify'],
            },
          }),
          200,
        );
      }

      if (request.url.path == '/api/v1/vehicles/identify') {
        if (request.headers['Authorization'] == 'Bearer jwt-v1') {
          return http.Response(jsonEncode({'message': 'Expired'}), 401);
        }
        expect(request.headers['Authorization'], equals('Bearer jwt-v2'));
        expect(request.headers['content-type'] ?? request.headers['Content-Type'],
            contains('multipart/form-data'));
        return http.Response(
          jsonEncode({'status': 'MATCHED', 'recognized': true}),
          200,
        );
      }

      if (request.url.path == '/api/v1/vehicles') {
        if (request.headers['Authorization'] == 'Bearer jwt-v2') {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response(jsonEncode({'message': 'Expired'}), 401);
      }

      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
      onSessionRefreshed: (decoded) async {
        refreshedPayload = decoded;
      },
    );
    await apiClient.loadStoredTokens();

    final identified = await apiClient.postMultipart(
      '/api/v1/vehicles/identify',
      fieldName: 'image',
      bytes: [1, 2, 3, 4],
      filename: 'avanza.jpg',
      mimeType: 'image/jpeg',
    );
    expect(identified['status'], equals('MATCHED'));
    expect(refreshCalls, equals(1));
    expect(apiClient.accessToken, equals('jwt-v2'));
    expect(apiClient.refreshToken, equals('rt-v2'));
    expect(refreshedPayload?['accessToken'], equals('jwt-v2'));

    final saved = await storage.readTokens();
    expect(saved.accessToken, equals('jwt-v2'));
    expect(saved.refreshToken, equals('rt-v2'));

    final vehicles = await apiClient.get('/api/v1/vehicles');
    expect(vehicles['ok'], isTrue);
    expect(refreshCalls, equals(1));
    apiClient.dispose();
  });

  test('Single-flight lock shares exactly 1 /auth/refresh across 3 concurrent 401 requests', () async {
    var refreshCalls = 0;
    final refreshGate = Completer<void>();
    final storage = InMemoryTokenStorage(
      initialAccessToken: 'stale-jwt',
      initialRefreshToken: 'stale-rt',
    );

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/refresh') {
        refreshCalls += 1;
        await refreshGate.future;
        return http.Response(
          jsonEncode({
            'accessToken': 'fresh-jwt',
            'refreshToken': 'fresh-rt',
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

      if (request.headers['Authorization'] == 'Bearer stale-jwt') {
        return http.Response(jsonEncode({'message': 'Expired'}), 401);
      }
      if (request.headers['Authorization'] == 'Bearer fresh-jwt') {
        return http.Response(jsonEncode({'path': request.url.path}), 200);
      }
      return http.Response(jsonEncode({'message': 'Unexpected token'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.loadStoredTokens();

    final futures = Future.wait([
      apiClient.get('/api/v1/vehicles'),
      apiClient.get('/api/v1/diagnostics/vehicles/v1/alerts'),
      apiClient.patch('/api/v1/maintenance/m1/status', body: {'status': 'COMPLETED'}),
    ]);

    // Release the delayed /auth/refresh after all 3 concurrent 401 handlers enqueue
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(refreshCalls, equals(1));
    refreshGate.complete();

    final results = await futures;
    expect(results.length, equals(3));
    expect(refreshCalls, equals(1));
    expect(apiClient.accessToken, equals('fresh-jwt'));
    expect(apiClient.refreshToken, equals('fresh-rt'));
    apiClient.dispose();
  });

  test('Failed /auth/refresh (401) clears tokens, calls onUnauthorized without infinite loop', () async {
    var refreshCalls = 0;
    var protectedCalls = 0;
    var unauthorizedCalls = 0;
    final storage = InMemoryTokenStorage(
      initialAccessToken: 'expired-jwt',
      initialRefreshToken: 'revoked-rt',
    );

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/refresh') {
        refreshCalls += 1;
        return http.Response(jsonEncode({'message': 'Refresh token reused'}), 401);
      }
      protectedCalls += 1;
      return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
      onUnauthorized: () async {
        unauthorizedCalls += 1;
      },
    );
    await apiClient.loadStoredTokens();

    await expectLater(
      () => apiClient.get('/api/v1/vehicles'),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );

    expect(protectedCalls, equals(1));
    expect(refreshCalls, equals(1));
    expect(unauthorizedCalls, equals(1));
    expect(apiClient.accessToken, isNull);
    expect(apiClient.refreshToken, isNull);
    expect((await storage.readTokens()).hasAnyToken, isFalse);
    apiClient.dispose();
  });

  test('Network error during /auth/refresh preserves refreshToken and skips onUnauthorized', () async {
    var unauthorizedCalls = 0;
    final storage = InMemoryTokenStorage(
      initialAccessToken: 'expired-jwt',
      initialRefreshToken: 'valid-rt',
    );

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/refresh') {
        throw const SocketException('No internet');
      }
      return http.Response(jsonEncode({'message': 'Expired'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: storage,
      baseUrlProvider: () => 'http://localhost:3000',
      onUnauthorized: () async {
        unauthorizedCalls += 1;
      },
    );
    await apiClient.loadStoredTokens();

    await expectLater(
      () => apiClient.get('/api/v1/vehicles'),
      throwsA(predicate<ApiException>((e) => e.isNetworkError)),
    );

    expect(unauthorizedCalls, equals(0));
    expect(apiClient.refreshToken, equals('valid-rt'));
    expect((await storage.readTokens()).refreshToken, equals('valid-rt'));
    apiClient.dispose();
  });

  test('ApiClient.postMultipart sends Bearer JWT, multipart image, and handles 401/503 errors', () async {
    var unauthorizedCalls = 0;
    String? capturedAuth;
    String? capturedMethod;
    String? capturedContentType;
    var callCount = 0;

    final mockHttp = MockClient((request) async {
      callCount += 1;
      capturedAuth = request.headers['Authorization'];
      capturedMethod = request.method;
      capturedContentType = request.headers['content-type'] ?? request.headers['Content-Type'];

      if (callCount == 1) {
        return http.Response(jsonEncode({'status': 'MATCHED', 'recognized': true}), 200);
      }
      if (callCount == 2) {
        return http.Response(jsonEncode({'message': 'Service unavailable'}), 503);
      }
      return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: InMemoryTokenStorage(),
      baseUrlProvider: () => 'http://localhost:3000',
      onUnauthorized: () async {
        unauthorizedCalls += 1;
      },
    );
    await apiClient.setAccessToken('jwt-vision-token', persist: false);

    final ok = await apiClient.postMultipart(
      '/api/v1/vehicles/identify',
      fieldName: 'image',
      bytes: [1, 2, 3, 4],
      filename: 'avanza.jpg',
      mimeType: 'image/jpeg',
    );
    expect(ok['status'], equals('MATCHED'));
    expect(capturedMethod, equals('POST'));
    expect(capturedAuth, equals('Bearer jwt-vision-token'));
    expect(capturedContentType, contains('multipart/form-data'));

    await expectLater(
      () => apiClient.postMultipart(
        '/api/v1/vehicles/identify',
        fieldName: 'image',
        bytes: [1, 2, 3],
        filename: 'avanza.jpg',
      ),
      throwsA(predicate<ApiException>((e) => e.statusCode == 503)),
    );

    await expectLater(
      () => apiClient.postMultipart(
        '/api/v1/vehicles/identify',
        fieldName: 'image',
        bytes: [1, 2, 3],
        filename: 'avanza.jpg',
      ),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );
    expect(unauthorizedCalls, equals(1));
    apiClient.dispose();
  });
}
