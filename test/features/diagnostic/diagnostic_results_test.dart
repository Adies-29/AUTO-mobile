import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/obd/obd_wifi_service.dart';
import 'package:auto/core/obd/telemetry_sync_service.dart';
import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/diagnostic/screens/diagnostic_results_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

class _FakeObdWifiService extends ObdWifiService {
  bool _connected = false;
  bool clearCalled = false;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connectAndStartPolling({
    required String host,
    required int port,
    required bool bindToWifi,
    String protocolCommand = 'ATSP0',
  }) async {
    _connected = true;
  }

  @override
  Future<List<String>> scanDtcs() async => ['P0300'];

  @override
  Future<bool> clearDtcs() async {
    clearCalled = true;
    return true;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'DiagnosticResultsScreen executes Mode 04 clear flow after confirmation dialog',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const vehicleId = '22222222-2222-4222-8222-222222222222';
      final obdService = _FakeObdWifiService();
      var resolvedDtc = false;

      final mockHttp = MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/api/v1/vehicles') {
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
                'healthScore': 85,
                'healthStatus': 'NORMAL',
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/diagnostics/dtc/sync') {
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
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response(
            jsonEncode({
              'syncedCount': 1,
              'newCodes': ['P0300'],
              'activeDtcs': [
                {
                  'id': 'dtc-1',
                  'vehicleId': vehicleId,
                  'code': 'P0300',
                  'description': 'Misfire',
                  'isResolved': false,
                  'detectedAt': '2026-12-10T07:00:00.000Z',
                },
              ],
              'healthScore': 85,
              'healthStatus': 'NORMAL',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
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
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/api/v1/diagnostics/dtc/dtc-1/resolve') {
          resolvedDtc = true;
          return http.Response(
            jsonEncode({
              'id': 'dtc-1',
              'vehicleId': vehicleId,
              'code': 'P0300',
              'isResolved': true,
              'detectedAt': '2026-12-10T07:00:00.000Z',
              'resolvedAt': '2026-12-10T08:00:00.000Z',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final apiClient = ApiClient(
        httpClient: mockHttp,
        baseUrlProvider: () => 'http://localhost:3000',
      );
      final obd = ObdConnectionProvider(
        obdWifiService: obdService,
        telemetrySyncService: TelemetrySyncService(
          httpClient: mockHttp,
          socketFactory: (url, {accessToken}) => sio.io(
            url,
            sio.OptionBuilder()
                .setTransports(['websocket'])
                .disableAutoConnect()
                .build(),
          ),
        ),
      );
      final vehicles = VehiclesProvider(apiClient: apiClient);
      final diagnostics = DiagnosticsProvider(apiClient: apiClient);
      final carStatus = CarStatusProvider();

      await vehicles.fetchVehicles();
      await obd.connect(
        obdIp: '192.168.0.10',
        obdPort: 35000,
        bindWifiSocket: false,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: obd),
            ChangeNotifierProvider.value(value: vehicles),
            ChangeNotifierProvider.value(value: diagnostics),
            ChangeNotifierProvider.value(value: carStatus),
          ],
          child: const MaterialApp(home: DiagnosticResultsScreen(isTab: true)),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Scan DTC'));
      await tester.pumpAndSettle();

      expect(find.text('P0300'), findsOneWidget);
      expect(find.text('B 1234 OBD'), findsNothing);
      expect(find.text('Hapus DTC'), findsOneWidget);

      final clearButtonCenter = tester.getCenter(find.text('Hapus DTC'));
      final rescanButtonCenter = tester.getCenter(find.text('Scan Ulang'));
      expect(clearButtonCenter.dx, lessThan(rescanButtonCenter.dx));
      expect(clearButtonCenter.dy, closeTo(rescanButtonCenter.dy, 1));

      await tester.tap(find.text('Hapus DTC'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Kode DTC (Mode 04)?'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Hapus DTC'),
        ),
      );
      await tester.pumpAndSettle();

      expect(obdService.clearCalled, isTrue);
      expect(resolvedDtc, isTrue);
      expect(
        find.text('Mesin Sehat — Tidak Ada\nKode Kerusakan'),
        findsOneWidget,
      );
      expect(find.text('Hapus DTC'), findsNothing);

      await obd.disconnect();
      await tester.pumpWidget(const SizedBox.shrink());
      obd.dispose();
      apiClient.dispose();
    },
  );
}
