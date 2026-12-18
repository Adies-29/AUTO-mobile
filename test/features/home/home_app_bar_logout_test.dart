import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/network/token_storage.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/home/widgets/home_app_bar.dart';
import 'package:auto/services/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart' show User, UserCredential;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends ChangeNotifier implements AuthService {
  int signOutCalls = 0;

  @override
  User? get currentUser => null;

  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();

  @override
  Future<UserCredential?> signInWithGoogle() async => null;

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('DashboardTopBar displays Keluar Akun & Keluar dari Semua Perangkat and invokes /auth/logout-all', (tester) async {
    var logoutAllCalls = 0;
    var obdCleanupCalled = false;

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'accessToken': 'jwt-ui-1',
            'refreshToken': 'rt-ui-1',
            'user': {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Driver UI',
              'email': 'driver@auto.local',
              'role': 'DRIVER',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/auth/logout-all') {
        logoutAllCalls += 1;
        return http.Response(
          jsonEncode({'loggedOut': true, 'revokedCount': 2}),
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
    final authProvider = AuthProvider(
      apiClient: apiClient,
      onLogoutCleanup: () async {
        obdCleanupCalled = true;
      },
    );
    final fakeAuthService = _FakeAuthService();
    final obdProvider = ObdConnectionProvider();
    final vehiclesProvider = VehiclesProvider(apiClient: apiClient);

    await authProvider.login('driver@auto.local', 'Driver123!');
    expect(authProvider.isLoggedIn, isTrue);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthService>.value(value: fakeAuthService),
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          ChangeNotifierProvider<ObdConnectionProvider>.value(value: obdProvider),
          ChangeNotifierProvider<VehiclesProvider>.value(value: vehiclesProvider),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DashboardTopBar(),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.account_circle));
    await tester.pumpAndSettle();

    expect(find.text('Keluar Akun'), findsOneWidget);
    expect(find.text('Keluar dari Semua Perangkat'), findsOneWidget);

    await tester.tap(find.text('Keluar dari Semua Perangkat'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari Semua Perangkat?'), findsOneWidget);
    await tester.tap(find.text('Keluar Semua'));
    await tester.pumpAndSettle();

    expect(logoutAllCalls, equals(1));
    expect(obdCleanupCalled, isTrue);
    expect(fakeAuthService.signOutCalls, equals(1));
    expect(authProvider.isLoggedIn, isFalse);
    expect(
      find.text('Berhasil keluar dari semua perangkat (2 sesi dihentikan)'),
      findsOneWidget,
    );

    obdProvider.dispose();
    vehiclesProvider.dispose();
    authProvider.dispose();
    apiClient.dispose();
  });
}
