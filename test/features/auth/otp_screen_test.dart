import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/network/token_storage.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/auth/screens/otp_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _email = 'baru@auto.local';

Future<void> _openOtpScreen(
  WidgetTester tester,
  AuthProvider authProvider,
  VehiclesProvider vehiclesProvider,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
        ChangeNotifierProvider<VehiclesProvider>.value(value: vehiclesProvider),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OtpScreen(email: _email),
                    ),
                  );
                },
                child: const Text('Buka OTP'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka OTP'));
  await tester.pumpAndSettle();
}

Future<void> _closeOtpScreen(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('kode 6 digit mengirim verify-email lalu menutup layar', (
    tester,
  ) async {
    final verifyBodies = <Map<String, dynamic>>[];
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/verify-email') {
        verifyBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-otp',
            'user': {
              'id': 'u-1',
              'name': 'Driver Baru',
              'email': _email,
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: InMemoryTokenStorage(),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final authProvider = AuthProvider(apiClient: apiClient);
    final vehiclesProvider = VehiclesProvider(apiClient: apiClient);

    await _openOtpScreen(tester, authProvider, vehiclesProvider);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();

    expect(verifyBodies, [
      {'email': _email, 'code': '123456'},
    ]);
    expect(authProvider.isLoggedIn, isTrue);
    expect(find.byType(OtpScreen), findsNothing);
  });

  testWidgets('kode salah menampilkan pesan server dan mengosongkan digit', (
    tester,
  ) async {
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/verify-email') {
        return http.Response(
          jsonEncode({'message': 'Kode OTP salah', 'statusCode': 400}),
          400,
        );
      }
      return http.Response('[]', 200);
    });
    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: InMemoryTokenStorage(),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final authProvider = AuthProvider(apiClient: apiClient);
    final vehiclesProvider = VehiclesProvider(apiClient: apiClient);

    await _openOtpScreen(tester, authProvider, vehiclesProvider);

    await tester.enterText(find.byType(TextField), '111111');
    await tester.pumpAndSettle();

    expect(find.text('Kode OTP salah'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    expect(find.byType(OtpScreen), findsOneWidget);

    await _closeOtpScreen(tester);
  });

  testWidgets('kirim ulang menunggu hitung mundur lalu memanggil resend-otp', (
    tester,
  ) async {
    var resendCalls = 0;
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/resend-otp') {
        resendCalls += 1;
        return http.Response(
          jsonEncode({
            'email': _email,
            'message': 'Kode OTP baru telah dikirim ke email',
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    final apiClient = ApiClient(
      httpClient: mockHttp,
      tokenStorage: InMemoryTokenStorage(),
      baseUrlProvider: () => 'http://localhost:3000',
    );
    final authProvider = AuthProvider(apiClient: apiClient);
    final vehiclesProvider = VehiclesProvider(apiClient: apiClient);

    await _openOtpScreen(tester, authProvider, vehiclesProvider);

    final resendFinder = find.ancestor(
      of: find.textContaining('Tidak menerima kode?'),
      matching: find.byType(TextButton),
    );
    expect(find.textContaining('Kirim ulang dalam 1:00'), findsOneWidget);
    expect(tester.widget<TextButton>(resendFinder).onPressed, isNull);

    for (var i = 0; i < 59; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.textContaining('Kirim ulang dalam 0:01'), findsOneWidget);
    expect(tester.widget<TextButton>(resendFinder).onPressed, isNull);

    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Kirim ulang dalam'), findsNothing);
    expect(tester.widget<TextButton>(resendFinder).onPressed, isNotNull);

    await tester.tap(resendFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(resendCalls, 1);
    expect(find.textContaining('Kirim ulang dalam 1:00'), findsOneWidget);

    // Biarkan SnackBar tertutup dan hitung mundur berjalan, lalu tutup layar
    // agar timer periodiknya dibatalkan sebelum test selesai.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 500));
    await _closeOtpScreen(tester);
  });
}
