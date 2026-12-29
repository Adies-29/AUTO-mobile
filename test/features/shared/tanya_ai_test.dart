import 'dart:async';
import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/network/token_storage.dart';
import 'package:auto/core/providers/ai_chat_provider.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/diagnostic/screens/models/dtc_model.dart';
import 'package:auto/features/shared/widgets/ai%20companion/auri_controller.dart';
import 'package:auto/features/shared/widgets/tanya_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userId = '11111111-1111-4111-8111-111111111111';
const _vehicleId = '22222222-2222-4222-8222-222222222222';
const _email = 'driver@auto.local';
const _password = 'Driver123!';

Future<http.Response> Function(http.Request) _defaultHandler() {
  return (request) async {
    if (request.method == 'POST' && request.url.path == '/api/v1/auth/login') {
      return http.Response(
        jsonEncode({
          'accessToken': 'jwt-access',
          'refreshToken': 'jwt-refresh',
          'user': {
            'id': _userId,
            'name': 'Driver',
            'email': _email,
            'role': 'DRIVER',
            'roles': ['driver'],
            'permissions': <String>[],
            'isActive': true,
          },
        }),
        200,
      );
    }
    if (request.method == 'GET' && request.url.path == '/api/v1/vehicles') {
      return http.Response(
        jsonEncode([
          {
            'id': _vehicleId,
            'userId': _userId,
            'licensePlate': 'B 1234 OBD',
            'brand': 'Toyota',
            'model': 'Avanza',
            'year': 2023,
            'healthScore': 100,
            'healthStatus': 'NORMAL',
          },
        ]),
        200,
      );
    }
    return http.Response('Not found', 404);
  };
}

class _TestHarness {
  _TestHarness({
    required this.apiClient,
    required this.auth,
    required this.chat,
    required this.vehicles,
    required this.auri,
  });

  final ApiClient apiClient;
  final AuthProvider auth;
  final AiChatProvider chat;
  final VehiclesProvider vehicles;
  final AuriController auri;
}

Future<_TestHarness> _createHarness(
  Future<http.Response> Function(http.Request request) handler,
) async {
  final apiClient = ApiClient(
    httpClient: MockClient(handler),
    tokenStorage: InMemoryTokenStorage(),
    baseUrlProvider: () => 'http://localhost:3000',
  );
  final auth = AuthProvider(apiClient: apiClient);
  await auth.login(_email, _password);
  final chat = AiChatProvider(apiClient: apiClient);
  final vehicles = VehiclesProvider(apiClient: apiClient);
  await vehicles.fetchVehicles();
  final auri = AuriController(sleepAfter: null);
  return _TestHarness(
    apiClient: apiClient,
    auth: auth,
    chat: chat,
    vehicles: vehicles,
    auri: auri,
  );
}

Widget _wrap(_TestHarness harness, Widget screen) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: harness.auth),
      ChangeNotifierProvider<AiChatProvider>.value(value: harness.chat),
      ChangeNotifierProvider<VehiclesProvider>.value(value: harness.vehicles),
      ChangeNotifierProvider<AuriController>.value(value: harness.auri),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child ?? const SizedBox.shrink(),
      ),
      home: screen,
    ),
  );
}

Future<void> _tearDownHarness(
  WidgetTester tester,
  _TestHarness harness,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  harness.auth.dispose();
  harness.chat.dispose();
  harness.vehicles.dispose();
  harness.auri.dispose();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows saved local history when screen opens and hides greeting', (tester) async {
    SharedPreferences.setMockInitialValues({
      AiChatProvider.historyKey(_userId, 'umum'): jsonEncode([
        {'role': 'user', 'content': 'Berapa kapasitas tangki?'},
        {'role': 'assistant', 'content': '43 liter.'},
      ]),
    });
    final harness = await _createHarness(_defaultHandler());

    await tester.pumpWidget(_wrap(harness, const TanyaAiScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Berapa kapasitas tangki?'), findsOneWidget);
    expect(find.text('43 liter.'), findsOneWidget);
    expect(find.text(AuriController.greeting), findsNothing);

    await _tearDownHarness(tester, harness);
  });

  testWidgets('shows greeting when history is empty', (tester) async {
    final harness = await _createHarness(_defaultHandler());

    await tester.pumpWidget(_wrap(harness, const TanyaAiScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(AuriController.greeting), findsOneWidget);

    await _tearDownHarness(tester, harness);
  });

  testWidgets('disables send while waiting, sends vehicleId without dtcCode, and saves history', (
    tester,
  ) async {
    final chatCompleter = Completer<http.Response>();
    Map<String, dynamic>? capturedBody;
    final handler = _defaultHandler();
    Future<http.Response> wrapped(http.Request request) async {
      if (request.method == 'POST' && request.url.path == '/api/v1/chat') {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return chatCompleter.future;
      }
      return handler(request);
    }

    final harness = await _createHarness(wrapped);
    final dtc = DtcModel(
      code: 'P0102',
      title: 'Mass Air Flow Circuit Low',
      description: 'MAF rendah',
      status: 'AKTIF',
    );

    await tester.pumpWidget(_wrap(harness, TanyaAiScreen(dtcContext: dtc)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('P0102'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('tanya-ai-input')), 'Berapa kapasitas tangki?');
    await tester.tap(find.byKey(const ValueKey('tanya-ai-send')));
    await tester.pump();

    expect(find.text('Mencari jawaban...'), findsOneWidget);
    expect(
      tester.widget<GestureDetector>(find.byKey(const ValueKey('tanya-ai-send'))).onTap,
      isNull,
    );
    expect(capturedBody?['question'], equals('Berapa kapasitas tangki?'));
    expect(capturedBody?['vehicleId'], equals(_vehicleId));
    expect(capturedBody?['history'], equals(<dynamic>[]));
    expect(capturedBody?.containsKey('dtcCode'), isFalse);

    chatCompleter.complete(
      http.Response(jsonEncode({'reply': '43 liter.', 'sources': []}), 200),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('43 liter.'), findsOneWidget);
    expect(
      tester.widget<GestureDetector>(find.byKey(const ValueKey('tanya-ai-send'))).onTap,
      isNotNull,
    );
    final prefs = await SharedPreferences.getInstance();
    final stored = jsonDecode(
      prefs.getString(AiChatProvider.historyKey(_userId, 'umum'))!,
    ) as List;
    expect(stored, equals([
      {'role': 'user', 'content': 'Berapa kapasitas tangki?'},
      {'role': 'assistant', 'content': '43 liter.'},
    ]));

    await _tearDownHarness(tester, harness);
  });

  testWidgets('shows error bubble with retry and does not save failed turn', (tester) async {
    var chatCalls = 0;
    final chatBodies = <Map<String, dynamic>>[];
    final handler = _defaultHandler();
    Future<http.Response> wrapped(http.Request request) async {
      if (request.method == 'POST' && request.url.path == '/api/v1/chat') {
        chatCalls++;
        chatBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        if (chatCalls == 1) {
          return http.Response(
            jsonEncode({'message': 'Layanan chatbot sedang tidak tersedia'}),
            503,
          );
        }
        return http.Response(jsonEncode({'reply': 'CVT adalah transmisi otomatis.', 'sources': []}), 200);
      }
      return handler(request);
    }

    final harness = await _createHarness(wrapped);
    await tester.pumpWidget(_wrap(harness, const TanyaAiScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.byKey(const ValueKey('tanya-ai-input')), 'Apa itu CVT?');
    await tester.tap(find.byKey(const ValueKey('tanya-ai-send')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Layanan chatbot sedang tidak tersedia'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AiChatProvider.historyKey(_userId, 'umum')), isNull);

    await tester.tap(find.byKey(const ValueKey('tanya-ai-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(chatCalls, equals(2));
    expect(chatBodies.last['history'], equals(<dynamic>[]));
    expect(find.text('CVT adalah transmisi otomatis.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsNothing);
    final stored = jsonDecode(
      prefs.getString(AiChatProvider.historyKey(_userId, 'umum'))!,
    ) as List;
    expect(stored, equals([
      {'role': 'user', 'content': 'Apa itu CVT?'},
      {'role': 'assistant', 'content': 'CVT adalah transmisi otomatis.'},
    ]));

    await _tearDownHarness(tester, harness);
  });
}
