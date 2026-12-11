import 'dart:convert';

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
