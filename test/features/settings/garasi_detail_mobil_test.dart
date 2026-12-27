import 'dart:convert';

import 'package:auto/core/models/vehicle_model.dart';
import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/settings/widgets/detail_mobil.dart';
import 'package:auto/features/settings/widgets/garasi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _catalogJson = {
  'id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
  'brand': 'Honda',
  'model': 'Brio',
  'variant': 'RS 1.2 CVT',
  'engineCapacityCc': 1199,
  'fuelType': 'PETROL',
  'transmission': 'CVT',
  'visionClassName': 'Honda - Brio',
  'isActive': true,
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Garasi displays Menunggu Verifikasi Katalog badge only for PENDING_CATALOG vehicles',
      (tester) async {
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/vehicles') {
        return http.Response(
          jsonEncode([
            {
              'id': 'v1',
              'userId': 'u1',
              'catalogId': null,
              'licensePlate': 'B 1001 PND',
              'vin': 'MHRGK585000000099',
              'brand': 'Honda',
              'model': 'Pending Verification',
              'year': 2024,
              'engineCapacityCc': null,
              'verificationStatus': 'PENDING_CATALOG',
              'currentOdometerKm': 100.0,
              'healthScore': 100.0,
              'healthStatus': 'NORMAL',
            },
            {
              'id': 'v2',
              'userId': 'u1',
              'catalogId': _catalogJson['id'],
              'licensePlate': 'B 2002 VRF',
              'vin': 'MHRGK585000000001',
              'brand': 'Honda',
              'model': 'Brio',
              'year': 2023,
              'engineCapacityCc': 1199,
              'verificationStatus': 'VERIFIED',
              'currentOdometerKm': 5000.0,
              'healthScore': 98.0,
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
    await apiClient.setAccessToken('jwt', persist: false);
    final provider = VehiclesProvider(apiClient: apiClient);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<VehiclesProvider>.value(value: provider),
        ],
        child: const MaterialApp(home: Garasi()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('B 1001 PND'), findsOneWidget);
    expect(find.text('B 2002 VRF'), findsOneWidget);
    // Exactly one badge for PENDING_CATALOG vehicle
    expect(find.text('Menunggu Verifikasi Katalog'), findsOneWidget);

    apiClient.dispose();
  });

  testWidgets('DetailMobilScreen._showEditDialog omits free-text brand/model and allows saving PENDING_CATALOG unit fields without forcing catalogId',
      (tester) async {
    Map<String, dynamic>? capturedPatchBody;

    const pendingVehicle = VehicleModel(
      id: 'v-pending',
      userId: 'u1',
      catalogId: null,
      licensePlate: 'B 1111 OLD',
      vin: 'MHRGK585000000099',
      brand: 'Honda',
      model: 'Pending Verification',
      year: 2024,
      engineCapacityCc: null,
      verificationStatus: 'PENDING_CATALOG',
      currentOdometerKm: 1500.0,
      healthScore: 100.0,
      healthStatus: 'NORMAL',
    );

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicle-catalogs') {
        return http.Response(jsonEncode([_catalogJson]), 200);
      }
      if (request.method == 'PATCH' && request.url.path == '/api/v1/vehicles/v-pending') {
        capturedPatchBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'v-pending',
            'userId': 'u1',
            'catalogId': capturedPatchBody!['catalogId'],
            'licensePlate': capturedPatchBody!['licensePlate'],
            'vin': 'MHRGK585000000099',
            'brand': capturedPatchBody!.containsKey('catalogId') ? 'Honda' : 'Honda',
            'model': capturedPatchBody!.containsKey('catalogId')
                ? 'Brio'
                : 'Pending Verification',
            'year': capturedPatchBody!['year'],
            'engineCapacityCc': capturedPatchBody!.containsKey('catalogId') ? 1199 : null,
            'verificationStatus': capturedPatchBody!.containsKey('catalogId')
                ? 'VERIFIED'
                : 'PENDING_CATALOG',
            'currentOdometerKm': capturedPatchBody!['currentOdometerKm'],
            'healthScore': 100.0,
            'healthStatus': 'NORMAL',
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt', persist: false);
    final vehiclesProvider = VehiclesProvider(apiClient: apiClient);
    final obdProvider = ObdConnectionProvider(tokenProvider: () => 'jwt');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<VehiclesProvider>.value(value: vehiclesProvider),
          ChangeNotifierProvider<ObdConnectionProvider>.value(value: obdProvider),
        ],
        child: const MaterialApp(
          home: DetailMobilScreen(vehicle: pendingVehicle),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Menunggu Verifikasi Katalog'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit Kendaraan'));
    await tester.pumpAndSettle();

    // Free-text Merek/Model inputs are completely removed
    expect(find.widgetWithText(TextFormField, 'Merek'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'Model'), findsNothing);
    expect(find.text('Spesifikasi Saat Ini (Terkunci)'), findsOneWidget);

    // Save only updated plate & odometer without choosing a catalog variant
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Plat Nomor'),
      'B 2222 NEW',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(capturedPatchBody, isNotNull);
    expect(capturedPatchBody!['licensePlate'], equals('B 2222 NEW'));
    expect(capturedPatchBody!.containsKey('catalogId'), isFalse);

    // Re-open edit dialog and optionally bind a catalog variant -> sends catalogId
    await tester.tap(find.byTooltip('Edit Kendaraan'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Merek Katalog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Honda').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Model & Varian Katalog'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('RS 1.2 CVT').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(capturedPatchBody!['catalogId'], equals(_catalogJson['id']));

    obdProvider.dispose();
    apiClient.dispose();
  });
}
