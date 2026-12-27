import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/settings/widgets/reminder_settings_sheet.dart';
import 'package:auto/features/shared/widgets/service_reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ServiceReminderSheet replaces hardcoded dates with API data and completes ticket', (tester) async {
    const vehicleId = '22222222-2222-4222-8222-222222222222';
    var completedCalled = false;

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-driver-1',
            'user': {
              'id': 'user-1',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/vehicles') {
        return http.Response(
          jsonEncode([
            {
              'id': vehicleId,
              'userId': 'user-1',
              'licensePlate': 'B 1234 OBD',
              'brand': 'Toyota',
              'model': 'Avanza',
              'year': 2022,
              'currentOdometerKm': 12000,
              'healthScore': 80,
              'healthStatus': 'NORMAL',
            },
          ]),
          200,
        );
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/maintenance/vehicles/$vehicleId') {
        return http.Response(
          jsonEncode([
            {
              'id': 'maint-1',
              'vehicleId': vehicleId,
              'type': 'OIL_CHANGE',
              'status': 'SCHEDULED',
              'title': 'Ganti Oli Berkala 10rb',
              'dueDate': '2027-03-10T09:00:00.000Z',
              'createdAt': '2026-12-10T07:00:00.000Z',
              'updatedAt': '2026-12-10T07:00:00.000Z',
            },
          ]),
          200,
        );
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/maintenance/maint-1/status') {
        completedCalled = true;
        return http.Response(
          jsonEncode({
            'id': 'maint-1',
            'vehicleId': vehicleId,
            'type': 'OIL_CHANGE',
            'status': 'COMPLETED',
            'title': 'Ganti Oli Berkala 10rb',
            'dueDate': '2027-03-10T09:00:00.000Z',
            'completedAt': '2026-12-10T08:00:00.000Z',
            'createdAt': '2026-12-10T07:00:00.000Z',
            'updatedAt': '2026-12-10T08:00:00.000Z',
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final apiClient = ApiClient(httpClient: mockHttp, baseUrlProvider: () => 'http://localhost:3000');
    final auth = AuthProvider(apiClient: apiClient);
    final vehicles = VehiclesProvider(apiClient: apiClient);
    final reminder = ReminderProvider(apiClient: apiClient);

    await auth.login('driver@auto.local', 'Driver123!');
    await vehicles.fetchVehicles();
    await reminder.onActiveVehicleChanged(vehicleId);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: vehicles),
          ChangeNotifierProvider.value(value: reminder),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ServiceReminderSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10 Mei 2024'), findsNothing);
    expect(find.text('30 Hari Lagi'), findsNothing);
    expect(find.text('Ganti Oli Berkala 10rb'), findsOneWidget);
    expect(find.text('SCHEDULED'), findsOneWidget);
    expect(find.text('Selesaikan Servis'), findsOneWidget);

    await tester.tap(find.text('Selesaikan Servis'));
    await tester.pumpAndSettle();
    expect(find.text('Tandai Servis Selesai?'), findsOneWidget);

    await tester.tap(find.text('Selesaikan'));
    await tester.pumpAndSettle();

    expect(completedCalled, isTrue);
    expect(find.text('COMPLETED'), findsOneWidget);
    expect(find.text('Jadwal servis ditandai selesai'), findsOneWidget);
    apiClient.dispose();
  });

  testWidgets('ReminderSettingsSheet submits POST /maintenance schedule', (tester) async {
    const vehicleId = '22222222-2222-4222-8222-222222222222';
    Map<String, dynamic>? createdPayload;

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-driver-1',
            'user': {
              'id': 'user-1',
              'name': 'Driver',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/vehicles') {
        return http.Response(
          jsonEncode([
            {
              'id': vehicleId,
              'userId': 'user-1',
              'licensePlate': 'B 1234 OBD',
              'brand': 'Toyota',
              'model': 'Avanza',
              'year': 2022,
              'currentOdometerKm': 12000,
              'healthScore': 95,
              'healthStatus': 'NORMAL',
            },
          ]),
          200,
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/maintenance') {
        createdPayload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'maint-new',
            'vehicleId': vehicleId,
            'type': createdPayload!['type'],
            'status': createdPayload!['status'],
            'title': createdPayload!['title'],
            'dueDate': createdPayload!['dueDate'],
            'createdAt': '2026-12-10T08:00:00.000Z',
            'updatedAt': '2026-12-10T08:00:00.000Z',
          }),
          201,
        );
      }
      return http.Response('Not found', 404);
    });

    final apiClient = ApiClient(httpClient: mockHttp, baseUrlProvider: () => 'http://localhost:3000');
    final auth = AuthProvider(apiClient: apiClient);
    final vehicles = VehiclesProvider(apiClient: apiClient);
    final reminder = ReminderProvider(apiClient: apiClient);

    await auth.login('driver@auto.local', 'Driver123!');
    await vehicles.fetchVehicles();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: vehicles),
          ChangeNotifierProvider.value(value: reminder),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const ReminderSettingsSheet(),
                  );
                },
                child: const Text('Buka Pengaturan'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Pengaturan'));
    await tester.pumpAndSettle();

    expect(find.text('Jadwal Servis'), findsOneWidget);
    final saveButton = find.descendant(
      of: find.byType(ElevatedButton),
      matching: find.textContaining('Jadwalkan '),
    );
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(createdPayload, isNotNull);
    expect(createdPayload!['vehicleId'], equals(vehicleId));
    expect(createdPayload!['type'], equals('OIL_CHANGE'));
    expect(reminder.activeCount, equals(1));
    expect(find.text('Jadwal servis berhasil disimpan ke server'), findsOneWidget);
    apiClient.dispose();
  });
}
