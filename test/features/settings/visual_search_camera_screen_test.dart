import 'package:auto/features/settings/widgets/visual_search_camera_screen.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('VisualSearchCameraScreen handles unavailable camera, keeps Galeri clickable, and handles cancel/close cleanly',
      (tester) async {
    PickedVehiclePhoto? result;
    var galleryCallCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                result = await Navigator.of(context).push<PickedVehiclePhoto>(
                  MaterialPageRoute(
                    builder: (_) => VisualSearchCameraScreen(
                      availableCamerasLoader: () async =>
                          throw MissingPluginException('No camera in test'),
                      galleryPickerOverride: () async {
                        galleryCallCount += 1;
                        if (galleryCallCount == 1) {
                          return null; // User cancelled gallery picker
                        }
                        return PickedVehiclePhoto(
                          bytes: Uint8List.fromList([1, 2, 3]),
                          filename: 'gallery_car.jpg',
                          mimeType: 'image/jpeg',
                        );
                      },
                    ),
                  ),
                );
              },
              child: const Text('Buka Kamera'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Kamera'));
    await tester.pumpAndSettle();

    expect(find.text('Visual Search Mobil'), findsOneWidget);
    expect(find.textContaining('Kamera belum tersedia'), findsNothing);
    expect(find.textContaining('Mode kamera langsung belum tersedia'), findsOneWidget);
    expect(find.byKey(const Key('visual_search_gallery_button')), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);

    // 1. Cancel gallery picker -> stays inside Visual Search screen
    await tester.tap(find.byKey(const Key('visual_search_gallery_button')));
    await tester.pumpAndSettle();
    expect(find.text('Visual Search Mobil'), findsOneWidget);
    expect(result, isNull);

    // 2. Pick from gallery -> returns PickedVehiclePhoto and pops
    await tester.tap(find.byKey(const Key('visual_search_gallery_button')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.filename, equals('gallery_car.jpg'));
    expect(find.text('Buka Kamera'), findsOneWidget);
  });

  testWidgets('VisualSearchCameraScreen handles CameraException permission error gracefully',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VisualSearchCameraScreen(
          availableCamerasLoader: () async =>
              throw CameraException('CameraAccessDenied', 'Permission denied'),
          galleryPickerOverride: () async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Izin kamera belum diberikan'), findsOneWidget);
    expect(find.byKey(const Key('visual_search_gallery_button')), findsOneWidget);
  });
}
