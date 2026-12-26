import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/features/shared/widgets/pilihan_koneksi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('moves the adapter form above the keyboard and back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final auth = AuthProvider();
    final obd = ObdConnectionProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: obd),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const PilihanKoneksiSheet(),
                ),
                child: const Text('Buka koneksi'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka koneksi'));
    await tester.pumpAndSettle();

    final ipField = find.byType(TextField).first;
    final initialIpTop = tester.getTopLeft(ipField).dy;
    await tester.tap(ipField);
    await tester.enterText(ipField, '192.168.1.25');
    expect(tester.widget<TextField>(ipField).focusNode!.hasFocus, isTrue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(ipField).controller!.text, '192.168.1.25');
    expect(find.text('Pengaturan Wi-Fi'), findsOneWidget);
    expect(find.byKey(const ValueKey('obd-input-preview')), findsNothing);
    expect(tester.getRect(ipField).bottom, lessThanOrEqualTo(550));
    expect(
      tester.getRect(find.byType(TextField).last).bottom,
      lessThanOrEqualTo(550),
    );

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(ipField).dy, closeTo(initialIpTop, 1));

    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();
    obd.dispose();
  });
}
