import 'package:auto/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('AUTO app renders home dashboard smoke test', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('AUTO'), findsOneWidget);
    expect(find.text('Selamat datang di AUTO'), findsOneWidget);
    expect(find.text('Hubungkan mobil anda'), findsOneWidget);

    await tester.tap(find.text('Hubungkan mobil anda'));
    await tester.pumpAndSettle();

    expect(
      find.text('Login terlebih dahulu sebelum menghubungkan'),
      findsOneWidget,
    );
  });
}
