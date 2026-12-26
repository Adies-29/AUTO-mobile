import 'dart:async';

import 'package:flutter/foundation.dart';

enum AuriState {
  idle,
  listening,
  thinking,
  talking,
  happy,
  laughing,
  surprised,
  confused,
  sad,
  error,
  reacting,
  walking,
  sleeping,
}

/// Satu-satunya sumber state AURI. Tidak tahu apa-apa soal AI atau tampilan.
///
/// Prioritas (tinggi ke rendah):
/// talking > thinking > listening > emosi sesaat > walking > sleeping > idle
class AuriController extends ChangeNotifier {
  AuriController({this.sleepAfter = const Duration(seconds: 60)}) {
    _update();
  }

  static const String greeting = 'Hai! Aku di sini. Ada yang bisa kubantu?';

  /// Tertidur setelah diam selama ini. null = tidak pernah tidur.
  final Duration? sleepAfter;

  final Set<int> _requests = {};
  int _nextRequest = 0;
  bool _speaking = false;
  bool _listening = false;
  bool _walking = false;
  bool _asleep = false;
  AuriState? _emotion;
  Timer? _emotionTimer;
  Timer? _sleepTimer;
  AuriState _state = AuriState.idle;
  bool _disposed = false;

  AuriState get state => _state;
  bool get isBusy => _speaking || _listening || _requests.isNotEmpty;

  // ---- siklus permintaan AI ----

  /// Panggil saat permintaan dikirim. Simpan id-nya untuk [finishRequest].
  int startRequest() {
    final id = ++_nextRequest;
    _requests.add(id);
    _clearEmotion();
    _touch();
    return id;
  }

  /// Id yang sudah dibatalkan atau selesai akan diabaikan.
  void finishRequest(int id, {bool success = true}) {
    if (_disposed || !_requests.remove(id)) return;
    if (_requests.isEmpty) {
      show(success ? AuriState.happy : AuriState.error);
    } else {
      _update();
    }
  }

  /// Bungkus panggilan AI yang sudah ada. Hasil dan exception diteruskan utuh.
  Future<T> track<T>(Future<T> Function() request) async {
    final id = startRequest();
    var success = false;
    try {
      final result = await request();
      success = true;
      return result;
    } finally {
      finishRequest(id, success: success);
    }
  }

  void cancelRequests() {
    _requests.clear();
    _update();
  }

  // ---- suara ----

  void speechStarted() {
    _speaking = true;
    _clearEmotion();
    _touch();
  }

  /// Panggil saat TTS selesai, dibatalkan, ATAU error.
  void speechStopped() {
    _speaking = false;
    _touch();
  }

  void setListening(bool value) {
    _listening = value;
    if (value) _clearEmotion();
    _touch();
  }

  // ---- interaksi ----

  void setWalking(bool value) {
    _walking = value;
    _touch();
  }

  /// Sapaan saat AURI dipanggil.
  void react() => show(AuriState.reacting);

  /// Ekspresi sesaat (happy, laughing, sad, confused, surprised, dst).
  void show(AuriState emotion, [Duration length = const Duration(seconds: 2)]) {
    _emotionTimer?.cancel();
    _emotion = emotion;
    _emotionTimer = Timer(length, () {
      _emotion = null;
      _update();
    });
    _touch();
  }

  /// Dipanggil saat companion ditutup.
  void rest() {
    _requests.clear();
    _speaking = _listening = _walking = false;
    _clearEmotion();
    _touch();
  }

  void _clearEmotion() {
    _emotionTimer?.cancel();
    _emotion = null;
  }

  void _touch() {
    _asleep = false;
    _update();
  }

  void _update() {
    if (_disposed) return;
    final next = _speaking
        ? AuriState.talking
        : _requests.isNotEmpty
        ? AuriState.thinking
        : _listening
        ? AuriState.listening
        : _emotion ??
              (_walking
                  ? AuriState.walking
                  : _asleep
                  ? AuriState.sleeping
                  : AuriState.idle);

    // satu timer tidur, hanya hidup saat benar-benar diam
    if (next != AuriState.idle) {
      _sleepTimer?.cancel();
      _sleepTimer = null;
    } else if (sleepAfter != null && _sleepTimer == null) {
      _sleepTimer = Timer(sleepAfter!, () {
        _sleepTimer = null;
        _asleep = true;
        _update();
      });
    }

    if (next != _state) {
      _state = next;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _emotionTimer?.cancel();
    _sleepTimer?.cancel();
    super.dispose();
  }
}
