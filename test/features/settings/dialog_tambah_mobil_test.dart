import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/obd/obd_vin_parser.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/settings/widgets/dialog_tambah_mobil.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Valid 1x1 transparent PNG
final Uint8List _validPngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

const _avanza13 = {
  'id': '11111111-1111-4111-8111-111111111101',
  'brand': 'Toyota',
  'model': 'Avanza',
  'variant': '1.3 E MT',
  'engineCapacityCc': 1329,
  'fuelType': 'PETROL',
  'transmission': 'MT',
  'visionClassName': 'Toyota - Avanza G',
  'isActive': true,
};

const _avanza15 = {
  'id': '11111111-1111-4111-8111-111111111102',
  'brand': 'Toyota',
  'model': 'Avanza',
  'variant': '1.5 G CVT',
  'engineCapacityCc': 1496,
  'fuelType': 'PETROL',
  'transmission': 'CVT',
  'visionClassName': 'Toyota - Avanza G',
  'isActive': true,
};

const _brio12 = {
  'id': '22222222-2222-4222-8222-222222222201',
  'brand': 'Honda',
  'model': 'Brio',
  'variant': 'Satya 1.2 E CVT',
  'engineCapacityCc': 1199,
  'fuelType': 'PETROL',
  'transmission': 'CVT',
  'visionClassName': 'Honda - Brio',
  'isActive': true,
};

const _creta15 = {
  'id': '33333333-3333-4333-8333-333333333301',
  'brand': 'Hyundai',
  'model': 'Creta',
  'variant': 'Prime 1.5 IVT',
  'engineCapacityCc': 1497,
  'fuelType': 'PETROL',
  'transmission': 'CVT',
  'visionClassName': 'Hyundai - Creta',
  'isActive': true,
};

class _FakeConnectedObdProvider extends ObdConnectionProvider {
  _FakeConnectedObdProvider({required this.rawVinResponse})
      : super(tokenProvider: () => 'jwt-token');

  final String rawVinResponse;

  @override
  bool get isConnected => true;

  @override
  Future<String?> readVin() async =>
      ObdVinParser.parseMode0902Response(rawVinResponse);
}

Widget _wrapDialog({
  required ApiClient apiClient,
  VehicleImagePicker? picker,
  ObdConnectionProvider? obdProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<VehiclesProvider>(
        create: (_) => VehiclesProvider(apiClient: apiClient),
      ),
      ChangeNotifierProvider<ReminderProvider>(
        create: (_) => ReminderProvider(apiClient: apiClient),
      ),
      if (obdProvider != null)
        ChangeNotifierProvider<ObdConnectionProvider>.value(value: obdProvider),
    ],
    child: MaterialApp(
      home: DialogTambahMobil(imagePickerOverride: picker),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Katalog & Scan AI tab removes free-text brand/model/cc and submits catalogId',
      (tester) async {
    Map<String, dynamic>? capturedPostBody;

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicle-catalogs') {
        return http.Response(jsonEncode([_avanza13, _avanza15, _brio12]), 200);
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles') {
        capturedPostBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': '99999999-9999-4999-8999-999999999999',
            'userId': 'user-1',
            'catalogId': capturedPostBody!['catalogId'],
            'licensePlate': capturedPostBody!['licensePlate'],
            'brand': 'Honda',
            'model': 'Brio',
            'year': capturedPostBody!['year'],
            'engineCapacityCc': 1199,
            'verificationStatus': 'VERIFIED',
            'currentOdometerKm': 12000.0,
            'healthScore': 100.0,
            'healthStatus': 'NORMAL',
          }),
          201,
        );
      }
      return http.Response('{}', 200);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt-token', persist: false);

    // Works cleanly without ObdConnectionProvider mounted
    await tester.pumpWidget(_wrapDialog(apiClient: apiClient));
    await tester.pumpAndSettle();

    // Anti-human-error: NO free-text Merek / Model / Kapasitas inputs exist
    expect(find.text('Katalog & Scan AI'), findsOneWidget);
    expect(find.text('Kode VIN'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Merek'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'Model'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'Kapasitas (cc)'), findsNothing);

    // Stage 1: Pick brand Honda
    final brandDropdown = find.byType(DropdownButtonFormField<String>).first;
    await tester.ensureVisible(brandDropdown);
    await tester.tap(brandDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Honda').last);
    await tester.pumpAndSettle();

    // Stage 2: Type into Autocomplete for Brio variant and select from dropdown overlay
    final autocompleteInput = find.byKey(const Key('catalog_autocomplete_input'));
    await tester.ensureVisible(autocompleteInput);
    await tester.tap(autocompleteInput);
    await tester.enterText(autocompleteInput, 'Satya');
    await tester.pumpAndSettle();

    final optionFinder = find.byKey(Key('catalog_option_${_brio12['id']}'));
    expect(optionFinder, findsOneWidget);
    await tester.tap(optionFinder);
    await tester.pumpAndSettle();

    // Locked spec card shown & Autocomplete text completed automatically
    expect(find.text('Spesifikasi Terkunci (Katalog Resmi)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Honda Brio Satya 1.2 E CVT'), findsOneWidget);
    expect(find.text('Honda Brio Satya 1.2 E CVT'), findsNWidgets(2));

    // Enter plate & year
    await tester.enterText(find.byKey(const Key('catalog_plate_input')), 'B 1234 XYZ');
    await tester.enterText(find.byKey(const Key('catalog_year_input')), '2023');

    await tester.ensureVisible(find.text('Simpan Data'));
    await tester.tap(find.text('Simpan Data'));
    await tester.pumpAndSettle();

    expect(capturedPostBody, isNotNull);
    expect(capturedPostBody!['catalogId'], equals(_brio12['id']));
    expect(capturedPostBody!['licensePlate'], equals('B 1234 XYZ'));
    expect(capturedPostBody!['year'], equals(2023));
    expect(capturedPostBody!.containsKey('brand'), isFalse);
    expect(capturedPostBody!.containsKey('model'), isFalse);

    apiClient.dispose();
  });

  testWidgets('Scan AI MATCHED hides vehicle selection options and auto-selects catalog linked to AI Vision label',
      (tester) async {
    final completer = Completer<http.Response>();
    var identifyCount = 0;
    Map<String, dynamic>? capturedPostBody;

    final matchedResponseJson = jsonEncode({
      'recognized': true,
      'status': 'MATCHED',
      'reason': null,
      'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
      'inferenceMs': 240.0,
      'detection': {'confidence': 0.91, 'bbox': [10, 10, 300, 220]},
      'prediction': {
        'label': 'Toyota - Avanza G',
        'brand': 'Toyota',
        'model': 'Avanza G',
        'suggestedEngineCapacityCc': 1500,
        'confidence': 0.98,
      },
      'topCandidates': [],
      'matchedCatalogs': [_avanza13, _avanza15],
    });

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicle-catalogs') {
        return http.Response(jsonEncode([_avanza13, _avanza15]), 200);
      }
      if (request.url.path == '/api/v1/vehicles/identify') {
        identifyCount += 1;
        if (identifyCount == 1) {
          return completer.future;
        }
        return http.Response(matchedResponseJson, 200);
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles') {
        capturedPostBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': '99999999-9999-4999-8999-999999999998',
            'userId': 'user-1',
            'catalogId': capturedPostBody!['catalogId'],
            'licensePlate': capturedPostBody!['licensePlate'],
            'brand': 'Toyota',
            'model': 'Avanza',
            'year': capturedPostBody!['year'],
            'engineCapacityCc': 1496,
            'verificationStatus': 'VERIFIED',
            'currentOdometerKm': 0.0,
            'healthScore': 100.0,
            'healthStatus': 'NORMAL',
          }),
          201,
        );
      }
      return http.Response('{}', 200);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt-token', persist: false);

    await tester.pumpWidget(
      _wrapDialog(
        apiClient: apiClient,
        picker: (_) async => PickedVehiclePhoto(
          bytes: _validPngBytes,
          filename: 'avanza.png',
          mimeType: 'image/png',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scan Foto Mobil (Opsional)'), findsOneWidget);
    expect(find.text('Avanza G'), findsOneWidget);

    await tester.tap(find.text('Ambil Foto'));
    await tester.pump();
    expect(find.text('Mengidentifikasi kendaraan...'), findsOneWidget);

    completer.complete(http.Response(matchedResponseJson, 200));
    await tester.pumpAndSettle();

    // No manual vehicle or variant selection controls shown on MATCHED
    expect(find.textContaining('Pilih varian mesin'), findsNothing);
    expect(find.byKey(Key('ai_variant_${_avanza15['id']}')), findsNothing);
    expect(
      find.textContaining('Pilih dari Katalog Resmi', findRichText: true),
      findsNothing,
    );
    expect(find.text('Pilih Merek Kendaraan'), findsNothing);
    expect(find.byKey(const Key('catalog_autocomplete_input')), findsNothing);
    expect(find.text('Mobil belum ada di daftar? Gunakan Kode VIN'), findsNothing);

    // Automatically locked onto the closest AI Vision catalog variant (1496 cc vs 1500 cc suggestion)
    expect(find.text('Otomatis dari Katalog AI Vision'), findsOneWidget);
    expect(find.text('Toyota Avanza 1.5 G CVT'), findsOneWidget);

    // Retake ("Foto Ulang") restores catalog selector cleanly, then re-scan auto-locks again
    await tester.tap(find.text('Foto Ulang'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Pilih dari Katalog Resmi', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Pilih Merek Kendaraan'), findsOneWidget);
    expect(find.text('Otomatis dari Katalog AI Vision'), findsNothing);

    await tester.tap(find.text('Ambil Foto'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Pilih dari Katalog Resmi', findRichText: true),
      findsNothing,
    );
    expect(find.text('Toyota Avanza 1.5 G CVT'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('catalog_plate_input')), 'D 5678 ABC');
    await tester.enterText(find.byKey(const Key('catalog_year_input')), '2022');
    await tester.ensureVisible(find.text('Simpan Data'));
    await tester.tap(find.text('Simpan Data'));
    await tester.pumpAndSettle();

    expect(capturedPostBody?['catalogId'], equals(_avanza15['id']));
    apiClient.dispose();
  });

  testWidgets('Scan AI handles LOW_CONFIDENCE candidate chip to catalog filter, NO_VEHICLE_DETECTED, and UNSUPPORTED_VEHICLE shortcut to VIN',
      (tester) async {
    var identifyCall = 0;

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicle-catalogs') {
        return http.Response(jsonEncode([_avanza13, _avanza15, _brio12, _creta15]), 200);
      }
      if (request.url.path == '/api/v1/vehicles/identify') {
        identifyCall += 1;
        if (identifyCall == 1) {
          return http.Response(
            jsonEncode({
              'recognized': false,
              'status': 'NO_VEHICLE_DETECTED',
              'reason': 'non_car_dominant',
              'modelVersion': '3.0.0',
              'inferenceMs': 110.0,
              'detection': null,
              'prediction': null,
              'topCandidates': [],
              'matchedCatalogs': [],
            }),
            200,
          );
        }
        if (identifyCall == 2) {
          return http.Response(
            jsonEncode({
              'recognized': false,
              'status': 'LOW_CONFIDENCE',
              'reason': null,
              'modelVersion': '3.0.0',
              'inferenceMs': 280.0,
              'detection': {'confidence': 0.61, 'bbox': [10, 10, 200, 180]},
              'prediction': null,
              'topCandidates': [
                {
                  'label': 'Honda - Brio',
                  'brand': 'Honda',
                  'model': 'Brio',
                  'suggestedEngineCapacityCc': 1200,
                  'confidence': 0.68,
                },
              ],
              'matchedCatalogs': [_brio12],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'recognized': false,
            'status': 'UNSUPPORTED_VEHICLE',
            'reason': null,
            'modelVersion': '3.0.0',
            'inferenceMs': 210.0,
            'detection': {'confidence': 0.88, 'bbox': [10, 10, 300, 220]},
            'prediction': null,
            'topCandidates': [],
            'matchedCatalogs': [],
            'unsupportedConfidence': 0.92,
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
    await apiClient.setAccessToken('jwt-token', persist: false);

    await tester.pumpWidget(
      _wrapDialog(
        apiClient: apiClient,
        picker: (_) async => PickedVehiclePhoto(
          bytes: _validPngBytes,
          filename: 'photo.png',
          mimeType: 'image/png',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. NO_VEHICLE_DETECTED -> retake
    await tester.tap(find.text('Ambil Foto'));
    await tester.pumpAndSettle();
    expect(find.text('Mobil Tidak Terlihat di Foto'), findsOneWidget);
    expect(find.textContaining('orang atau motor'), findsOneWidget);

    await tester.tap(find.text('Foto Ulang'));
    await tester.pumpAndSettle();

    // 2. LOW_CONFIDENCE -> tap candidate chip -> locks Honda Brio variant from catalog (no free-text)
    await tester.tap(find.text('Pilih Galeri'));
    await tester.pumpAndSettle();
    expect(find.text('Keyakinan AI Rendah'), findsOneWidget);

    await tester.tap(find.text('Honda Brio (68%)'));
    await tester.pumpAndSettle();
    expect(find.text('Spesifikasi Terkunci (Katalog Resmi)'), findsOneWidget);
    expect(find.text('Honda Brio Satya 1.2 E CVT'), findsWidgets);

    await tester.tap(find.text('Foto Ulang'));
    await tester.pumpAndSettle();

    // 3. UNSUPPORTED_VEHICLE -> tap "Gunakan Kode VIN" -> switches to VIN tab
    await tester.tap(find.text('Ambil Foto'));
    await tester.pumpAndSettle();
    expect(find.text('Mobil Ini Belum Bisa Dikenali Otomatis'), findsOneWidget);
    expect(find.textContaining('Other - Non Target'), findsNothing);

    await tester.tap(find.text('Gunakan Kode VIN').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vin_input_field')), findsOneWidget);

    apiClient.dispose();
  });

  testWidgets('Kode VIN tab supports OBD Mode 09 02 auto-read, decode-vin, and save guard for EXACT_CATALOG & PARTIAL_WMI',
      (tester) async {
    Map<String, dynamic>? capturedPostBody;

    final mockHttp = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/vehicle-catalogs') {
        return http.Response(jsonEncode([_avanza15]), 200);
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
              'catalog': _avanza15,
            }),
            200,
          );
        }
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
            'catalog': null,
          }),
          200,
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/vehicles') {
        capturedPostBody = jsonDecode(request.body) as Map<String, dynamic>;
        final hasCatalog = capturedPostBody!.containsKey('catalogId');
        return http.Response(
          jsonEncode({
            'id': '77777777-7777-4777-8777-777777777777',
            'userId': 'user-1',
            'catalogId': capturedPostBody!['catalogId'],
            'licensePlate': capturedPostBody!['licensePlate'],
            'vin': capturedPostBody!['vin'],
            'brand': hasCatalog ? 'Toyota' : 'Honda',
            'model': hasCatalog ? 'Avanza' : 'Pending Verification',
            'year': capturedPostBody!['year'],
            'engineCapacityCc': hasCatalog ? 1496 : null,
            'verificationStatus': hasCatalog ? 'VERIFIED' : 'PENDING_CATALOG',
            'currentOdometerKm': 0.0,
            'healthScore': 100.0,
            'healthStatus': 'NORMAL',
          }),
          201,
        );
      }
      return http.Response('{}', 200);
    });

    final apiClient = ApiClient(
      httpClient: mockHttp,
      baseUrlProvider: () => 'http://localhost:3000',
    );
    await apiClient.setAccessToken('jwt-token', persist: false);

    final obdProvider = _FakeConnectedObdProvider(
      rawVinResponse:
          '014\r0: 49 02 01 4D 48 4B\r1: 41 34 44 41 32 4A 30\r2: 30 30 30 30 30 30 31\r\r>',
    );

    await tester.pumpWidget(
      _wrapDialog(apiClient: apiClient, obdProvider: obdProvider),
    );
    await tester.pumpAndSettle();

    // Switch to Tab "Kode VIN"
    await tester.tap(find.text('Kode VIN'));
    await tester.pumpAndSettle();

    // Save button disabled before VIN decode
    final saveButtonBefore = tester.widget<ElevatedButton>(
      find.byKey(const Key('vin_save_button')),
    );
    expect(saveButtonBefore.onPressed, isNull);

    // Tap "Baca dari OBD-II (09 02)" -> auto reads MHKA4DA2J00000001 and auto decodes EXACT_CATALOG
    await tester.tap(find.byKey(const Key('read_obd_vin_button')));
    await tester.pumpAndSettle();

    expect(find.text('Cocok Katalog Resmi'), findsOneWidget);
    expect(find.text('Tahun Produksi (VIN): 2022'), findsOneWidget);
    // Auto-filled year controller == 2022
    final yearField = tester.widget<TextFormField>(
      find.byKey(const Key('vin_year_input')),
    );
    expect(yearField.controller?.text, equals('2022'));

    // Edit VIN -> save button immediately locks again until re-decoded
    await tester.enterText(
      find.byKey(const Key('vin_input_field')),
      'MHRGK585000000099',
    );
    await tester.pumpAndSettle();
    final saveButtonAfterEdit = tester.widget<ElevatedButton>(
      find.byKey(const Key('vin_save_button')),
    );
    expect(saveButtonAfterEdit.onPressed, isNull);

    // Click "Cek VIN" -> PARTIAL_WMI pending admin verification
    await tester.tap(find.byKey(const Key('decode_vin_button')));
    await tester.pumpAndSettle();
    expect(find.text('Menunggu Verifikasi Katalog Admin'), findsOneWidget);
    expect(find.text('Tahun Produksi (VIN): 2024'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('vin_plate_input')), 'B 8888 PENDING');
    await tester.ensureVisible(find.byKey(const Key('vin_save_button')));
    await tester.tap(find.byKey(const Key('vin_save_button')));
    await tester.pumpAndSettle();

    expect(capturedPostBody, isNotNull);
    expect(capturedPostBody!['vin'], equals('MHRGK585000000099'));
    expect(capturedPostBody!['year'], equals(2024));
    expect(capturedPostBody!.containsKey('catalogId'), isFalse);

    obdProvider.dispose();
    apiClient.dispose();
  });
}
