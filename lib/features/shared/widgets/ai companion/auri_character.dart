import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'auri_controller.dart';

/// AURI versi vektor 2D. Digambar per bagian tubuh, tanpa aset gambar.
class AuriCharacter extends StatefulWidget {
  const AuriCharacter({super.key, required this.controller, this.size = 72});

  final AuriController controller;

  /// Lebar. Tinggi = 1.1 x lebar.
  final double size;

  @override
  State<AuriCharacter> createState() => _AuriCharacterState();
}

class _AuriCharacterState extends State<AuriCharacter>
    with TickerProviderStateMixin {
  // Jam animasi 12 detik. Semua gerakan berulang habis membagi 12.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  // Peralihan halus antar state.
  late final AnimationController _blend = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late AuriState _state = widget.controller.state;
  late final _PoseMemory _memory = _PoseMemory();
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onState);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_reduceMotion) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AuriCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onState);
      widget.controller.addListener(_onState);
      _onState();
    }
  }

  void _onState() {
    // mulai dari pose yang sedang tampil, jadi aman diinterupsi kapan saja
    _memory.from = _memory.current;
    setState(() => _state = widget.controller.state);
    if (_reduceMotion) {
      _blend.value = 1;
    } else {
      _blend.forward(from: 0);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onState);
    _clock.dispose();
    _blend.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'AURI, ${_state.name}',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.size, widget.size * 1.1),
          painter: _AuriPainter(_state, _clock, _blend, _memory),
        ),
      ),
    );
  }
}

enum _Eyes { round, wide, happy, closed, squint, sad, focused }

class _Pose {
  const _Pose({
    this.bodyY = 0,
    this.sit = 0,
    this.tilt = 0,
    this.leftHand = const Offset(22, 85),
    this.rightHand = const Offset(78, 85),
    this.leftFoot = Offset.zero,
    this.rightFoot = Offset.zero,
    this.eyeOpen = 1,
    this.look = Offset.zero,
    this.mouth = 0,
  });

  final double bodyY, sit, tilt, eyeOpen, mouth;
  final Offset leftHand, rightHand, leftFoot, rightFoot, look;

  static _Pose lerp(_Pose a, _Pose b, double t) {
    double d(double x, double y) => x + (y - x) * t;
    Offset o(Offset x, Offset y) => Offset.lerp(x, y, t)!;
    return _Pose(
      bodyY: d(a.bodyY, b.bodyY),
      sit: d(a.sit, b.sit),
      tilt: d(a.tilt, b.tilt),
      leftHand: o(a.leftHand, b.leftHand),
      rightHand: o(a.rightHand, b.rightHand),
      leftFoot: o(a.leftFoot, b.leftFoot),
      rightFoot: o(a.rightFoot, b.rightFoot),
      eyeOpen: d(a.eyeOpen, b.eyeOpen),
      look: o(a.look, b.look),
      mouth: d(a.mouth, b.mouth),
    );
  }
}

class _PoseMemory {
  _Pose from = const _Pose();
  _Pose current = const _Pose();
}

class _AuriPainter extends CustomPainter {
  _AuriPainter(this.state, this.clock, this.blend, this.memory)
    : super(repaint: Listenable.merge([clock, blend]));

  final AuriState state;
  final Animation<double> clock, blend;
  final _PoseMemory memory;

  static const _white = Color(0xFFF4F6FC);
  static const _shade = Color(0xFFB9C2DC);
  static const _dark = Color(0xFF1B1F33);
  static const _cyan = Color(0xFF4FC3FF);
  static const _red = Color(0xFFFF5A6E);

  /// Gelombang dengan periode [period] detik.
  double _wave(double period) =>
      math.sin(clock.value * 12 / period * 2 * math.pi);

  _Pose _target() {
    final breathe = _wave(3);
    final sec = clock.value * 12;
    final blink = (sec % 4) > 3.85 ? 0.1 : 1.0;
    final idleTilt = _wave(6) * 0.04;

    switch (state) {
      case AuriState.idle:
        return _Pose(
          bodyY: breathe * 1.5,
          tilt: idleTilt,
          eyeOpen: blink,
          look: Offset(_wave(12) * 1.2, 0),
        );
      case AuriState.listening:
        return _Pose(
          bodyY: breathe,
          tilt: 0.12,
          rightHand: const Offset(83, 50),
          eyeOpen: blink,
        );
      case AuriState.thinking:
        return _Pose(
          bodyY: breathe,
          tilt: -0.14 + _wave(4) * 0.03,
          rightHand: Offset(58, 63 + _wave(1) * 0.8),
          look: const Offset(2.5, -2.5),
          eyeOpen: blink,
        );
      case AuriState.talking:
        return _Pose(
          bodyY: _wave(1.5) * 1.2,
          tilt: _wave(2) * 0.06,
          leftHand: Offset(15, 74 + _wave(1.2) * 6),
          rightHand: Offset(85, 74 - _wave(1.5) * 6),
          eyeOpen: blink,
          mouth: 0.25 + _wave(0.3).abs() * 0.75,
        );
      case AuriState.happy:
        return _Pose(
          bodyY: -_wave(1).abs() * 3,
          leftHand: const Offset(17, 74),
          rightHand: const Offset(83, 74),
          mouth: 0.4,
        );
      case AuriState.laughing:
        final shake = _wave(0.4);
        return _Pose(
          bodyY: 3 + shake * 1.5,
          tilt: shake * 0.07,
          leftHand: const Offset(37, 80),
          rightHand: const Offset(63, 80),
          mouth: 0.9,
        );
      case AuriState.surprised:
        return const _Pose(
          bodyY: -3,
          leftHand: Offset(14, 62),
          rightHand: Offset(86, 62),
          mouth: 0.8,
        );
      case AuriState.confused:
        return _Pose(
          tilt: 0.2,
          leftHand: const Offset(14, 74),
          rightHand: const Offset(86, 74),
          eyeOpen: blink,
        );
      case AuriState.sad:
        return const _Pose(
          bodyY: 3,
          tilt: -0.08,
          leftHand: Offset(30, 90),
          rightHand: Offset(70, 90),
          look: Offset(0, 2),
        );
      case AuriState.error:
        return _Pose(
          tilt: _wave(0.5) * 0.04,
          leftHand: const Offset(34, 70),
          rightHand: const Offset(66, 70),
          mouth: 0.2,
        );
      case AuriState.reacting:
        return _Pose(
          bodyY: -_wave(1).abs() * 2,
          tilt: 0.08,
          rightHand: Offset(86 + _wave(0.5) * 5, 48),
          mouth: 0.5,
        );
      case AuriState.walking:
        final step = _wave(0.8);
        return _Pose(
          bodyY: -step.abs() * 2.5,
          tilt: step * 0.04,
          leftHand: Offset(20 + step * 6, 83),
          rightHand: Offset(80 + step * 6, 83),
          leftFoot: Offset(step * 3, -math.max(0.0, step) * 7),
          rightFoot: Offset(step * 3, -math.max(0.0, -step) * 7),
          eyeOpen: blink,
        );
      case AuriState.sleeping:
        return _Pose(
          sit: 1,
          bodyY: breathe,
          tilt: 0.22,
          leftHand: const Offset(32, 96),
          rightHand: const Offset(68, 96),
          eyeOpen: 0,
        );
    }
  }

  _Eyes get _eyes => switch (state) {
    AuriState.happy || AuriState.talking => _Eyes.happy,
    AuriState.sleeping => _Eyes.closed,
    AuriState.laughing => _Eyes.squint,
    AuriState.surprised ||
    AuriState.reacting ||
    AuriState.listening => _Eyes.wide,
    AuriState.sad => _Eyes.sad,
    AuriState.thinking || AuriState.error => _Eyes.focused,
    _ => _Eyes.round,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOut.transform(blend.value);
    final p = _Pose.lerp(memory.from, _target(), t);
    memory.current = p;

    canvas.save();
    canvas.scale(size.width / 100, size.height / 110);

    final fill = Paint()..isAntiAlias = true;
    void oval(double x, double y, double w, double h, Color c) =>
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          fill..color = c,
        );
    void box(double x, double y, double w, double h, double r, Color c) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, y), width: w, height: h),
            Radius.circular(r),
          ),
          fill..color = c,
        );
    void poly(List<Offset> pts, Color c) =>
        canvas.drawPath(Path()..addPolygon(pts, true), fill..color = c);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;

    // bayangan lantai
    oval(50, 106, 56 - p.bodyY, 6, const Color(0x40101830));

    final drop = p.sit * 9;

    // kaki
    for (final (x, foot) in [(39.0, p.leftFoot), (61.0, p.rightFoot)]) {
      final out = (x < 50 ? -1 : 1) * p.sit * 7;
      final fx = x + foot.dx + out;
      final fy = 100 + foot.dy;
      canvas.drawLine(
        Offset(x, 84 + p.bodyY + drop),
        Offset(fx, fy - 4),
        stroke(_dark, 8),
      );
      box(fx, fy, 19, 12, 5, _white);
      box(fx, fy + 4, 19, 4, 2, _dark);
      oval(fx, fy - 1, 5, 2.5, _cyan);
    }

    canvas.save();
    canvas.translate(0, p.bodyY + drop);

    // badan
    box(50, 82, 24, 12, 5, _dark);
    box(50, 72, 34, 22, 10, _white);
    box(50, 80, 22, 5, 2.5, _shade);
    poly(const [Offset(39, 70), Offset(47, 73), Offset(44, 75)], _cyan);
    poly(const [Offset(61, 70), Offset(53, 73), Offset(56, 75)], _cyan);

    // kepala
    canvas.save();
    canvas.translate(50, 60);
    canvas.rotate(p.tilt);
    canvas.translate(-50, -60);
    for (final s in [-1.0, 1.0]) {
      double x(double dx) => 50 + s * dx;
      poly([Offset(x(15), 18), Offset(x(31), 2), Offset(x(32), 30)], _white);
      poly([Offset(x(21), 18), Offset(x(29), 9), Offset(x(29), 24)], _shade);
    }
    oval(50, 36, 68, 54, _white);
    poly(const [
      Offset(43, 11),
      Offset(57, 11),
      Offset(54, 19),
      Offset(46, 19),
    ], _dark);
    for (final x in [16.0, 84.0]) {
      oval(x, 39, 15, 22, _white);
      oval(x, 39, 10, 16, _dark);
      oval(x, 39, 4, 8, _cyan);
    }
    box(50, 40, 54, 34, 16, _dark);
    _face(canvas, p, oval, stroke);
    canvas.restore();

    // lengan (digambar terakhir supaya bisa menyentuh dagu)
    for (final (sx, hand) in [(32.0, p.leftHand), (68.0, p.rightHand)]) {
      final shoulder = Offset(sx, 68);
      final side = sx < 50 ? -1.0 : 1.0;
      final elbow = Offset.lerp(shoulder, hand, 0.5)! + Offset(side * 5, 2);
      canvas.drawPath(
        Path()
          ..moveTo(shoulder.dx, shoulder.dy)
          ..lineTo(elbow.dx, elbow.dy)
          ..lineTo(hand.dx, hand.dy),
        stroke(_dark, 6)..strokeJoin = StrokeJoin.round,
      );
      oval(sx, 68, 13, 13, _white);
      oval(sx, 68, 6, 6, _dark);
      final wrist = Offset.lerp(elbow, hand, 0.55)!;
      oval(wrist.dx, wrist.dy, 10, 10, _white);
      oval(hand.dx, hand.dy, 9, 9, _dark);
    }
    canvas.restore();

    _indicator(canvas, oval);
    canvas.restore();
  }

  void _face(
    Canvas canvas,
    _Pose p,
    void Function(double, double, double, double, Color) oval,
    Paint Function(Color, double) stroke,
  ) {
    final color = state == AuriState.error ? _red : _cyan;
    final line = stroke(color, 3.5);
    for (final eyeX in [39.0, 61.0]) {
      final x = eyeX + p.look.dx;
      final y = 38 + p.look.dy;
      final side = eyeX < 50 ? -1.0 : 1.0;
      switch (_eyes) {
        case _Eyes.round:
        case _Eyes.wide:
          final big = _eyes == _Eyes.wide ? 1.25 : 1.0;
          final h = math.max(1.5, 12 * big * p.eyeOpen);
          oval(x, y, 12 * big, h + 3, color.withValues(alpha: 0.25)); // pendar
          oval(x, y, 9 * big, h, color);
        case _Eyes.happy:
          canvas.drawArc(
            Rect.fromCenter(center: Offset(x, y + 3), width: 12, height: 11),
            math.pi,
            math.pi,
            false,
            line,
          );
        case _Eyes.closed:
          canvas.drawArc(
            Rect.fromCenter(center: Offset(x, y - 1), width: 12, height: 8),
            0,
            math.pi,
            false,
            line,
          );
        case _Eyes.squint:
          canvas.drawPath(
            Path()
              ..moveTo(x + side * 5, y - 5)
              ..lineTo(x - side * 5, y)
              ..lineTo(x + side * 5, y + 5),
            line,
          );
        case _Eyes.sad:
          canvas.drawLine(
            Offset(x - side * 5, y - 2),
            Offset(x + side * 5, y + 3),
            line,
          );
        case _Eyes.focused:
          final h = math.max(1.5, 7 * p.eyeOpen);
          oval(x, y, 11, h, color);
      }
    }
    if (p.mouth > 0.05) {
      oval(50, 50, 8, 1.5 + p.mouth * 5, color);
    }
  }

  void _indicator(
    Canvas canvas,
    void Function(double, double, double, double, Color) oval,
  ) {
    void text(String s, double x, double y, double size, Color c) {
      final painter = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: c,
            fontSize: size,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, Offset(x, y));
      painter.dispose();
    }

    switch (state) {
      case AuriState.thinking:
        final active = (clock.value * 36).floor() % 3;
        for (var i = 0; i < 3; i++) {
          final r = i == active ? 6.0 : 4.0;
          oval(78.0 + i * 8, 8, r, r, _cyan);
        }
      case AuriState.confused:
        text('?', 86, 0, 20, _cyan);
      case AuriState.surprised:
      case AuriState.reacting:
        text('!', 90, 0, 20, _cyan);
      case AuriState.error:
        text('!', 90, 0, 20, _red);
      case AuriState.sleeping:
        final f = (clock.value * 6) % 1;
        text('z', 80 + f * 6, 16 - f * 8, 11, _cyan);
        text('Z', 88 + f * 4, 8 - f * 6, 14, _cyan);
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _AuriPainter old) => old.state != state;
}
