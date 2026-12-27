import 'package:auto/features/home/widgets/dialog_cara_menghubungkan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows one Wi-Fi connection guide without Bluetooth options', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DialogCaraMenghubungkan()));

    expect(find.textContaining('Bluetooth'), findsNothing);
    expect(find.text('Wi-Fi'), findsNothing);
    expect(find.text('Langkah 1'), findsOneWidget);
    expect(find.text('Langkah 5'), findsOneWidget);

    await tester.tap(find.text('Sambungkan ponsel ke Wi-Fi OBD'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Buka pengaturan Wi-Fi ponsel, pilih jaringan milik adaptor OBD, lalu sambungkan.',
      ),
      findsOneWidget,
    );
  });
}
