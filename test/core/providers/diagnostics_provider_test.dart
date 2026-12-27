import 'dart:convert';
import 'dart:io';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('DiagnosticsProvider.scanAndSyncDtcs syncs Mode 03 codes with Bearer token and updates health', () async {
    const vehicleId = '22222222-2222-4222-8222-222222222222';
    double? updatedScore;
    String? updatedStatus;

    final mockHttp = MockClient((request) async {
      expect(request.headers['Authorization'], equals('Bearer jwt-diag-1'));
      if (request.method == 'POST' && request.url.path == '/api/v1/diagnostics/dtc/sync') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final codes = List<String>.from(body['codes'] as List);
        if (codes.isEmpty) {
          return http.Response(
            jsonEncode({
              'syncedCount': 0,
              'newCodes': [],
              'activeDtcs': [],
              'healthScore': 100,
              'healthStatus': 'NORMAL',
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'syncedCount': 2,
            'newCodes': ['P0300', 'P0562'],
            'activeDtcs': [
              {
                'id': 'dtc-1',
                'vehicleId': vehicleId,
                'code': 'P0300',
                'description':
                    'Random/Multiple Cylinder Misfire Detected — Pembakaran tidak merata pada beberapa silinder',
                'isResolved': false,
                'detectedAt': '2026-12-07T09:00:00.000Z',
              },
              {
                'id': 'dtc-2',
                'vehicleId': vehicleId,
                'code': 'P0562',
                'description': 'System Voltage Low — Tegangan aki terlalu rendah',
                'isResolved': false,
                'detectedAt': '2026-12-07T09:00:00.000Z',
              },
            ],
            'healthScore': 60,
            'healthStatus': 'WARNING',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      if (request.method == 'GET' && request.url.path.endsWith('/dtc')) {
        return http.Response(
          jsonEncode([
            {
              'id': 'dtc-1',
              'vehicleId': vehicleId,
              'code': 'P0300',
              'description': 'Misfire',
              'isResolved': false,
              'detectedAt': '2026-12-07T09:00:00.000Z',
            },
          ]),
          200,
        );
      }

      if (request.method == 'GET' && request.url.path.endsWith('/alerts')) {
        return http.Response(jsonEncode([]), 200);
      }

      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt-diag-1', persist: false);
    final provider = DiagnosticsProvider(apiClient: apiClient);

    // 1. Scan with DTC codes
    final results = await provider.scanAndSyncDtcs(
      vehicleId: vehicleId,
      readEcuDtcs: () async => ['P0300', 'P0562'],
      onHealthUpdated: (score, status) {
        updatedScore = score;
        updatedStatus = status;
      },
    );

    expect(provider.hasCompletedScan, isTrue);
    expect(provider.syncedToBackend, isTrue);
    expect(results.map((e) => e.code).toList(), equals(['P0300', 'P0562']));
    expect(results.first.title, equals('Random/Multiple Cylinder Misfire Detected'));
    expect(updatedScore, equals(60.0));
    expect(updatedStatus, equals('WARNING'));

    // 2. Scan with empty DTCs (Healthy)
    final emptyResults = await provider.scanAndSyncDtcs(
      vehicleId: vehicleId,
      readEcuDtcs: () async => const [],
    );
    expect(emptyResults, isEmpty);
    expect(provider.hasCompletedScan, isTrue);

    // 3. History fetch
    await provider.fetchVehicleHistory(vehicleId);
    expect(provider.dtcHistory.length, equals(1));
    expect(provider.dtcHistory.first.code, equals('P0300'));
    apiClient.dispose();
  });

  test('DiagnosticsProvider preserves Mode 03 scan results gracefully when backend is offline', () async {
    final apiClient = ApiClient(
      httpClient: MockClient((_) async => throw const SocketException('Offline')),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final provider = DiagnosticsProvider(apiClient: apiClient);

    final results = await provider.scanAndSyncDtcs(
      vehicleId: '22222222-2222-4222-8222-222222222222',
      readEcuDtcs: () async => ['P0300'],
    );

    expect(provider.hasCompletedScan, isTrue);
    expect(provider.syncedToBackend, isFalse);
    expect(results.length, equals(1));
    expect(results.first.code, equals('P0300'));
    apiClient.dispose();
  });

  test('DiagnosticsProvider deduplicates realtime alerts and acknowledges alert with health refresh', () async {
    const vehicleId = '22222222-2222-4222-8222-222222222222';
    String? refreshedVehicleId;

    final mockHttp = MockClient((request) async {
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/diagnostics/alerts/alert-rt-1/acknowledge') {
        return http.Response(
          jsonEncode({
            'id': 'alert-rt-1',
            'vehicleId': vehicleId,
            'source': 'RULE_ENGINE',
            'severity': 'CRITICAL',
            'title': 'Overheating Mesin',
            'description': 'Coolant 109°C',
            'metricsSnapshot': {'coolantTempC': 109.0},
            'isAcknowledged': true,
            'createdAt': '2026-12-10T08:00:00.000Z',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('Not Found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final provider = DiagnosticsProvider(apiClient: apiClient);
    provider.setActiveVehicleId(vehicleId);

    final addedFirst = provider.prependRealtimeAlert({
      'id': 'alert-rt-1',
      'vehicleId': vehicleId,
      'source': 'RULE_ENGINE',
      'severity': 'CRITICAL',
      'title': 'Overheating Mesin',
      'description': 'Coolant 109°C',
      'metricsSnapshot': {'coolantTempC': 109.0},
      'isAcknowledged': false,
      'createdAt': '2026-12-10T08:00:00.000Z',
    });
    final addedDuplicate = provider.prependRealtimeAlert({
      'id': 'alert-rt-1',
      'vehicleId': vehicleId,
      'source': 'RULE_ENGINE',
      'severity': 'CRITICAL',
      'title': 'Overheating Mesin',
      'description': 'Coolant 109°C',
      'isAcknowledged': false,
    });
    final addedOtherVehicle = provider.prependRealtimeAlert({
      'id': 'alert-rt-2',
      'vehicleId': '99999999-9999-4999-8999-999999999999',
      'source': 'ML_MODEL',
      'severity': 'MEDIUM',
      'title': 'Other car',
      'description': 'Ignored',
      'isAcknowledged': false,
    });

    expect(addedFirst, isTrue);
    expect(addedDuplicate, isFalse);
    expect(addedOtherVehicle, isFalse);
    expect(provider.alertHistory.length, equals(1));
    expect(provider.unacknowledgedAlertsCount, equals(1));
    expect(provider.alertHistory.first.metricChips, contains('ECT 109.0°C'));

    final ackOk = await provider.acknowledgeAlert(
      'alert-rt-1',
      onVehicleHealthChanged: (id) async {
        refreshedVehicleId = id;
      },
    );
    expect(ackOk, isTrue);
    expect(provider.alertHistory.first.isAcknowledged, isTrue);
    expect(provider.unacknowledgedAlertsCount, equals(0));
    expect(refreshedVehicleId, equals(vehicleId));
    apiClient.dispose();
  });

  test('DiagnosticsProvider.clearAndSyncDtcs runs Mode 04, resolves backend DTCs, and re-syncs', () async {
    const vehicleId = '22222222-2222-4222-8222-222222222222';
    final resolvedIds = <String>[];
    var syncedEmpty = false;
    double? updatedScore;
    String? updatedStatus;

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/diagnostics/vehicles/$vehicleId/dtc') {
        return http.Response(
          jsonEncode([
            {
              'id': 'dtc-1',
              'vehicleId': vehicleId,
              'code': 'P0300',
              'description': 'Misfire',
              'isResolved': false,
              'detectedAt': '2026-12-10T07:00:00.000Z',
            },
          ]),
          200,
        );
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/diagnostics/dtc/dtc-1/resolve') {
        resolvedIds.add('dtc-1');
        return http.Response(
          jsonEncode({
            'id': 'dtc-1',
            'vehicleId': vehicleId,
            'code': 'P0300',
            'isResolved': true,
            'detectedAt': '2026-12-10T07:00:00.000Z',
            'resolvedAt': '2026-12-10T08:05:00.000Z',
          }),
          200,
        );
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/diagnostics/dtc/sync') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        syncedEmpty = (body['codes'] as List).isEmpty;
        return http.Response(
          jsonEncode({
            'syncedCount': 0,
            'newCodes': [],
            'activeDtcs': [],
            'healthScore': 100,
            'healthStatus': 'NORMAL',
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final provider = DiagnosticsProvider(apiClient: apiClient);

    final result = await provider.clearAndSyncDtcs(
      vehicleId: vehicleId,
      clearEcuDtcs: () async => true,
      onHealthUpdated: (score, status) {
        updatedScore = score;
        updatedStatus = status;
      },
    );

    expect(result.ecuCleared, isTrue);
    expect(result.syncedToBackend, isTrue);
    expect(result.resolvedCount, equals(1));
    expect(resolvedIds, equals(['dtc-1']));
    expect(syncedEmpty, isTrue);
    expect(updatedScore, equals(100.0));
    expect(updatedStatus, equals('NORMAL'));
    expect(provider.lastScannedDtcs, isEmpty);
    apiClient.dispose();
  });
}
