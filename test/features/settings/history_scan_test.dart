import 'dart:convert';

import 'package:auto/core/models/vehicle_model.dart';
import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/settings/widgets/history_scan.dart';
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

  testWidgets(
    'HistoryScanScreen renders acknowledge badges and updates state on Tandai Ditinjau',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const vehicleId = '22222222-2222-4222-8222-222222222222';
      var acknowledgedCalled = false;

      final mockHttp = MockClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/dtc')) {
          return http.Response(jsonEncode([]), 200);
        }
        if (request.method == 'GET' && request.url.path.endsWith('/alerts')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'alert-1',
                'vehicleId': vehicleId,
                'source': 'RULE_ENGINE',
                'severity': 'CRITICAL',
                'title': 'Indikasi Overheating Mesin',
                'description': 'Suhu coolant 109.5°C',
                'metricsSnapshot': {'coolantTempC': 109.5, 'engineRpm': 3120},
                'isAcknowledged': false,
                'createdAt': '2026-12-10T07:00:00.000Z',
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path ==
                '/api/v1/diagnostics/alerts/alert-1/acknowledge') {
          acknowledgedCalled = true;
          return http.Response(
            jsonEncode({
              'id': 'alert-1',
              'vehicleId': vehicleId,
              'source': 'RULE_ENGINE',
              'severity': 'CRITICAL',
              'title': 'Indikasi Overheating Mesin',
              'description': 'Suhu coolant 109.5°C',
              'metricsSnapshot': {'coolantTempC': 109.5, 'engineRpm': 3120},
              'isAcknowledged': true,
              'createdAt': '2026-12-10T07:00:00.000Z',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/vehicles/$vehicleId') {
          return http.Response(
            jsonEncode({
              'id': vehicleId,
              'userId': 'user-1',
              'licensePlate': 'B 1234 OBD',
              'brand': 'Toyota',
              'model': 'Avanza',
              'year': 2022,
              'currentOdometerKm': 12000,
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
      final diagnostics = DiagnosticsProvider(apiClient: apiClient);
      final vehicles = VehiclesProvider(apiClient: apiClient);
      const vehicle = VehicleModel(
        id: vehicleId,
        userId: 'user-1',
        licensePlate: 'B 1234 OBD',
        brand: 'Toyota',
        model: 'Avanza',
        year: 2022,
        currentOdometerKm: 12000,
        healthScore: 75,
        healthStatus: 'WARNING',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: diagnostics),
            ChangeNotifierProvider.value(value: vehicles),
          ],
          child: const MaterialApp(home: HistoryScanScreen(vehicle: vehicle)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .getSize(find.byKey(const ValueKey('history-dtc-segment')))
            .height,
        44,
      );
      expect(find.text('Belum ada riwayat Kode DTC ECU'), findsOneWidget);
      expect(find.textContaining('Ringkasan:'), findsNothing);
      expect(find.text('Indikasi Overheating Mesin'), findsNothing);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      await tester.tap(find.text('Anomaly Alert'));
      await tester.pumpAndSettle();

      expect(find.text('Belum Ditinjau'), findsOneWidget);
      expect(find.text('ECT 109.5°C'), findsOneWidget);
      expect(find.text('Tandai Ditinjau'), findsOneWidget);

      await tester.tap(find.text('Tandai Ditinjau'));
      await tester.pumpAndSettle();

      expect(acknowledgedCalled, isTrue);
      expect(find.text('Sudah Ditinjau'), findsOneWidget);
      expect(find.text('Tandai Ditinjau'), findsNothing);
      expect(find.text('1'), findsNothing);
      expect(
        find.text('Alert ditandai sudah ditinjau • Skor kesehatan diperbarui'),
        findsOneWidget,
      );
      apiClient.dispose();
    },
  );
}
