import 'dart:convert';
import 'dart:typed_data';

import 'package:auto/core/models/vehicle_catalog_model.dart';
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

  test('VehiclesProvider fetches catalogs, decodes VIN (all 4 matchTypes), parses matchedCatalogs, and creates via catalogId or vin', () async {
    final catalogAvanza = {
      'id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
      'brand': 'Toyota',
      'model': 'Avanza',
      'variant': '1.5 G MT',
      'engineCapacityCc': 1496,
      'fuelType': 'PETROL',
      'transmission': 'MT',
      'visionClassName': 'Toyota - Avanza G',
      'isActive': true,
    };
    final catalogBrio = {
      'id': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
      'brand': 'Honda',
      'model': 'Brio',
      'variant': 'Satya 1.2 E CVT',
      'engineCapacityCc': 1199,
      'fuelType': 'PETROL',
      'transmission': 'CVT',
      'visionClassName': 'Honda - Brio',
      'isActive': true,
    };

    var catalogFetchCount = 0;
    Map<String, dynamic>? lastVehiclePostBody;
    Map<String, dynamic>? lastVehiclePatchBody;

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicle-catalogs') {
        catalogFetchCount += 1;
        return http.Response(jsonEncode([catalogAvanza, catalogBrio]), 200);
      }

      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles/decode-vin') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final vin = body['vin'] as String;
        if (vin == 'MHKA4DA2J00000001') {
          return http.Response(
            jsonEncode({
              'vin': vin,
              'wmi': 'MHK',
              'decodedYear': 2022,
              'matchType': 'EXACT_CATALOG',
              'source': 'LOCAL_RULE',
              'needsAdminCatalogMapping': false,
              'brand': 'Toyota',
              'model': 'Avanza',
              'engineCapacityCc': 1496,
              'matchedPrefix': 'MHKA4DA2J',
              'catalog': catalogAvanza,
            }),
            200,
          );
        }
        if (vin == '1HGCM82633A004352') {
          return http.Response(
            jsonEncode({
              'vin': vin,
              'wmi': '1HG',
              'decodedYear': 2003,
              'matchType': 'EXTERNAL_API',
              'source': 'NHTSA_VPIC',
              'needsAdminCatalogMapping': true,
              'brand': 'HONDA',
              'model': 'Accord',
              'engineCapacityCc': 2354,
              'catalog': null,
            }),
            200,
          );
        }
        if (vin == 'MHRGK585000000099') {
          return http.Response(
            jsonEncode({
              'vin': vin,
              'wmi': 'MHR',
              'decodedYear': 2024,
              'matchType': 'PARTIAL_WMI',
              'source': 'LOCAL_WMI',
              'needsAdminCatalogMapping': true,
              'brand': 'Honda',
              'model': null,
              'engineCapacityCc': null,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'vin': vin,
            'wmi': 'ZZZ',
            'decodedYear': null,
            'matchType': 'UNRESOLVED',
            'source': 'NONE',
            'needsAdminCatalogMapping': true,
            'brand': null,
            'model': null,
            'engineCapacityCc': null,
          }),
          200,
        );
      }

      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles/identify') {
        return http.Response(
          jsonEncode({
            'recognized': true,
            'status': 'MATCHED',
            'reason': null,
            'modelVersion': '3.0.0',
            'inferenceMs': 120.0,
            'detection': {'confidence': 0.9, 'bbox': [1, 2, 3, 4]},
            'prediction': {
              'label': 'Toyota - Avanza G',
              'brand': 'Toyota',
              'model': 'Avanza G',
              'suggestedEngineCapacityCc': 1500,
              'confidence': 0.96,
            },
            'topCandidates': [],
            'matchedCatalogs': [catalogAvanza],
          }),
          200,
        );
      }

      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles') {
        lastVehiclePostBody = jsonDecode(request.body) as Map<String, dynamic>;
        final hasCatalog = lastVehiclePostBody!.containsKey('catalogId');
        return http.Response(
          jsonEncode({
            'id': hasCatalog
                ? '44444444-4444-4444-8444-444444444444'
                : '55555555-5555-4555-8555-555555555555',
            'userId': '11111111-1111-4111-8111-111111111111',
            'catalogId': lastVehiclePostBody!['catalogId'],
            'licensePlate': lastVehiclePostBody!['licensePlate'],
            'vin': lastVehiclePostBody!['vin'],
            'brand': hasCatalog ? 'Toyota' : 'Honda',
            'model': hasCatalog ? 'Avanza' : 'Pending Verification',
            'year': lastVehiclePostBody!['year'],
            'engineCapacityCc': hasCatalog ? 1496 : null,
            'verificationStatus': hasCatalog ? 'VERIFIED' : 'PENDING_CATALOG',
            'currentOdometerKm': 1000.0,
            'healthScore': 100.0,
            'healthStatus': 'NORMAL',
          }),
          201,
        );
      }

      if (request.method == 'PATCH' && request.url.path.startsWith('/api/v1/vehicles/')) {
        lastVehiclePatchBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': '55555555-5555-4555-8555-555555555555',
            'userId': '11111111-1111-4111-8111-111111111111',
            'catalogId': lastVehiclePatchBody!['catalogId'],
            'licensePlate': lastVehiclePatchBody!['licensePlate'] ?? 'B 5555 VIN',
            'vin': 'MHRGK585000000099',
            'brand': 'Honda',
            'model': 'Brio',
            'year': 2024,
            'engineCapacityCc': 1199,
            'verificationStatus': 'VERIFIED',
            'currentOdometerKm': 1500.0,
            'healthScore': 100.0,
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
    await apiClient.setAccessToken('jwt-token', persist: false);
    final provider = VehiclesProvider(apiClient: apiClient);

    // 1. Fetch & cache catalogs
    final list1 = await provider.fetchVehicleCatalogs();
    final list2 = await provider.fetchVehicleCatalogs(); // cached
    expect(list1.length, equals(2));
    expect(list2.length, equals(2));
    expect(catalogFetchCount, equals(1));
    expect(provider.catalogBrands, equals(['Honda', 'Toyota']));

    // 2. Decode VIN - all 4 matchTypes
    final exact = await provider.decodeVin('mhk-a4da2j 00000001');
    expect(exact.matchType, equals(VinDecodeMatchType.exactCatalog));
    expect(exact.isExactCatalog, isTrue);
    expect(exact.catalog?.id, equals(catalogAvanza['id']));
    expect(exact.decodedYear, equals(2022));

    final external = await provider.decodeVin('1HGCM82633A004352');
    expect(external.matchType, equals(VinDecodeMatchType.externalApi));
    expect(external.source, equals(VinDecodeSource.nhtsaVpic));

    final partial = await provider.decodeVin('MHRGK585000000099');
    expect(partial.matchType, equals(VinDecodeMatchType.partialWmi));
    expect(partial.needsAdminCatalogMapping, isTrue);

    final unresolved = await provider.decodeVin('ZZZ12345678901234');
    expect(unresolved.matchType, equals(VinDecodeMatchType.unresolved));

    // 3. Identify parses matchedCatalogs
    final idRes = await provider.identifyVehicleFromPhoto(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'avanza.jpg',
    );
    expect(idRes.matchedCatalogs.length, equals(1));
    expect(idRes.matchedCatalogs.first.variant, equals('1.5 G MT'));

    // 4. createVehicleFromCatalog
    final v1 = await provider.createVehicleFromCatalog(
      catalogId: catalogAvanza['id'] as String,
      licensePlate: 'b 1111 cat',
      year: 2022,
      currentOdometerKm: 1000.0,
    );
    expect(lastVehiclePostBody?['catalogId'], equals(catalogAvanza['id']));
    expect(lastVehiclePostBody?.containsKey('brand'), isFalse);
    expect(v1.isVerifiedCatalog, isTrue);

    // 5. createVehicleFromVin (pending catalog)
    final v2 = await provider.createVehicleFromVin(
      vin: 'MHRGK585000000099',
      licensePlate: 'B 5555 VIN',
      year: 2024,
    );
    expect(lastVehiclePostBody?['vin'], equals('MHRGK585000000099'));
    expect(lastVehiclePostBody?.containsKey('catalogId'), isFalse);
    expect(v2.isPendingCatalog, isTrue);

    // 6. updateVehicle with catalogId
    final updatedV2 = await provider.updateVehicle(
      v2.id,
      catalogId: catalogBrio['id'] as String,
      currentOdometerKm: 1500.0,
    );
    expect(lastVehiclePatchBody?['catalogId'], equals(catalogBrio['id']));
    expect(updatedV2.isVerifiedCatalog, isTrue);

    apiClient.dispose();
  });
}
