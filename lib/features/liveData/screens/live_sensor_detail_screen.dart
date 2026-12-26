import 'dart:async';
import 'dart:math' as math;

import 'package:auto/core/obd/obd_telemetry_model.dart';
import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/shared/widgets/my_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

const _amber = Color(0xFFE59A00);
const _red = Color(0xFFE0313F);

enum SensorZone { normal, waspada, bahaya }

/// Bentuk tampilan sesuai fungsi sensor.
enum SensorVisual { gauge, thermometer, battery, loadBar, throttle, airflow }

/// Rentang dan batas tiap sensor. Angka batas adalah panduan umum,
/// bukan spesifikasi pabrikan mobil tertentu.
class SensorSpec {
  const SensorSpec(
    this.read, {
    required this.unit,
    required this.min,
    required this.max,
    required this.minSpan,
    this.visual = SensorVisual.gauge,
    this.decimals = 0,
    this.warnLow,
    this.warnHigh,
    this.dangerLow,
    this.dangerHigh,
  });

  final double? Function(ObdTelemetryData d) read;
  final String unit;
  final double min, max, minSpan;
  final SensorVisual visual;
  final int decimals;
  final double? warnLow, warnHigh, dangerLow, dangerHigh;

  SensorZone zoneOf(double v) {
    if ((dangerHigh != null && v >= dangerHigh!) ||
        (dangerLow != null && v <= dangerLow!)) {
      return SensorZone.bahaya;
    }
    if ((warnHigh != null && v >= warnHigh!) ||
        (warnLow != null && v <= warnLow!)) {
      return SensorZone.waspada;
    }
    return SensorZone.normal;
  }

  /// Kunci = 4 karakter awal PID di daftar Live Data.
  static final Map<String, SensorSpec> byPid = {
    '010C': SensorSpec(
      (d) => d.engineRpm,
      unit: 'rpm',
      min: 0,
      max: 8000,
      minSpan: 1000,
      warnHigh: 5500,
      dangerHigh: 6500,
    ),
    '010D': SensorSpec(
      (d) => d.vehicleSpeedKmh,
      unit: 'km/j',
      min: 0,
      max: 220,
      minSpan: 40,
    ),
    '0104': SensorSpec(
      (d) => d.engineLoadPct,
      visual: SensorVisual.loadBar,
      unit: '%',
      min: 0,
      max: 100,
      minSpan: 20,
      decimals: 1,
      warnHigh: 85,
    ),
    '0105': SensorSpec(
      (d) => d.coolantTempC,
      visual: SensorVisual.thermometer,
      unit: '°C',
      min: -40,
      max: 130,
      minSpan: 20,
      warnHigh: 105,
      dangerHigh: 115,
    ),
    '0142': SensorSpec(
      (d) => d.controlModuleVoltageV,
      visual: SensorVisual.battery,
      unit: 'V',
      min: 8,
      max: 16,
      minSpan: 2,
      decimals: 2,
      warnLow: 12.0,
      warnHigh: 14.8,
      dangerLow: 11.5,
      dangerHigh: 15.5,
    ),
    '010F': SensorSpec(
      (d) => d.intakeAirTempC,
      visual: SensorVisual.thermometer,
      unit: '°C',
      min: -20,
      max: 100,
      minSpan: 20,
      warnHigh: 70,
    ),
    '0110': SensorSpec(
      (d) => d.massAirFlowGps,
      visual: SensorVisual.airflow,
      unit: 'g/s',
      min: 0,
      max: 200,
      minSpan: 10,
      decimals: 2,
    ),
    '0111': SensorSpec(
      (d) => d.throttlePositionPct,
      visual: SensorVisual.throttle,
      unit: '%',
      min: 0,
      max: 100,
      minSpan: 20,
      decimals: 1,
    ),
    '0146': SensorSpec(
      (d) => d.ambientAirTempC,
      visual: SensorVisual.thermometer,
      unit: '°C',
      min: -20,
      max: 60,
      minSpan: 10,
    ),
  };
}

class LiveSensorDetailScreen extends StatefulWidget {
  const LiveSensorDetailScreen({
    super.key,
    required this.pid,
    required this.name,
    required this.spec,
  });

  final String pid;
  final String name;
  final SensorSpec spec;

  @override
  State<LiveSensorDetailScreen> createState() => _LiveSensorDetailScreenState();
}

class _LiveSensorDetailScreenState extends State<LiveSensorDetailScreen> {
  static const _window = 60; // detik yang ditampilkan

  final List<double?> _history = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sample();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _sample());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _sample() {
    final obd = context.read<ObdConnectionProvider>();
    final connected =
        obd.isConnected || context.read<CarStatusProvider>().isConnected;
    final data = obd.latestTelemetry;
    final value = connected && data != null ? widget.spec.read(data) : null;
    setState(() {
      _history.add(value); // null = jeda di grafik
      if (_history.length > _window) _history.removeAt(0);
    });
  }

  String _fmt(double? v) =>
      v == null ? '--' : v.toStringAsFixed(widget.spec.decimals);

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final current = _history.isEmpty ? null : _history.last;
    final values = _history.whereType<double>().toList();
    final low = values.isEmpty ? null : values.reduce(math.min);
    final high = values.isEmpty ? null : values.reduce(math.max);
    final avg = values.isEmpty
        ? null
        : values.reduce((a, b) => a + b) / values.length;

    final zone = current == null ? null : spec.zoneOf(current);
    final (zoneText, zoneColor) = switch (zone) {
      SensorZone.normal => ('Normal', AppColors.success),
      SensorZone.waspada => ('Waspada', _amber),
      SensorZone.bahaya => ('Bahaya', _red),
      null => ('Tidak ada data', AppColors.secondary),
    };

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: MyAppBar(title: widget.pid, actions: const []),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            widget.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            // gerakan halus di antara dua cuplikan data
            tween: Tween<double>(end: current ?? spec.min),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOut,
            builder: (_, animated, __) =>
                _visual(current == null ? null : animated, current),
          ),
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: zoneColor.withValues(alpha: 0.22)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: zoneColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    zoneText,
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _stat('Minimum', low),
              const SizedBox(width: 8),
              _stat('Rata-rata', avg),
              const SizedBox(width: 8),
              _stat('Maksimum', high),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Grafik 60 detik terakhir',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 180,
            child: CustomPaint(
              size: Size.infinite,
              painter: _ChartPainter(spec, List.of(_history), _window),
            ),
          ),
        ],
      ),
    );
  }

  /// [shown] = nilai yang sedang dianimasikan, [actual] = nilai asli.
  Widget _visual(double? shown, double? actual) {
    final spec = widget.spec;
    final valueText = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _fmt(actual),
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 34,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        Text(
          spec.unit,
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            color: AppColors.secondary,
          ),
        ),
      ],
    );

    if (spec.visual == SensorVisual.gauge) {
      return Center(
        child: SizedBox.square(
          dimension: 260,
          child: CustomPaint(
            painter: _GaugePainter(spec, shown),
            child: Align(alignment: const Alignment(0, 0.62), child: valueText),
          ),
        ),
      );
    }

    final CustomPainter painter = switch (spec.visual) {
      SensorVisual.thermometer => _ThermometerPainter(spec, shown),
      SensorVisual.battery => _BatteryPainter(spec, shown),
      SensorVisual.loadBar => _LoadPainter(spec, shown),
      SensorVisual.throttle => _ThrottlePainter(spec, shown),
      SensorVisual.airflow => _AirflowPainter(spec, shown),
      SensorVisual.gauge => _GaugePainter(spec, shown),
    };
    return Column(
      children: [
        Center(
          child: CustomPaint(size: const Size(260, 190), painter: painter),
        ),
        valueText,
      ],
    );
  }

  Widget _stat(String label, double? value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11,
                color: AppColors.secondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _fmt(value),
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _label(Canvas canvas, String text, Offset center) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(fontSize: 10, color: AppColors.secondary),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  painter.dispose();
}

/// Meter bundar ala dashboard mobil, lengkap dengan zona dan jarum.
class _GaugePainter extends CustomPainter {
  _GaugePainter(this.spec, this.value);

  final SensorSpec spec;
  final double? value;

  static const _start = math.pi * 0.75;
  static const _sweep = math.pi * 1.5;

  double _angle(double v) {
    final f = ((v - spec.min) / (spec.max - spec.min)).clamp(0.0, 1.0);
    return _start + _sweep * f.toDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 10;
    Offset at(double a, double radius) =>
        c + Offset(math.cos(a), math.sin(a)) * radius;
    Paint arc(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    void drawArc(double from, double to, Paint paint, double radius) =>
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: radius),
          _angle(from),
          _angle(to) - _angle(from),
          false,
          paint,
        );

    drawArc(spec.min, spec.max, arc(const Color(0xFFEDEDF2), 10), r);

    // pita zona di luar
    final outer = r + 8;
    if (spec.warnHigh != null) {
      drawArc(
        spec.warnHigh!,
        spec.dangerHigh ?? spec.max,
        arc(_amber, 3),
        outer,
      );
    }
    if (spec.dangerHigh != null) {
      drawArc(spec.dangerHigh!, spec.max, arc(_red, 3), outer);
    }
    if (spec.warnLow != null) {
      drawArc(spec.dangerLow ?? spec.min, spec.warnLow!, arc(_amber, 3), outer);
    }
    if (spec.dangerLow != null) {
      drawArc(spec.min, spec.dangerLow!, arc(_red, 3), outer);
    }

    // garis skala dan angka
    for (var i = 0; i <= 40; i++) {
      final a = _start + _sweep * i / 40;
      final major = i % 5 == 0;
      canvas.drawLine(
        at(a, r - 10),
        at(a, r - (major ? 20 : 15)),
        Paint()
          ..color = major ? AppColors.black : const Color(0xFFB0B0BA)
          ..strokeWidth = major ? 2 : 1,
      );
      if (major) {
        final v = spec.min + (spec.max - spec.min) * i / 40;
        final text = spec.max >= 1000
            ? (v / 1000).toStringAsFixed(0) // RPM ditulis x1000
            : v.toStringAsFixed(0);
        _label(canvas, text, at(a, r - 32));
      }
    }

    final v = value;
    if (v == null) return;
    final color = switch (spec.zoneOf(v)) {
      SensorZone.normal => AppColors.black,
      SensorZone.waspada => _amber,
      SensorZone.bahaya => _red,
    };
    drawArc(spec.min, v, arc(color, 10), r);

    final a = _angle(v);
    canvas.drawLine(
      at(a, -12),
      at(a, r - 24),
      Paint()
        ..color = _red
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c, 8, Paint()..color = AppColors.black);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.value != value || old.spec != spec;
}

/// Grafik garis realtime. Skala vertikal mengikuti data.
class _ChartPainter extends CustomPainter {
  _ChartPainter(this.spec, this.history, this.window);

  final SensorSpec spec;
  final List<double?> history;
  final int window;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0, bottomPad = 16.0, topPad = 6.0;
    final area = Rect.fromLTRB(
      leftPad,
      topPad,
      size.width,
      size.height - bottomPad,
    );

    final values = history.whereType<double>().toList();
    var lo = values.isEmpty ? spec.min : values.reduce(math.min);
    var hi = values.isEmpty ? spec.max : values.reduce(math.max);
    final span = math.max((hi - lo) * 1.3, spec.minSpan);
    final mid = (hi + lo) / 2;
    lo = mid - span / 2;
    hi = mid + span / 2;
    if (lo < spec.min) {
      lo = spec.min;
      hi = lo + span;
    }

    double y(double v) => area.bottom - (v - lo) / (hi - lo) * area.height;
    double x(int i) =>
        area.right - (history.length - 1 - i) / (window - 1) * area.width;

    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = lo + (hi - lo) * i / 4;
      canvas.drawLine(Offset(area.left, y(v)), Offset(area.right, y(v)), grid);
      _label(
        canvas,
        v.toStringAsFixed(hi - lo < 10 ? 1 : 0),
        Offset(leftPad / 2, y(v)),
      );
    }
    _label(canvas, '-60 dtk', Offset(area.left + 20, size.height - 6));
    _label(canvas, 'sekarang', Offset(area.right - 22, size.height - 6));

    // garis batas putus-putus, hanya yang masuk rentang tampilan
    void limit(double? v, Color color) {
      if (v == null || v < lo || v > hi) return;
      for (var dx = area.left; dx < area.right; dx += 9) {
        canvas.drawLine(
          Offset(dx, y(v)),
          Offset(math.min(dx + 5, area.right), y(v)),
          Paint()
            ..color = color
            ..strokeWidth = 1.2,
        );
      }
    }

    limit(spec.warnHigh, _amber);
    limit(spec.warnLow, _amber);
    limit(spec.dangerHigh, _red);
    limit(spec.dangerLow, _red);

    final line = Path();
    var drawing = false;
    for (var i = 0; i < history.length; i++) {
      final v = history[i];
      if (v == null) {
        drawing = false;
        continue;
      }
      if (drawing) {
        line.lineTo(x(i), y(v));
      } else {
        line.moveTo(x(i), y(v));
        drawing = true;
      }
    }
    canvas.save();
    canvas.clipRect(area);
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.blueAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    if (history.isNotEmpty && history.last != null) {
      canvas.drawCircle(
        Offset(area.right - 1, y(history.last!)),
        3.5,
        Paint()..color = AppColors.blueAccent,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => true;
}

/// Dasar untuk tampilan selain jarum. Semua digambar di bidang 260 x 190.
abstract class _ValuePainter extends CustomPainter {
  _ValuePainter(this.spec, this.value);

  final SensorSpec spec;
  final double? value;

  /// Posisi nilai dalam rentang, 0..1.
  double get fraction {
    final v = value;
    if (v == null) return 0;
    return ((v - spec.min) / (spec.max - spec.min)).clamp(0.0, 1.0).toDouble();
  }

  Color zoneColor(double v) => switch (spec.zoneOf(v)) {
    SensorZone.normal => AppColors.blueAccent,
    SensorZone.waspada => _amber,
    SensorZone.bahaya => _red,
  };

  Color get color =>
      value == null ? const Color(0xFFD5D5DD) : zoneColor(value!);

  static const track = Color(0xFFEDEDF2);

  Paint fill(Color c) => Paint()..color = c;

  Paint stroke(Color c, double width) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  void box(Canvas canvas, Rect rect, double radius, Paint paint) => canvas
      .drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)), paint);

  @override
  bool shouldRepaint(covariant _ValuePainter old) =>
      old.value != value || old.spec != spec;
}

/// Suhu: termometer.
class _ThermometerPainter extends _ValuePainter {
  _ThermometerPainter(super.spec, super.value);

  @override
  void paint(Canvas canvas, Size size) {
    const x = 130.0, top = 12.0, bottom = 148.0;
    double y(double f) => bottom - (bottom - top) * f;

    box(
      canvas,
      const Rect.fromLTRB(x - 13, top - 8, x + 13, bottom + 12),
      13,
      fill(_ValuePainter.track),
    );
    canvas.drawCircle(const Offset(x, 164), 24, fill(_ValuePainter.track));
    canvas.drawCircle(const Offset(x, 164), 17, fill(color));
    box(canvas, Rect.fromLTRB(x - 7, y(fraction), x + 7, 164), 7, fill(color));

    for (var i = 0; i <= 4; i++) {
      final v = spec.min + (spec.max - spec.min) * i / 4;
      final yy = y(i / 4);
      canvas.drawLine(
        Offset(x + 18, yy),
        Offset(x + 28, yy),
        stroke(AppColors.secondary, 1.2),
      );
      _label(canvas, '${v.toStringAsFixed(0)}°', Offset(x + 46, yy));
    }
    final danger = spec.dangerHigh ?? spec.warnHigh;
    if (danger != null) {
      final yy = y((danger - spec.min) / (spec.max - spec.min));
      canvas.drawLine(
        Offset(x - 30, yy),
        Offset(x - 16, yy),
        stroke(_red, 2.5),
      );
      _label(canvas, 'batas', Offset(x - 50, yy));
    }
  }
}

/// Tegangan: aki dengan skala volt di bawahnya.
class _BatteryPainter extends _ValuePainter {
  _BatteryPainter(super.spec, super.value);

  @override
  void paint(Canvas canvas, Size size) {
    box(canvas, const Rect.fromLTRB(62, 18, 92, 34), 3, fill(AppColors.black));
    box(
      canvas,
      const Rect.fromLTRB(168, 18, 198, 34),
      3,
      fill(AppColors.black),
    );
    const body = Rect.fromLTRB(45, 32, 215, 130);
    box(canvas, body, 12, fill(color.withOpacity(0.14)));
    box(canvas, body, 12, stroke(color, 4));
    // tanda - dan +
    canvas.drawLine(
      const Offset(68, 60),
      const Offset(86, 60),
      stroke(color, 4),
    );
    canvas.drawLine(
      const Offset(174, 60),
      const Offset(192, 60),
      stroke(color, 4),
    );
    canvas.drawLine(
      const Offset(183, 51),
      const Offset(183, 69),
      stroke(color, 4),
    );
    // petir
    canvas.drawPath(
      Path()..addPolygon(const [
        Offset(136, 58),
        Offset(114, 90),
        Offset(128, 90),
        Offset(122, 114),
        Offset(148, 80),
        Offset(132, 80),
      ], true),
      fill(color),
    );

    // skala 8 - 16 V dengan warna zona
    const left = 30.0, right = 230.0, yy = 160.0;
    double x(double v) =>
        left + (right - left) * (v - spec.min) / (spec.max - spec.min);
    for (var v = spec.min; v < spec.max; v += 0.1) {
      canvas.drawLine(
        Offset(x(v), yy),
        Offset(x(v + 0.1), yy),
        Paint()
          ..color = zoneColor(v + 0.05)
          ..strokeWidth = 7,
      );
    }
    for (var v = spec.min; v <= spec.max; v += 2) {
      _label(canvas, v.toStringAsFixed(0), Offset(x(v), yy + 16));
    }
    if (value != null) {
      final xx = x(spec.min + (spec.max - spec.min) * fraction);
      canvas.drawPath(
        Path()..addPolygon([
          Offset(xx, yy - 5),
          Offset(xx - 7, yy - 17),
          Offset(xx + 7, yy - 17),
        ], true),
        fill(AppColors.black),
      );
    }
  }
}

/// Beban mesin: balok bertingkat.
class _LoadPainter extends _ValuePainter {
  _LoadPainter(super.spec, super.value);

  @override
  void paint(Canvas canvas, Size size) {
    const count = 12, width = 15.0, gap = 5.0, base = 165.0;
    final lit = (fraction * count).round();
    for (var i = 0; i < count; i++) {
      final x = 12.0 + i * (width + gap);
      final height = 30.0 + i * 11;
      final level = spec.min + (spec.max - spec.min) * (i + 1) / count;
      box(
        canvas,
        Rect.fromLTRB(x, base - height, x + width, base),
        4,
        fill(i < lit ? zoneColor(level) : _ValuePainter.track),
      );
    }
    _label(canvas, 'ringan', const Offset(30, 178));
    _label(canvas, 'berat', const Offset(232, 178));
  }
}

/// Bukaan gas: katup throttle. Tegak = tertutup, mendatar = terbuka penuh.
class _ThrottlePainter extends _ValuePainter {
  _ThrottlePainter(super.spec, super.value);

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(130, 95);
    final wall = stroke(AppColors.black, 6);
    canvas.drawLine(const Offset(30, 30), const Offset(230, 30), wall);
    canvas.drawLine(const Offset(30, 160), const Offset(230, 160), wall);

    // udara mengalir, makin jelas saat katup makin terbuka
    final air = stroke(
      AppColors.blueAccent.withOpacity(0.15 + 0.75 * fraction),
      3,
    );
    for (final y in [58.0, 95.0, 132.0]) {
      for (final x in [42.0, 192.0]) {
        canvas.drawLine(Offset(x, y), Offset(x + 24, y), air);
        canvas.drawLine(Offset(x + 24, y), Offset(x + 16, y - 6), air);
        canvas.drawLine(Offset(x + 24, y), Offset(x + 16, y + 6), air);
      }
    }

    final angle = math.pi / 2 * (1 - fraction);
    final arm = Offset(math.cos(angle), math.sin(angle)) * 60;
    canvas.drawLine(c - arm, c + arm, stroke(color, 9));
    canvas.drawCircle(c, 9, fill(AppColors.black));
    _label(canvas, 'udara masuk', const Offset(60, 178));
    _label(canvas, 'ke mesin', const Offset(206, 178));
  }
}

/// Aliran udara (MAF): garis angin yang menyala sesuai besar aliran.
class _AirflowPainter extends _ValuePainter {
  _AirflowPainter(super.spec, super.value);

  @override
  void paint(Canvas canvas, Size size) {
    const count = 7;
    // skala akar supaya aliran kecil saat idle tetap terlihat
    final lit = (math.sqrt(fraction) * count).ceil();
    for (var i = 0; i < count; i++) {
      final x = 24.0 + i * 31;
      canvas.drawPath(
        Path()
          ..moveTo(x, 50)
          ..lineTo(x + 26, 95)
          ..lineTo(x, 140),
        stroke(i < lit ? color : _ValuePainter.track, 11)
          ..strokeJoin = StrokeJoin.round,
      );
    }
    _label(canvas, 'sedikit', const Offset(34, 170));
    _label(canvas, 'banyak', const Offset(226, 170));
  }
}
