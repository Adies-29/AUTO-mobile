import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/obd/obd_tcp_transport.dart';
import 'package:auto/core/obd/obd_wifi_service.dart';
import 'package:auto/core/obd/telemetry_sync_service.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/home/screens/home_connected.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

class _FakeTransport implements ObdTcpTransport {
  @override
  bool get isConnected => false;
  @override
  Future<void> connect(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 5),
  }) async {}
  @override
  Future<void> disconnect() async {}
  @override
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(milliseconds: 2000),
  }) async => '';
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'HomeConnectedScreen displays vehicle health badge, realtime anomaly banner, and debounces SnackBar',
    (tester) async {
      const vehicleId = '22222222-2222-4222-8222-222222222222';
      final mockHttp = MockClient((request) async {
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
                'healthScore': 85,
                'healthStatus': 'NORMAL',
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final apiClient = ApiClient(
        httpClient: mockHttp,
        baseUrlProvider: () => 'http://localhost:3000',
      );
      final obd = ObdConnectionProvider(
        obdWifiService: ObdWifiService(
          transportFactory: (_) => _FakeTransport(),
        ),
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
      final reminder = ReminderProvider(apiClient: apiClient);
      final auth = AuthProvider(apiClient: apiClient);
      final carStatus = CarStatusProvider();

      await vehicles.fetchVehicles();
      diagnostics.setActiveVehicleId(vehicleId);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider.value(value: apiClient),
            ChangeNotifierProvider.value(value: obd),
            ChangeNotifierProvider.value(value: vehicles),
            ChangeNotifierProvider.value(value: diagnostics),
            ChangeNotifierProvider.value(value: reminder),
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: carStatus),
          ],
          child: const MaterialApp(home: Scaffold(body: HomeConnectedScreen())),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));

      expect(find.text('Toyota Avanza'), findsOneWidget);
      expect(find.text('Kondisi Mobil 85%'), findsOneWidget);
      expect(find.text('Perlu Perhatian'), findsOneWidget);
      expect(find.text('Kesehatan Oli'), findsOneWidget);

      // Emit 2 rapid real-time alerts -> banner appears, SnackBar shows once (debounced)
      diagnostics.prependRealtimeAlert({
        'id': 'alert-1',
        'vehicleId': vehicleId,
        'source': 'RULE_ENGINE',
        'severity': 'CRITICAL',
        'title': 'Overheating Mesin',
        'description': 'Coolant 109°C',
        'isAcknowledged': false,
        'createdAt': '2026-12-10T08:00:00.000Z',
      });
      diagnostics.prependRealtimeAlert({
        'id': 'alert-2',
        'vehicleId': vehicleId,
        'source': 'ML_MODEL',
        'severity': 'HIGH',
        'title': 'Anomali Sensor ML',
        'description': 'Anomaly score -0.6',
        'isAcknowledged': false,
        'createdAt': '2026-12-10T08:00:02.000Z',
      });

      await tester.pump();
      await tester.pump();

      expect(find.text('Peringatan Tinggi Aktif'), findsOneWidget);
      expect(find.text('[HIGH] Anomali Sensor ML'), findsOneWidget);
      expect(find.text('CRITICAL: Overheating Mesin'), findsOneWidget);
      expect(find.text('HIGH: Anomali Sensor ML'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      obd.dispose();
      apiClient.dispose();
    },
  );
}
