import 'dart:convert';
import 'dart:typed_data';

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

  test('VehiclesProvider.identifyVehicleFromPhoto parses all 4 v3 statuses and filters Other - Non Target', () async {
    var step = 0;
    final mockHttp = MockClient((request) async {
      expect(request.url.path, equals('/api/v1/vehicles/identify'));
      expect(request.headers['Authorization'], equals('Bearer jwt-vision'));
      step += 1;

      if (step == 1) {
        return http.Response(
          jsonEncode({
            'recognized': true,
            'status': 'MATCHED',
            'reason': null,
            'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
            'inferenceMs': 362.4,
            'detection': {
              'confidence': 0.78,
              'bbox': [42, 68, 590, 412],
            },
            'prediction': {
              'label': 'Toyota - Avanza G',
              'brand': 'Toyota',
              'model': 'Avanza G',
              'suggestedEngineCapacityCc': 1500,
              'confidence': 0.9861,
            },
            'topCandidates': [
              {
                'label': 'Toyota - Avanza G',
                'brand': 'Toyota',
                'model': 'Avanza G',
                'suggestedEngineCapacityCc': 1500,
                'confidence': 0.9861,
              },
            ],
          }),
          200,
        );
      }

      if (step == 2) {
        return http.Response(
          jsonEncode({
            'recognized': false,
            'status': 'UNSUPPORTED_VEHICLE',
            'reason': null,
            'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
            'inferenceMs': 240.0,
            'detection': {'confidence': 0.81, 'bbox': [10, 10, 400, 300]},
            'prediction': null,
            'topCandidates': [
              {
                'label': 'Other - Non Target',
                'brand': 'Other',
                'model': 'Non Target',
                'suggestedEngineCapacityCc': null,
                'confidence': 0.92,
              },
            ],
            'unsupportedConfidence': 0.92,
          }),
          200,
        );
      }

      if (step == 3) {
        return http.Response(
          jsonEncode({
            'recognized': false,
            'status': 'LOW_CONFIDENCE',
            'reason': null,
            'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
            'inferenceMs': 280.1,
            'detection': {'confidence': 0.65, 'bbox': [15, 20, 410, 310]},
            'prediction': null,
            'topCandidates': [
              {
                'label': 'Honda - Brio',
                'brand': 'Honda',
                'model': 'Brio',
                'suggestedEngineCapacityCc': 1200,
                'confidence': 0.67,
              },
              {
                'label': 'Other - Non Target',
                'brand': 'Other',
                'model': 'Non Target',
                'suggestedEngineCapacityCc': null,
                'confidence': 0.21,
              },
              {
                'label': 'Hyundai - Creta',
                'brand': 'Hyundai',
                'model': 'Creta',
                'suggestedEngineCapacityCc': 1500,
                'confidence': 0.09,
              },
            ],
          }),
          200,
        );
      }

      return http.Response(
        jsonEncode({
          'recognized': false,
          'status': 'NO_VEHICLE_DETECTED',
          'reason': 'non_car_dominant',
          'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
          'inferenceMs': 91.5,
          'detection': null,
          'prediction': null,
          'topCandidates': [],
        }),
        200,
      );
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt-vision', persist: false);

    final provider = VehiclesProvider(apiClient: apiClient);

    final matched = await provider.identifyVehicleFromPhoto(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'avanza.jpg',
      mimeType: 'image/jpeg',
    );
    expect(matched.isMatched, isTrue);
    expect(matched.prediction?.brand, equals('Toyota'));
    expect(matched.prediction?.model, equals('Avanza G'));
    expect(matched.prediction?.suggestedEngineCapacityCc, equals(1500));

    final unsupported = await provider.identifyVehicleFromPhoto(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'fortuner.jpg',
    );
    expect(unsupported.isUnsupportedVehicle, isTrue);
    expect(unsupported.recognized, isFalse);
    expect(unsupported.prediction, isNull);
    expect(unsupported.topCandidates, isEmpty);
    expect(unsupported.unsupportedConfidence, equals(0.92));

    final lowConf = await provider.identifyVehicleFromPhoto(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'brio.jpg',
    );
    expect(lowConf.isLowConfidence, isTrue);
    expect(lowConf.prediction, isNull);
    expect(lowConf.topCandidates.length, equals(2));
    expect(lowConf.topCandidates.any((c) => c.label == 'Other - Non Target'), isFalse);

    final noVehicle = await provider.identifyVehicleFromPhoto(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'cat.jpg',
    );
    expect(noVehicle.isNoVehicleDetected, isTrue);
    expect(noVehicle.reason, equals('non_car_dominant'));
    expect(noVehicle.topCandidates, isEmpty);

    apiClient.dispose();
  });
}
