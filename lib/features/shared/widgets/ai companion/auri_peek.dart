import 'dart:async';

import 'package:flutter/material.dart';

import 'auri_character.dart';
import 'auri_controller.dart';

/// AURI mengintip dari tepi layar. Letakkan di kotak selebar [width]
/// yang menempel ke tepi; bagian di luar layar otomatis terpotong.
class AuriPeek extends StatefulWidget {
  const AuriPeek({
    super.key,
    required this.onRight,
    this.jeda = const Duration(seconds: 15), // <-- atur seberapa sering
    this.lama = const Duration(seconds: 3), // <-- atur lama sekali ngintip
  });

  final bool onRight;

  /// Waktu diam di antara dua intipan.
  final Duration jeda;

  /// Lama satu intipan: nongol, melihat, balik lagi.
  final Duration lama;

  static const double width = 44;
  static const double _size = 72;
  static const double height = _size * 1.1;

  @override
  State<AuriPeek> createState() => _AuriPeekState();
}

class _AuriPeekState extends State<AuriPeek>
    with SingleTickerProviderStateMixin {
  // controller sendiri: selalu terjaga dan berkedip selagi mengintip
  final AuriController _auri = AuriController(sleepAfter: null);

  late final AnimationController _clock =
      AnimationController(vsync: this, duration: widget.lama)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _schedule();
        });
  Timer? _next;

  /// Berapa piksel kepala yang terlihat selama satu intipan.
  late final Animation<double> _visible = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 26.0,
        end: 48.0,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 20, // nongol
    ),
    TweenSequenceItem(tween: ConstantTween(48), weight: 60), // melihat-lihat
    TweenSequenceItem(
      tween: Tween(
        begin: 48.0,
        end: 26.0,
      ).chain(CurveTween(curve: Curves.easeInCubic)),
      weight: 20, // balik lagi
    ),
  ]).animate(_clock);

  void _schedule() {
    _next?.cancel();
    _next = Timer(widget.jeda, () {
      if (mounted) _clock.forward(from: 0);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _next?.cancel();
      _next = null;
      _clock.stop();
      _clock.value = 0.5; // diam di posisi mengintip
    } else if (_next == null && !_clock.isAnimating) {
      _clock.value = 0;
      _schedule();
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _clock.dispose();
    _auri.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AuriPeek.width,
      height: AuriPeek.height,
      child: AnimatedBuilder(
        animation: _clock,
        child: Transform.rotate(
          angle: widget.onRight ? -0.45 : 0.45, // miring ke arah dalam layar
          alignment: Alignment.bottomCenter,
          // hanya kepala; lengan bawaan diganti tangan yang memegang tepi
          child: ClipRect(
            clipper: const _HeadClipper(),
            child: AuriCharacter(controller: _auri, size: AuriPeek._size),
          ),
        ),
        builder: (context, character) {
          final dx = 61 - _visible.value;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: widget.onRight
                    ? dx
                    : AuriPeek.width - AuriPeek._size - dx,
                top: 0,
                child: character!,
              ),
              // tangan diam di tepi, kepala yang bergerak
              Positioned.fill(
                child: CustomPaint(painter: _HandsPainter(widget.onRight)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeadClipper extends CustomClipper<Rect> {
  const _HeadClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height * 61 / 110);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

/// Dua tangan bulat kecil yang memegang tepi layar.
class _HandsPainter extends CustomPainter {
  const _HandsPainter(this.onRight);

  final bool onRight;

  @override
  void paint(Canvas canvas, Size size) {
    if (!onRight) {
      // cerminkan untuk sisi kiri
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final edge = size.width;
    // ukuran disamakan dengan tangan di auri_character.dart
    const k = AuriPeek._size / 100;
    final white = Paint()..color = const Color(0xFFF4F6FC);
    final dark = Paint()..color = const Color(0xFF1B1F33);

    for (final y in [57.0, 72.0]) {
      canvas.drawCircle(Offset(edge - 1, y), 5 * k, white); // pergelangan
      canvas.drawCircle(Offset(edge - 5, y), 4.5 * k, dark); // tangan bulat
    }
  }

  @override
  bool shouldRepaint(covariant _HandsPainter old) => old.onRight != onRight;
}
