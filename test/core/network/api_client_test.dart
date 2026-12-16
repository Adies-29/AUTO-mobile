import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('ApiClient triggers onUnauthorized for protected endpoints on 401', () async {
    var unauthorizedCalls = 0;

    final mockHttp = MockClient((request) async {
      return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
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

  test('ApiClient skips onUnauthorized for /auth/login and /auth/register', () async {
    var unauthorizedCalls = 0;

    final mockHttp = MockClient((request) async {
      return http.Response(jsonEncode({'message': 'Invalid credentials'}), 401);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
      onUnauthorized: () async {
        unauthorizedCalls += 1;
      },
    );

    await expectLater(
      () => apiClient.post('/api/v1/auth/login', body: {'email': 'a@b.c', 'password': 'x'}),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );
    await expectLater(
      () => apiClient.post('/api/v1/auth/register', body: {'email': 'a@b.c', 'password': 'x'}),
      throwsA(predicate<ApiException>((e) => e.isUnauthorized)),
    );

    expect(unauthorizedCalls, equals(0));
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
