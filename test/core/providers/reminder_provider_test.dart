import 'dart:convert';
import 'dart:io';

import 'package:auto/core/models/maintenance_model.dart';
import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('MaintenanceRecordModel handles nullable fields and unknown enum safely', () {
    final model = MaintenanceRecordModel.fromJson({
      'id': 'maint-1',
      'vehicleId': 'veh-1',
      'type': 'UNKNOWN_TYPE',
      'status': 'SCHEDULED',
      'title': 'Servis Berkala',
      'notes': null,
      'triggeredByAlertId': null,
      'targetOdometerKm': null,
      'dueDate': null,
      'completedAt': null,
      'costEstimate': null,
      'createdAt': '2026-12-10T00:00:00.000Z',
      'updatedAt': '2026-12-10T00:00:00.000Z',
    });

    expect(model.type, equals(MaintenanceType.generalInspection));
    expect(model.status, equals(MaintenanceStatus.scheduled));
    expect(model.dueDate, isNull);
    expect(model.costEstimate, isNull);
    expect(model.isActive, isTrue);
  });

  test('ReminderProvider fetches, caches offline, creates, and completes maintenance records', () async {
    const vehicleId = '22222222-2222-4222-8222-222222222222';
    String? refreshedVehicleId;

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/maintenance/vehicles/$vehicleId') {
        return http.Response(
          jsonEncode([
            {
              'id': 'maint-1',
              'vehicleId': vehicleId,
              'type': 'COOLANT_FLUSH',
              'status': 'PENDING',
              'title': 'Kuras Radiator',
              'notes': 'Auto ticket',
              'triggeredByAlertId': 'alert-1',
              'costEstimate': 250000,
              'createdAt': '2026-12-10T01:00:00.000Z',
              'updatedAt': '2026-12-10T01:00:00.000Z',
            },
          ]),
          200,
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/maintenance') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'maint-2',
            'vehicleId': vehicleId,
            'type': body['type'],
            'status': body['status'],
            'title': body['title'],
            'dueDate': body['dueDate'],
            'createdAt': '2026-12-10T02:00:00.000Z',
            'updatedAt': '2026-12-10T02:00:00.000Z',
          }),
          201,
        );
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/maintenance/maint-1/status') {
        return http.Response(
          jsonEncode({
            'id': 'maint-1',
            'vehicleId': vehicleId,
            'type': 'COOLANT_FLUSH',
            'status': 'COMPLETED',
            'title': 'Kuras Radiator',
            'completedAt': '2026-12-10T03:00:00.000Z',
            'createdAt': '2026-12-10T01:00:00.000Z',
            'updatedAt': '2026-12-10T03:00:00.000Z',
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
    await apiClient.setAccessToken('jwt-1', persist: false);

    final provider = ReminderProvider(
      apiClient: apiClient,
      onMaintenanceCompleted: (id) async {
        refreshedVehicleId = id;
      },
    );

    await provider.onActiveVehicleChanged(vehicleId);
    expect(provider.activeRecords.length, equals(1));
    expect(provider.activeCount, equals(1));
    expect(provider.hasUrgentMaintenance, isTrue);

    final created = await provider.createMaintenanceSchedule(
      vehicleId: vehicleId,
      type: MaintenanceType.oilChange,
      title: 'Ganti Oli Berkala',
      dueDate: DateTime.utc(2027, 3, 10),
    );
    expect(created.id, equals('maint-2'));
    expect(provider.activeCount, equals(2));

    final completed = await provider.markMaintenanceCompleted('maint-1');
    expect(completed.isCompleted, isTrue);
    expect(provider.activeCount, equals(1));
    expect(provider.completedRecords.length, equals(1));
    expect(refreshedVehicleId, equals(vehicleId));
    apiClient.dispose();

    // Offline fallback reads cached SharedPreferences seamlessly
    final offlineClient = ApiClient(
      httpClient: MockClient((_) async => throw const SocketException('Offline')),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final offlineProvider = ReminderProvider(apiClient: offlineClient);
    await offlineProvider.fetchMaintenanceForVehicle(vehicleId);

    expect(offlineProvider.isOfflineFallback, isTrue);
    expect(offlineProvider.records.length, equals(2));
    offlineClient.dispose();
  });
}
