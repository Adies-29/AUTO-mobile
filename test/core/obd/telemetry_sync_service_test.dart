import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/obd/obd_telemetry_model.dart';
import 'package:auto/core/obd/telemetry_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

void main() {
  test('TelemetrySyncService attaches Bearer token, Socket.IO auth.token, and flushes in batches of 50', () async {
    final requests = <http.Request>[];
    String? capturedSocketUrl;
    String? capturedSocketToken;

    final mockClient = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/trips/start')) {
        return http.Response(jsonEncode({'id': 'trip-uuid-1'}), 201);
      }
      if (request.url.path.endsWith('/ingest')) {
        return http.Response(jsonEncode({'accepted': 50, 'queued': true}), 200);
      }
      if (request.url.path.endsWith('/end')) {
        return http.Response(jsonEncode({'id': 'trip-uuid-1', 'status': 'COMPLETED'}), 200);
      }
      return http.Response('Not Found', 404);
    });

    final syncService = TelemetrySyncService(
      httpClient: mockClient,
      socketFactory: (url, {accessToken}) {
        capturedSocketUrl = url;
        capturedSocketToken = accessToken;
        return sio.io(
          url,
          sio.OptionBuilder()
              .setTransports(['websocket'])
              .disableAutoConnect()
              .setAuth({'token': accessToken ?? ''})
              .build(),
        );
      },
    );

    await syncService.startSync(
      backendBaseUrl: 'http://localhost:3000',
      vehicleId: '22222222-2222-4222-8222-222222222222',
      accessToken: 'jwt-driver-token-123',
    );

    expect(capturedSocketUrl, equals('http://localhost:3000/telemetry'));
    expect(capturedSocketToken, equals('jwt-driver-token-123'));

    // Since autoConnect is disabled and socket is disconnected, 65 records go into offline buffer
    for (var i = 0; i < 65; i++) {
      syncService.sendTelemetry(
        ObdTelemetryData(
          recordedAt: DateTime.utc(2026, 12, 4, 6, 30, i % 60),
          engineRpm: 1500.0 + i,
        ),
      );
    }

    expect(syncService.bufferedCount, equals(65));
    expect(syncService.status, equals(BackendSyncStatus.offlineBuffered));

    await syncService.stopSync();

    // Every HTTP call must carry Authorization: Bearer <token>
    expect(requests.length, equals(4)); // start + 2 ingest batches + end
    for (final req in requests) {
      expect(req.headers['Authorization'], equals('Bearer jwt-driver-token-123'));
    }

    final ingestRequests = requests.where((r) => r.url.path.endsWith('/ingest')).toList();
    expect(ingestRequests.length, equals(2));

    final firstBatch = jsonDecode(ingestRequests[0].body) as Map<String, dynamic>;
    final secondBatch = jsonDecode(ingestRequests[1].body) as Map<String, dynamic>;
    expect((firstBatch['logs'] as List).length, equals(50));
    expect((secondBatch['logs'] as List).length, equals(15));
    expect(syncService.bufferedCount, equals(0));
    expect(requests.any((r) => r.url.path.endsWith('/trips/trip-uuid-1/end')), isTrue);

    syncService.dispose();
  });

  test('TelemetrySyncService preserves local buffer and logs clear error on 401 Unauthorized', () async {
    final mockClient = MockClient((request) async {
      return http.Response(jsonEncode({'statusCode': 401, 'message': 'Unauthorized'}), 401);
    });

    final syncService = TelemetrySyncService(
      httpClient: mockClient,
      tokenProvider: () => 'expired-token',
      socketFactory: (url, {accessToken}) => sio.io(
        url,
        sio.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .setAuth({'token': accessToken ?? ''})
            .build(),
      ),
    );

    await syncService.startSync(
      backendBaseUrl: 'http://localhost:3000',
      vehicleId: '22222222-2222-4222-8222-222222222222',
    );

    expect(syncService.lastError, contains('401'));

    syncService.sendTelemetry(
      ObdTelemetryData(
        recordedAt: DateTime.utc(2026, 12, 7, 10, 0, 0),
        engineRpm: 1800,
      ),
    );

    await syncService.flushOfflineBuffer();

    // Buffer MUST be preserved on 401 Unauthorized
    expect(syncService.bufferedCount, equals(1));
    expect(syncService.lastError, contains('401'));
    expect(syncService.status, equals(BackendSyncStatus.offlineBuffered));

    syncService.dispose();
  });

  test('TelemetrySyncService retries trips/start & ingest once after 401 tokenRefreshHandler success', () async {
    var currentToken = 'expired-jwt';
    var refreshCalls = 0;
    var authExpiredCalls = 0;
    String? socketTokenOnConnect;

    final mockClient = MockClient((request) async {
      if (request.headers['Authorization'] != 'Bearer fresh-jwt') {
        return http.Response(jsonEncode({'statusCode': 401, 'message': 'Expired'}), 401);
      }
      if (request.url.path.endsWith('/trips/start')) {
        return http.Response(jsonEncode({'id': 'trip-refreshed-1'}), 201);
      }
      if (request.url.path.endsWith('/ingest')) {
        return http.Response(jsonEncode({'accepted': 1}), 200);
      }
      return http.Response(jsonEncode({'status': 'COMPLETED'}), 200);
    });

    final syncService = TelemetrySyncService(
      httpClient: mockClient,
      tokenProvider: () => currentToken,
      tokenRefreshHandler: () async {
        refreshCalls += 1;
        currentToken = 'fresh-jwt';
        return true;
      },
      onAuthExpired: () async {
        authExpiredCalls += 1;
      },
      socketFactory: (url, {accessToken}) {
        socketTokenOnConnect = accessToken;
        return sio.io(
          url,
          sio.OptionBuilder()
              .setTransports(['websocket'])
              .disableAutoConnect()
              .setAuth({'token': accessToken ?? ''})
              .build(),
        );
      },
    );

    await syncService.startSync(
      backendBaseUrl: 'http://localhost:3000',
      vehicleId: '22222222-2222-4222-8222-222222222222',
    );

    expect(refreshCalls, equals(1));
    expect(syncService.activeTripId, equals('trip-refreshed-1'));
    expect(socketTokenOnConnect, equals('fresh-jwt'));

    // Now expire token again and ensure flushOfflineBuffer refreshes and retries batch cleanly
    currentToken = 'expired-jwt-2';
    syncService.sendTelemetry(
      ObdTelemetryData(
        recordedAt: DateTime.utc(2026, 12, 17, 10, 0, 0),
        engineRpm: 2100,
      ),
    );
    await syncService.flushOfflineBuffer();

    expect(refreshCalls, equals(2));
    expect(syncService.bufferedCount, equals(0));
    expect(authExpiredCalls, equals(0));

    syncService.dispose();
  });

  test('TelemetrySyncService refreshes WebSocket token once on 401 exception and stops on repeated failure', () async {
    var currentToken = 'ws-jwt-v1';
    final socketTokens = <String?>[];
    var refreshCalls = 0;
    var authExpiredCalls = 0;
    var shouldRefreshSucceed = true;

    final mockClient = MockClient((request) async {
      if (request.url.path.endsWith('/trips/start')) {
        return http.Response(jsonEncode({'id': 'trip-ws-1'}), 201);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    final syncService = TelemetrySyncService(
      httpClient: mockClient,
      tokenProvider: () => currentToken,
      tokenRefreshHandler: () async {
        refreshCalls += 1;
        if (!shouldRefreshSucceed) {
          return false;
        }
        currentToken = 'ws-jwt-v2';
        return true;
      },
      onAuthExpired: () async {
        authExpiredCalls += 1;
      },
      socketFactory: (url, {accessToken}) {
        socketTokens.add(accessToken);
        return sio.io(
          url,
          sio.OptionBuilder()
              .setTransports(['websocket'])
              .disableAutoConnect()
              .setAuth({'token': accessToken ?? ''})
              .build(),
        );
      },
    );

    await syncService.startSync(
      backendBaseUrl: 'http://localhost:3000',
      vehicleId: '22222222-2222-4222-8222-222222222222',
    );
    expect(socketTokens, equals(['ws-jwt-v1']));

    // Simulate server WS sending 401 exception -> 1x refresh + reconnect with new token
    syncService.handleSocketExceptionPayload({'statusCode': 401, 'message': 'Unauthorized'});
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(refreshCalls, equals(1));
    expect(socketTokens, equals(['ws-jwt-v1', 'ws-jwt-v2']));
    expect(authExpiredCalls, equals(0));

    // A second 401 before a successful connect halts reconnect loop and triggers onAuthExpired
    shouldRefreshSucceed = false;
    syncService.handleSocketConnectErrorPayload({'statusCode': 401, 'message': 'Unauthorized'});
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(refreshCalls, equals(1));
    expect(authExpiredCalls, equals(1));
    expect(syncService.lastError, contains('401'));

    syncService.dispose();
  });

  test('TelemetrySyncService keeps offline buffer on refresh network error without expiring session', () async {
    var authExpiredCalls = 0;

    final mockClient = MockClient((_) async {
      return http.Response(jsonEncode({'statusCode': 401, 'message': 'Unauthorized'}), 401);
    });

    final syncService = TelemetrySyncService(
      httpClient: mockClient,
      tokenProvider: () => 'expired-jwt',
      tokenRefreshHandler: () async {
        throw const ApiException(message: 'Network down', isNetworkError: true);
      },
      onAuthExpired: () async {
        authExpiredCalls += 1;
      },
      socketFactory: (url, {accessToken}) => sio.io(
        url,
        sio.OptionBuilder().setTransports(['websocket']).disableAutoConnect().build(),
      ),
    );

    await syncService.startSync(
      backendBaseUrl: 'http://localhost:3000',
      vehicleId: '22222222-2222-4222-8222-222222222222',
    );
    expect(authExpiredCalls, equals(0));
    expect(syncService.status, equals(BackendSyncStatus.offlineBuffered));

    syncService.dispose();
  });

  test('TelemetrySyncService forwards anomaly:alert payloads when active and ignores after stopSync', () async {
    final receivedAlerts = <Map<String, dynamic>>[];

    final syncService = TelemetrySyncService(
      httpClient: MockClient((_) async => http.Response('Not found', 404)),
      onAnomalyAlert: receivedAlerts.add,
      socketFactory: (url, {accessToken}) => sio.io(
        url,
        sio.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .build(),
      ),
    );

    await syncService.startSync(
      backendBaseUrl: 'http://localhost:3000',
      vehicleId: '22222222-2222-4222-8222-222222222222',
    );

    syncService.handleAnomalyAlertPayload({
      'id': 'alert-1',
      'vehicleId': '22222222-2222-4222-8222-222222222222',
      'source': 'RULE_ENGINE',
      'severity': 'CRITICAL',
      'title': 'Overheating Mesin',
      'description': 'Coolant 109°C',
      'isAcknowledged': false,
    });
    syncService.handleAnomalyAlertPayload(
      jsonEncode({
        'id': 'alert-2',
        'vehicleId': '22222222-2222-4222-8222-222222222222',
        'source': 'ML_MODEL',
        'severity': 'MEDIUM',
        'title': 'Anomali ML',
        'description': 'Score -0.35',
        'isAcknowledged': false,
      }),
    );

    expect(receivedAlerts.length, equals(2));
    expect(receivedAlerts.first['id'], equals('alert-1'));
    expect(receivedAlerts.last['source'], equals('ML_MODEL'));

    await syncService.stopSync();
    syncService.handleAnomalyAlertPayload({'id': 'alert-3'});
    expect(receivedAlerts.length, equals(2));

    syncService.dispose();
  });
}
