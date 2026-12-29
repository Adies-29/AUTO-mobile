import 'dart:convert';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/network/token_storage.dart';
import 'package:auto/core/providers/ai_chat_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  AiChatProvider makeProvider(
    Future<http.Response> Function(http.Request request) handler,
  ) {
    return AiChatProvider(
      apiClient: ApiClient(
        httpClient: MockClient(handler),
        tokenStorage: InMemoryTokenStorage(),
        baseUrlProvider: () => 'http://localhost:3000',
      ),
    );
  }

  test('saveHistory keeps last 10 messages per user and context; loadHistory restores them', () async {
    final provider = makeProvider((_) async => http.Response('{}', 200));
    final messages = List.generate(
      12,
      (i) => ChatHistoryMessage(
        role: i.isEven ? 'user' : 'assistant',
        content: 'pesan $i',
      ),
    );

    await provider.saveHistory('user-1', 'umum', messages);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AiChatProvider.historyKey('user-1', 'umum'));
    expect(raw, isNotNull);
    final stored = jsonDecode(raw!) as List;
    expect(stored.length, equals(10));
    expect(stored.first['content'], equals('pesan 2'));
    expect(stored.last['content'], equals('pesan 11'));

    final loaded = await provider.loadHistory('user-1', 'umum');
    expect(loaded.map((m) => m.content), equals(List.generate(10, (i) => 'pesan ${i + 2}')));
    expect(await provider.loadHistory('user-2', 'umum'), isEmpty);
    expect(await provider.loadHistory(null, 'umum'), isEmpty);
    await provider.saveHistory(null, 'umum', messages);
  });

  test('loadHistory safely handles corrupt JSON and partial history', () async {
    SharedPreferences.setMockInitialValues({
      AiChatProvider.historyKey('user-1', 'umum'): '{not-json',
      AiChatProvider.historyKey('user-1', 'dtc'): jsonEncode([
        {'role': 'assistant', 'content': 'awal'},
        {'role': 'user', 'content': 'q1'},
        {'role': 'assistant', 'content': 'a1'},
        {'role': 'user', 'content': 'belum dijawab'},
        {'role': 'tool', 'content': 'x'},
        {'role': 'user', 'content': ''},
        {'role': 'assistant', 'content': 'x' * 2001},
      ]),
    });
    final provider = makeProvider((_) async => http.Response('{}', 200));

    expect(await provider.loadHistory('user-1', 'umum'), isEmpty);
    final loaded = await provider.loadHistory('user-1', 'dtc');
    expect(
      loaded.map((m) => '${m.role}:${m.content}'),
      equals(['user:q1', 'assistant:a1']),
    );
  });

  test('sendMessage posts history without current question and without dtcCode', () async {
    http.Request? captured;
    final provider = makeProvider((request) async {
      captured = request;
      return http.Response(jsonEncode({'reply': ' 43 liter ', 'sources': []}), 200);
    });
    final history = [
      const ChatHistoryMessage(role: 'user', content: 'Berapa kapasitas tangki?'),
      const ChatHistoryMessage(role: 'assistant', content: '43 liter.'),
    ];

    final reply = await provider.sendMessage(
      question: ' Kalau harganya? ',
      history: history,
      vehicleId: 'vehicle-1',
    );

    expect(reply, equals('43 liter'));
    expect(captured, isNotNull);
    expect(captured!.url.path, equals('/api/v1/chat'));
    final body = jsonDecode(captured!.body) as Map<String, dynamic>;
    expect(body['question'], equals('Kalau harganya?'));
    expect(body['vehicleId'], equals('vehicle-1'));
    expect(body['history'], equals([
      {'role': 'user', 'content': 'Berapa kapasitas tangki?'},
      {'role': 'assistant', 'content': '43 liter.'},
    ]));
    expect(body.containsKey('dtcCode'), isFalse);
  });

  test('sendMessage rejects invalid chatbot response', () async {
    final provider = makeProvider(
      (_) async => http.Response(jsonEncode({'sources': []}), 200),
    );

    await expectLater(
      () => provider.sendMessage(question: 'cek', history: const []),
      throwsA(isA<ApiException>()),
    );
  });
}
