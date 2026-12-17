import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:auto/core/network/api_client.dart';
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

Widget _wrapDialog({
  required ApiClient apiClient,
  required VehicleImagePicker picker,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<VehiclesProvider>(
        create: (_) => VehiclesProvider(apiClient: apiClient),
      ),
      ChangeNotifierProvider<ReminderProvider>(
        create: (_) => ReminderProvider(apiClient: apiClient),
      ),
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

  testWidgets('Foto Mobil tab handles Initial, Analyzing, MATCHED, and editable auto-fill to Isi Manual',
      (tester) async {
    final completer = Completer<http.Response>();

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/vehicles/identify') {
        return completer.future;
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

    // Switch to Tab Foto Mobil
    await tester.tap(find.text('Foto Mobil'));
    await tester.pumpAndSettle();

    // State 1: Initial
    expect(
      find.text(
        'Arahkan kamera dari sudut serong depan (3/4) agar seluruh bodi terlihat jelas',
      ),
      findsOneWidget,
    );
    expect(find.text('Avanza G'), findsOneWidget);
    expect(find.text('Ambil Foto (Kamera)'), findsOneWidget);
    expect(find.text('Pilih dari Galeri'), findsOneWidget);

    // State 2: Analyzing
    await tester.tap(find.text('Ambil Foto (Kamera)'));
    await tester.pump();
    expect(find.text('Mengidentifikasi kendaraan...'), findsOneWidget);

    // Complete with State 3: MATCHED
    completer.complete(
      http.Response(
        jsonEncode({
          'recognized': true,
          'status': 'MATCHED',
          'reason': null,
          'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
          'inferenceMs': 310.0,
          'detection': {'confidence': 0.88, 'bbox': [10, 10, 300, 220]},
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kendaraan Teridentifikasi'), findsOneWidget);
    expect(find.text('99%'), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('Avanza G'), findsOneWidget);
    expect(find.text('1500 cc'), findsOneWidget);

    // Apply auto-fill and switch to Tab Isi Manual
    await tester.tap(find.text('Gunakan Hasil & Lengkapi Data'));
    await tester.pumpAndSettle();

    expect(find.text('Data diisi dari foto: Toyota Avanza G (99%)'), findsOneWidget);
    final controllers = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .map((field) => field.controller?.text)
        .toList();
    expect(controllers, containsAll(<String>['Toyota', 'Avanza G', '1500']));

    // Verify fields remain editable
    final modelField = find.widgetWithText(TextFormField, 'Avanza G');
    await tester.enterText(modelField, 'Avanza Veloz');
    final updatedControllers = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .map((field) => field.controller?.text)
        .toList();
    expect(updatedControllers, contains('Avanza Veloz'));

    apiClient.dispose();
  });

  testWidgets('Foto Mobil tab handles UNSUPPORTED_VEHICLE without candidate options and switches to manual',
      (tester) async {
    final mockHttp = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'recognized': false,
          'status': 'UNSUPPORTED_VEHICLE',
          'reason': null,
          'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
          'inferenceMs': 250.0,
          'detection': {'confidence': 0.84, 'bbox': [10, 10, 300, 220]},
          'prediction': null,
          'topCandidates': [],
          'unsupportedConfidence': 0.91,
        }),
        200,
      );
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
          filename: 'fortuner.png',
          mimeType: 'image/png',
        ),
      ),
    );

    await tester.tap(find.text('Foto Mobil'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pilih dari Galeri'));
    await tester.pumpAndSettle();

    expect(find.text('Model Mobil Belum Didukung AI'), findsOneWidget);
    expect(find.textContaining('Other - Non Target'), findsNothing);
    expect(find.text('Isi Data Manual'), findsOneWidget);

    await tester.tap(find.text('Isi Data Manual'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Data'), findsOneWidget);

    apiClient.dispose();
  });

  testWidgets('Foto Mobil tab handles LOW_CONFIDENCE candidate chip selection and NO_VEHICLE_DETECTED retake',
      (tester) async {
    var call = 0;
    final mockHttp = MockClient((request) async {
      call += 1;
      if (call == 1) {
        return http.Response(
          jsonEncode({
            'recognized': false,
            'status': 'NO_VEHICLE_DETECTED',
            'reason': 'non_car_dominant',
            'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
            'inferenceMs': 110.0,
            'detection': null,
            'prediction': null,
            'topCandidates': [],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'recognized': false,
          'status': 'LOW_CONFIDENCE',
          'reason': null,
          'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
          'inferenceMs': 290.0,
          'detection': {'confidence': 0.55, 'bbox': [20, 20, 250, 200]},
          'prediction': null,
          'topCandidates': [
            {
              'label': 'Honda - Brio',
              'brand': 'Honda',
              'model': 'Brio',
              'suggestedEngineCapacityCc': 1200,
              'confidence': 0.68,
            },
            {
              'label': 'Hyundai - Creta',
              'brand': 'Hyundai',
              'model': 'Creta',
              'suggestedEngineCapacityCc': 1500,
              'confidence': 0.21,
            },
          ],
        }),
        200,
      );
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
          filename: 'brio.png',
          mimeType: 'image/png',
        ),
      ),
    );

    await tester.tap(find.text('Foto Mobil'));
    await tester.pumpAndSettle();

    // First run -> NO_VEHICLE_DETECTED
    await tester.tap(find.text('Ambil Foto (Kamera)'));
    await tester.pumpAndSettle();

    expect(find.text('Kendaraan Tidak Terdeteksi'), findsOneWidget);
    expect(find.textContaining('orang/motor'), findsOneWidget);

    // Retake resets back to State 1
    await tester.tap(find.text('Foto Ulang'));
    await tester.pumpAndSettle();
    expect(find.text('Ambil Foto (Kamera)'), findsOneWidget);

    // Second run -> LOW_CONFIDENCE
    await tester.tap(find.text('Pilih dari Galeri'));
    await tester.pumpAndSettle();

    expect(find.text('Keyakinan AI Rendah (< 80%)'), findsOneWidget);
    expect(find.text('Honda - Brio'), findsOneWidget);
    expect(find.text('Hyundai - Creta'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Isi Manual'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Foto Ulang'), findsOneWidget);

    await tester.ensureVisible(find.text('Honda - Brio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Honda - Brio'));
    await tester.pumpAndSettle();

    expect(find.text('Data diisi dari foto: Honda Brio (68%)'), findsOneWidget);
    final controllers = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .map((field) => field.controller?.text)
        .toList();
    expect(controllers, containsAll(<String>['Honda', 'Brio', '1200']));

    apiClient.dispose();
  });

  testWidgets('Foto Mobil tab hides candidate chips when LOW_CONFIDENCE returns empty topCandidates (dead-zone)',
      (tester) async {
    final mockHttp = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'recognized': false,
          'status': 'LOW_CONFIDENCE',
          'reason': 'ambiguous_or_unsupported',
          'modelVersion': '3.0.0-convnext_tiny-onnx-6cls-tta',
          'inferenceMs': 210.0,
          'detection': {'confidence': 0.72, 'bbox': [10, 10, 300, 220]},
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
    await apiClient.setAccessToken('jwt-token', persist: false);

    await tester.pumpWidget(
      _wrapDialog(
        apiClient: apiClient,
        picker: (_) async => PickedVehiclePhoto(
          bytes: _validPngBytes,
          filename: 'ambiguous.png',
          mimeType: 'image/png',
        ),
      ),
    );

    await tester.tap(find.text('Foto Mobil'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ambil Foto (Kamera)'));
    await tester.pumpAndSettle();

    expect(find.text('Jenis Mobil Belum Dipastikan'), findsOneWidget);
    expect(
      find.text(
        'Jenis mobil belum dapat dikenali secara pasti. Mungkin belum termasuk 5 model pendukung atau sudut foto kurang jelas.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Saran kapasitas:'), findsNothing);
    expect(find.widgetWithText(ElevatedButton, 'Foto Ulang'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Isi Manual'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Isi Manual'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Data'), findsOneWidget);

    apiClient.dispose();
  });
}
