import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';

class ChatHistoryMessage {
  const ChatHistoryMessage({required this.role, required this.content});

  final String role;
  final String content;

  bool get isUser => role == 'user';

  Map<String, dynamic> toJson() => {'role': role, 'content': content};

  static ChatHistoryMessage? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final role = raw['role'];
    final content = raw['content'];
    if (role != 'user' && role != 'assistant') return null;
    if (content is! String || content.isEmpty || content.length > 2000) {
      return null;
    }
    return ChatHistoryMessage(role: role as String, content: content);
  }
}

class AiChatProvider extends ChangeNotifier {
  AiChatProvider({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  static const int maxHistoryMessages = 10;
  static const Duration _requestTimeout = Duration(seconds: 65);

  final ApiClient _apiClient;

  static String historyKey(String userId, String contextKey) =>
      'chat_history_v1_${userId}_$contextKey';

  Future<List<ChatHistoryMessage>> loadHistory(
    String? userId,
    String contextKey,
  ) async {
    if (userId == null || userId.trim().isEmpty) return const [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(historyKey(userId.trim(), contextKey));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final parsed = decoded
          .map(ChatHistoryMessage.tryParse)
          .whereType<ChatHistoryMessage>()
          .toList(growable: false);
      return _sanitizeHistory(parsed);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveHistory(
    String? userId,
    String contextKey,
    List<ChatHistoryMessage> messages,
  ) async {
    if (userId == null || userId.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final sanitized = _sanitizeHistory(messages);
      await prefs.setString(
        historyKey(userId.trim(), contextKey),
        jsonEncode(sanitized.map((message) => message.toJson()).toList()),
      );
    } catch (_) {
      // Chat tetap berjalan walau penyimpanan lokal gagal.
    }
  }

  Future<String> sendMessage({
    required String question,
    required List<ChatHistoryMessage> history,
    String? vehicleId,
  }) async {
    final trimmedQuestion = question.trim();
    if (trimmedQuestion.isEmpty) {
      throw const ApiException(message: 'Pertanyaan tidak boleh kosong');
    }

    final body = <String, dynamic>{
      'question': trimmedQuestion,
      'history': _sanitizeHistory(history)
          .map((message) => message.toJson())
          .toList(growable: false),
      if (vehicleId != null && vehicleId.trim().isNotEmpty)
        'vehicleId': vehicleId.trim(),
    };

    final response = await _apiClient.post(
      '/api/v1/chat',
      body: body,
      timeout: _requestTimeout,
    );
    final reply = response is Map<String, dynamic> ? response['reply'] : null;
    if (reply is! String || reply.trim().isEmpty) {
      throw const ApiException(message: 'Respons chatbot tidak valid');
    }
    return reply.trim();
  }

  static List<ChatHistoryMessage> _sanitizeHistory(
    List<ChatHistoryMessage> messages,
  ) {
    final recent = messages.length > maxHistoryMessages
        ? messages.sublist(messages.length - maxHistoryMessages)
        : List<ChatHistoryMessage>.of(messages);

    var start = 0;
    while (start < recent.length && recent[start].role != 'user') {
      start++;
    }
    var end = recent.length;
    while (end > start && recent[end - 1].role != 'assistant') {
      end--;
    }

    final result = <ChatHistoryMessage>[];
    for (var i = start; i + 1 < end; i += 2) {
      final first = recent[i];
      final second = recent[i + 1];
      if (first.role != 'user' || second.role != 'assistant') break;
      result.add(first);
      result.add(second);
    }
    return result;
  }
}
