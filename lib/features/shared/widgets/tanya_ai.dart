import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/ai_chat_provider.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/diagnostic/screens/models/dtc_model.dart';
import 'package:auto/features/shared/widgets/ai%20companion/auri_character.dart';
import 'package:auto/features/shared/widgets/ai%20companion/auri_controller.dart';

class TanyaAiScreen extends StatefulWidget {
  final DtcModel? dtcContext; // Dipertahankan untuk kompatibilitas; v1 selalu mode umum.

  const TanyaAiScreen({super.key, this.dtcContext});

  @override
  State<TanyaAiScreen> createState() => _TanyaAiScreenState();
}

class _ChatBubbleData {
  const _ChatBubbleData({
    required this.text,
    required this.isUser,
    this.isError = false,
    this.retryQuestion,
  });

  final String text;
  final bool isUser;
  final bool isError;
  final String? retryQuestion;
}

class _TanyaAiScreenState extends State<TanyaAiScreen> {
  static const String _contextKey = 'umum';

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatBubbleData> _messages = [];
  List<ChatHistoryMessage> _history = [];
  late final AuriController _auriController;
  String? _userId;
  bool _isSending = false;
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _auriController = context.read<AuriController>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _auriController.react();
    });
    _userId = context.read<AuthProvider>().user?.id;
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final chatProvider = context.read<AiChatProvider>();
    final history = await chatProvider.loadHistory(_userId, _contextKey);
    if (!mounted) return;
    setState(() {
      _history = history;
      _messages.addAll(
        history.map(
          (message) => _ChatBubbleData(
            text: message.content,
            isUser: message.isUser,
          ),
        ),
      );
      if (_messages.isEmpty) {
        _messages.add(
          const _ChatBubbleData(text: AuriController.greeting, isUser: false),
        );
      }
      _isLoadingHistory = false;
    });
    _scrollToBottom();
  }

  Future<void> _sendMessage(String text) async {
    final question = text.trim();
    if (question.isEmpty || _isSending || _isLoadingHistory) return;
    _controller.clear();
    setState(() {
      _messages.add(_ChatBubbleData(text: question, isUser: true));
    });
    _scrollToBottom();
    await _requestReply(question);
  }

  Future<void> _retry(String question) async {
    if (_isSending || _isLoadingHistory) return;
    setState(() {
      if (_messages.isNotEmpty && _messages.last.isError) {
        _messages.removeLast();
      }
    });
    await _requestReply(question);
  }

  Future<void> _requestReply(String question) async {
    final chatProvider = context.read<AiChatProvider>();
    final vehicleId = context.read<VehiclesProvider>().activeVehicle?.id;
    setState(() => _isSending = true);

    try {
      final reply = await chatProvider.sendMessage(
        question: question,
        history: _history,
        vehicleId: vehicleId,
      );
      final nextHistory = [
        ..._history,
        ChatHistoryMessage(role: 'user', content: question),
        ChatHistoryMessage(role: 'assistant', content: reply),
      ];
      final trimmedHistory = nextHistory.length > AiChatProvider.maxHistoryMessages
          ? nextHistory.sublist(
              nextHistory.length - AiChatProvider.maxHistoryMessages,
            )
          : nextHistory;
      await chatProvider.saveHistory(_userId, _contextKey, trimmedHistory);
      if (!mounted) return;
      setState(() {
        _history = trimmedHistory;
        _messages.add(_ChatBubbleData(text: reply, isUser: false));
        _isSending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      final message = e is ApiException && e.message.trim().isNotEmpty
          ? e.message
          : 'Gagal mendapatkan jawaban. Coba lagi.';
      setState(() {
        _messages.add(
          _ChatBubbleData(
            text: message,
            isUser: false,
            isError: true,
            retryQuestion: question,
          ),
        );
        _isSending = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _auriController.rest();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final canSend = !_isSending && !_isLoadingHistory;
    return Scaffold(
      backgroundColor: const Color(
        0xFFF7F9FC,
      ), // Background abu-abu sangat terang
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const CircleAvatar(
              backgroundColor: AppColors.blueAccent,
              child: Icon(Icons.smart_toy, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AUTO AI',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Manrope',
                    color: Colors.black,
                  ),
                ),
                Text(
                  'Online',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.green[600],
                    fontFamily: 'Manrope',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: keyboardOpen ? 88 : 150,
            alignment: Alignment.center,
            child: AuriCharacter(
              controller: _auriController,
              size: keyboardOpen ? 72 : 120,
            ),
          ),
          // ─────────────────────────────────────────────────────────────
          // Area Chat (Pesan)
          // ─────────────────────────────────────────────────────────────
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length + (_isSending ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _messages.length) {
                  return _buildTypingBubble();
                }
                return _buildChatBubble(_messages[index]);
              },
            ),
          ),

          // ─────────────────────────────────────────────────────────────
          // Area Input Chat
          // ─────────────────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('tanya-ai-input'),
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _sendMessage,
                      maxLength: 2000,
                      buildCounter: (
                        context, {
                        required currentLength,
                        required isFocused,
                        required maxLength,
                      }) => null,
                      decoration: InputDecoration(
                        hintText: 'Tanyakan sesuatu...',
                        hintStyle: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 14,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF2F2F7),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    key: const ValueKey('tanya-ai-send'),
                    onTap: canSend ? () => _sendMessage(_controller.text) : null,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: canSend
                            ? AppColors.blueAccent
                            : AppColors.blueAccent.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: const Text(
          'Mencari jawaban...',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 14,
            fontStyle: FontStyle.italic,
            color: Colors.black54,
          ),
        ),
      ),
    );
  }

  // Widget untuk Bubble Chat
  Widget _buildChatBubble(_ChatBubbleData msg) {
    final isUser = msg.isUser;
    final isError = msg.isError;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser
              ? AppColors.blueAccent
              : isError
              ? const Color(0xFFFFF1F1)
              : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              msg.text,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 14,
                height: 1.4,
                color: isUser
                    ? Colors.white
                    : isError
                    ? const Color(0xFFB3261E)
                    : Colors.black87,
              ),
            ),
            if (isError && msg.retryQuestion != null) ...[
              const SizedBox(height: 4),
              TextButton(
                key: const ValueKey('tanya-ai-retry'),
                onPressed: _isSending
                    ? null
                    : () => _retry(msg.retryQuestion!),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Coba lagi',
                  style: TextStyle(fontFamily: 'Manrope'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
