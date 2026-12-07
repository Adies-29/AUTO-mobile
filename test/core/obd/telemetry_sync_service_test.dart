import 'dart:convert';

import 'package:auto/core/obd/obd_telemetry_model.dart';
import 'package:auto/core/obd/telemetry_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

void main() {
  test('TelemetrySyncService buffers when offline and flushes in batches of max 50', () async {
    final requests = <http.Request>[];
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
      socketFactory: (url) => sio.io(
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

    // Flush should split 65 items into 2 batch requests (50 + 15) + 1 startTrip + 1 endTrip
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
}
