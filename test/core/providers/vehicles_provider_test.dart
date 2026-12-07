import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('VehiclesProvider fetches garage list, syncs active vehicle, adds, updates, and deletes vehicles', () async {
    final vehicle1 = {
      'id': '22222222-2222-4222-8222-222222222222',
      'userId': '11111111-1111-4111-8111-111111111111',
      'licensePlate': 'B 1234 OBD',
      'vin': 'MHKA4DA2J00000001',
      'brand': 'Toyota',
      'model': 'Avanza',
      'year': 2022,
      'engineCapacityCc': 1500,
      'currentOdometerKm': 15420.5,
      'healthScore': 95,
      'healthStatus': 'NORMAL',
    };
    final vehicle2 = {
      'id': '33333333-3333-4333-8333-333333333333',
      'userId': '11111111-1111-4111-8111-111111111111',
      'licensePlate': 'B 9999 XYZ',
      'vin': null,
      'brand': 'Honda',
      'model': 'Brio',
      'year': 2023,
      'engineCapacityCc': 1200,
      'currentOdometerKm': 5000.0,
      'healthScore': 100,
      'healthStatus': 'NORMAL',
    };

    final capturedAuthHeaders = <String?>[];
    String? syncedVehicleId;

    final mockHttp = MockClient((request) async {
      capturedAuthHeaders.add(request.headers['Authorization']);
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicles') {
        return http.Response(jsonEncode([vehicle1]), 200);
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['licensePlate'] == 'DUP 123') {
          return http.Response(jsonEncode({'message': 'Conflict'}), 409);
        }
        return http.Response(jsonEncode(vehicle2), 201);
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/vehicles/${vehicle2['id']}') {
        return http.Response(
          jsonEncode({...vehicle2, 'currentOdometerKm': 6200.0}),
          200,
        );
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/api/v1/vehicles/${vehicle2['id']}') {
        return http.Response(jsonEncode({'deleted': true, 'id': vehicle2['id']}), 200);
      }
      return http.Response('Not found', 404);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt-garage-token', persist: false);

    final provider = VehiclesProvider(
      apiClient: apiClient,
      onActiveVehicleChanged: (id) async {
        syncedVehicleId = id;
      },
    );

    final fetched = await provider.fetchVehicles();
    expect(fetched.length, equals(1));
    expect(provider.activeVehicle?.id, equals(vehicle1['id']));
    expect(syncedVehicleId, equals(vehicle1['id']));

    // 409 Conflict check
    await expectLater(
      () => provider.addVehicle(
        licensePlate: 'DUP 123',
        brand: 'Honda',
        model: 'Jazz',
        year: 2021,
      ),
      throwsA(predicate<ApiException>((e) => e.isConflict)),
    );

    // Add + select new active vehicle
    final created = await provider.addVehicle(
      licensePlate: 'B 9999 XYZ',
      brand: 'Honda',
      model: 'Brio',
      year: 2023,
    );
    expect(provider.vehicles.length, equals(2));

    await provider.selectActiveVehicle(created);
    expect(syncedVehicleId, equals(created.id));

    // Update vehicle
    final updated = await provider.updateVehicle(
      created.id,
      currentOdometerKm: 6200.0,
    );
    expect(updated.currentOdometerKm, equals(6200.0));

    // Delete active vehicle -> falls back cleanly to remaining vehicle1
    await provider.deleteVehicle(created.id);
    expect(provider.vehicles.length, equals(1));
    expect(provider.activeVehicle?.id, equals(vehicle1['id']));
    expect(syncedVehicleId, equals(vehicle1['id']));

    for (final header in capturedAuthHeaders) {
      expect(header, equals('Bearer jwt-garage-token'));
    }
    apiClient.dispose();
  });
}
