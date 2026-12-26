import 'dart:async';
import 'dart:math';

import 'auri_controller.dart';

/// Membuat AURI sesekali bertingkah sendiri saat sedang diam.
/// Buat satu saja, berdampingan dengan AuriController.
class AuriIseng {
  AuriIseng(this.auri) {
    auri.addListener(_cek);
    _cek();
  }

  final AuriController auri;

  static const _tingkah = [
    AuriState.reacting, // melambai
    AuriState.laughing, // tertawa
    AuriState.happy, // melompat senang
    AuriState.surprised, // kaget
  ];

  /// Setelah sebanyak ini, AURI dibiarkan tenang sampai akhirnya tertidur.
  static const _jatah = 4;

  final _acak = Random();
  Timer? _timer;
  int _sisa = _jatah;
  AuriState? _terakhir;

  void _cek() {
    final state = auri.state;
    // ada aktivitas dari pengguna: jatah diisi lagi
    if (state == AuriState.walking ||
        state == AuriState.thinking ||
        state == AuriState.talking) {
      _sisa = _jatah;
    }

    if (state != AuriState.idle) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_sisa <= 0 || _timer != null) return;

    // jeda acak 3 sampai 6 detik
    _timer = Timer(Duration(seconds: 3 + _acak.nextInt(4)), () {
      _timer = null;
      _sisa--;
      final pilihan = _tingkah.where((s) => s != _terakhir).toList();
      _terakhir = pilihan[_acak.nextInt(pilihan.length)];
      auri.show(_terakhir!);
    });
  }

  void dispose() {
    _timer?.cancel();
    auri.removeListener(_cek);
  }
}
