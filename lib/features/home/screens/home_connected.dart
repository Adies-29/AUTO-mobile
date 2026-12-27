import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/home/utils/telemetry_data.dart';
import 'package:auto/features/home/widgets/home_app_bar.dart';
import 'package:auto/features/settings/widgets/detail_mobil.dart';
import 'package:auto/features/settings/widgets/history_scan.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';
import 'package:auto/features/shared/widgets/obd_sync_status_badge.dart';
import 'package:auto/features/shared/widgets/service_reminder.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/services.dart';

class HomeConnectedScreen extends StatefulWidget {
  final String carName;
  final bool isConnected;
  final VoidCallback? onProfileTap;
  final VoidCallback? onCarDetailTap;
  final VoidCallback? onDisconnectTap;

  const HomeConnectedScreen({
    super.key,
    this.carName = 'Toyota Avanza',
    this.isConnected = true,
    this.onProfileTap,
    this.onCarDetailTap,
    this.onDisconnectTap,
  });

  @override
  State<HomeConnectedScreen> createState() => _HomeConnectedScreenState();
}

class _HomeConnectedScreenState extends State<HomeConnectedScreen> {
  static const Duration _snackBarDebounce = Duration(seconds: 8);

  DiagnosticsProvider? _diagnosticsProvider;
  int _lastSeenAlertSeq = 0;
  String? _lastNotifiedAlertId;
  DateTime? _lastSnackBarAt;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextDiagnostics = context.read<DiagnosticsProvider>();
    if (_diagnosticsProvider != nextDiagnostics) {
      _diagnosticsProvider?.removeListener(_onDiagnosticsChanged);
      _diagnosticsProvider = nextDiagnostics;
      _lastSeenAlertSeq = nextDiagnostics.realtimeAlertSequence;
      nextDiagnostics.addListener(_onDiagnosticsChanged);
    }
  }

  @override
  void dispose() {
    _diagnosticsProvider?.removeListener(_onDiagnosticsChanged);
    super.dispose();
  }

  void _onDiagnosticsChanged() {
    final diagnostics = _diagnosticsProvider;
    if (diagnostics == null || !mounted) return;
    if (diagnostics.realtimeAlertSequence == _lastSeenAlertSeq) return;

    _lastSeenAlertSeq = diagnostics.realtimeAlertSequence;
    final alert = diagnostics.latestRealtimeAlert;
    if (alert == null) return;

    final now = DateTime.now();
    final withinCooldown =
        _lastSnackBarAt != null &&
        now.difference(_lastSnackBarAt!) < _snackBarDebounce;
    if (withinCooldown ||
        (alert.id.isNotEmpty && alert.id == _lastNotifiedAlertId)) {
      return;
    }

    _lastNotifiedAlertId = alert.id;
    _lastSnackBarAt = now;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final activeVehicle = context.read<VehiclesProvider>().activeVehicle;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: alert.isCriticalOrHigh
                ? AppColors.anomali
                : const Color(0xFFB45309),
            dismissDirection: DismissDirection.horizontal,
            content: Text(
              '${alert.severity}: ${alert.title}',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w600,
              ),
            ),
            action: SnackBarAction(
              label: 'Riwayat',
              textColor: AppColors.white,
              onPressed: () {
                if (!mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => HistoryScanScreen(vehicle: activeVehicle),
                  ),
                );
              },
            ),
          ),
        );
    });
  }

  Future<void> _handleDisconnect(BuildContext context) async {
    final obd = context.read<ObdConnectionProvider>();
    final carStatus = context.read<CarStatusProvider>();
    await obd.disconnect();
    carStatus.updateCarStatus(
      hasError: false,
      dtcList: const [],
      isConnected: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final obd = context.watch<ObdConnectionProvider>();
    final vehiclesProvider = context.watch<VehiclesProvider>();
    final diagnostics = context.watch<DiagnosticsProvider>();
    final activeVehicle = vehiclesProvider.activeVehicle;
    final resolvedCarName = activeVehicle?.displayName ?? widget.carName;
    final telemetry = obd.latestTelemetry;

    final unacknowledgedCount = diagnostics.unacknowledgedAlertsCount;
    final latestAlert =
        diagnostics.latestUnacknowledgedAlert ??
        diagnostics.latestRealtimeAlert;
    final hasHealthAlert =
        (activeVehicle?.isWarningHealth ?? false) ||
        (activeVehicle?.isCriticalHealth ?? false);
    final hasWarning =
        obd.hasCoolantWarning || hasHealthAlert || unacknowledgedCount > 0;

    final speedStr = telemetry?.vehicleSpeedKmh != null
        ? telemetry!.vehicleSpeedKmh!.toStringAsFixed(0)
        : '--';
    final rpmStr = telemetry?.engineRpm != null
        ? telemetry!.engineRpm!.toStringAsFixed(0)
        : '--';
    final coolantStr = telemetry?.coolantTempC != null
        ? telemetry!.coolantTempC!.toStringAsFixed(0)
        : '--';
    final voltageStr = telemetry?.controlModuleVoltageV != null
        ? '${telemetry!.controlModuleVoltageV!.toStringAsFixed(1)} v'
        : '--';
    final loadStr = telemetry?.engineLoadPct != null
        ? telemetry!.engineLoadPct!.toStringAsFixed(0)
        : '--';
    final throttleStr = telemetry?.throttlePositionPct != null
        ? telemetry!.throttlePositionPct!.toStringAsFixed(0)
        : '--';
    final mafStr = telemetry?.massAirFlowGps != null
        ? telemetry!.massAirFlowGps!.toStringAsFixed(1)
        : '--';

    return SingleChildScrollView(
      clipBehavior: Clip.none,
      padding: const EdgeInsets.only(top: 16, bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DashboardTopBar(onProfileTap: widget.onProfileTap),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [const ObdSyncStatusBadge(), const ServiceReminderBell()],
          ),
          const SizedBox(height: 4),
          _CarShowcase(oilHealth: activeVehicle?.healthScore),
          const SizedBox(height: 10),
          CarInfoCard(
            carName: resolvedCarName,
            hasWarning: hasWarning,
            hasCoolantWarning: obd.hasCoolantWarning,
            healthScore: activeVehicle?.healthScore,
            healthStatus: activeVehicle?.healthStatus,
            unacknowledgedAlertsCount: unacknowledgedCount,
            alertSeverity: latestAlert?.severity,
            isRefreshingHealth: vehiclesProvider.isLoading,
            onDetailTap:
                widget.onCarDetailTap ??
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          DetailMobilScreen(vehicle: activeVehicle),
                    ),
                  );
                },
          ),
          if (latestAlert != null || obd.hasCoolantWarning) ...[
            const SizedBox(height: 12),
            _RealtimeAnomalyBanner(
              alert: latestAlert,
              coolantTempC: telemetry?.coolantTempC,
              isOfflineSync: obd.syncStatus.name != 'syncedLive',
              onHistoryTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => HistoryScanScreen(vehicle: activeVehicle),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 16),
          _TelemetryRowOne(
            left: [
              TelemetryItem(value: speedStr, label: 'SPEED KM/J'),
              TelemetryItem(value: rpmStr, label: 'RPM'),
            ],
            right: [
              TelemetryItem(
                value: coolantStr,
                label: 'SUHU',
                isTemperature: true,
              ),
              TelemetryItem(value: voltageStr, label: 'VOLTASE'),
            ],
          ),
          const SizedBox(height: 11),
          _TelemetryWideCard(
            items: [
              TelemetryItem(value: loadStr, unit: '%', label: 'ENGINE LOAD'),
              TelemetryItem(value: throttleStr, unit: '%', label: 'THROTTLE'),
              TelemetryItem(value: mafStr, unit: 'g/s', label: 'MAF'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: () => ObdConfigSheet.showRawLogModal(context),
                    icon: const Icon(Icons.terminal, size: 18),
                    label: const Text('Raw Log'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.black,
                      side: BorderSide(color: Colors.grey[300]!),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed:
                        widget.onDisconnectTap ??
                        () => _handleDisconnect(context),
                    icon: const Icon(Icons.link_off, size: 18),
                    label: const Text('Putuskan Koneksi'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.anomali,
                      foregroundColor: AppColors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CarShowcase extends StatefulWidget {
  const _CarShowcase({this.oilHealth});

  /// 0-100. null = data belum tersedia.
  final double? oilHealth;

  @override
  State<_CarShowcase> createState() => _CarShowcaseState();
}

class _CarShowcaseState extends State<_CarShowcase>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  // Tahapan masuk: podium -> mobil -> ring -> HUD.
  late final Animation<double> _podiumFade = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
  );
  late final Animation<double> _carAnim = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.15, 0.65, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _ringFade = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.30, 0.75, curve: Curves.easeOut),
  );

  /// Nilai yang dianimasikan (0-100). Dipakai ring DAN angka persentase,
  /// jadi keduanya selalu sinkron dari satu sumber: widget.oilHealth.
  late Animation<double> _value;

  bool _didInit = false;
  bool _reduceMotion = false;

  double get _target => (widget.oilHealth ?? 0).clamp(0.0, 100.0).toDouble();

  Animation<double> _buildValue(double from, double to) => Tween<double>(
    begin: from,
    end: to,
  ).animate(CurvedAnimation(parent: _progress, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    _value = _buildValue(0, _target);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;

    _reduceMotion = MediaQuery.of(context).disableAnimations;
    if (_reduceMotion) {
      _intro.value = 1;
      _value = AlwaysStoppedAnimation<double>(_target);
      return;
    }

    _intro.forward();
    // Ring baru terisi setelah podium dan mobil muncul.
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted && !_progress.isAnimating && _progress.value == 0) {
        _progress.forward();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _CarShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.oilHealth == widget.oilHealth) return;

    final current = _value.value;
    if (_reduceMotion) {
      _value = AlwaysStoppedAnimation<double>(_target);
    } else {
      // Interpolasi dari nilai yang sedang tampil, tanpa lompatan.
      _value = _buildValue(current, _target);
      _progress.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = _OilStatus.of(widget.oilHealth);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = (w * 0.55 + 50).clamp(190.0, 270.0).toDouble();
        final g = _Geo.fromSize(Size(w, h));
        final indicatorW = (w * 0.52).clamp(180.0, 240.0).toDouble();

        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 1. Podium (statis setelah fade-in).
              Positioned.fill(
                child: FadeTransition(
                  opacity: _podiumFade,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _PodiumPainter(statusColor: status.color),
                    ),
                  ),
                ),
              ),
              // 2. Ring monitoring, setengah belakang.
              Positioned.fill(
                child: FadeTransition(
                  opacity: _ringFade,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _RingPainter(
                        value: _value,
                        color: status.color,
                        front: false,
                      ),
                    ),
                  ),
                ),
              ),
              // 3. Bayangan mobil.
              Positioned.fill(
                child: FadeTransition(
                  opacity: _carAnim,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: const _CarShadowPainter()),
                  ),
                ),
              ),
              // 4. Mobil: ban menyentuh permukaan podium.
              Positioned(
                left: (w - g.carW) / 2,
                bottom: h - g.carBaseY,
                width: g.carW,
                child: AnimatedBuilder(
                  animation: _carAnim,
                  child: Image.asset(
                    'assets/images/avanza.png',
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomCenter,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox(
                          height: 100,
                          child: Icon(
                            Icons.directions_car,
                            size: 100,
                            color: Colors.grey,
                          ),
                        ),
                  ),
                  builder: (context, child) => Opacity(
                    opacity: _carAnim.value,
                    child: Transform.translate(
                      offset: Offset(0, (1 - _carAnim.value) * 14),
                      child: child,
                    ),
                  ),
                ),
              ),
              // 5. Ring monitoring, setengah depan + bibir podium.
              Positioned.fill(
                child: FadeTransition(
                  opacity: _ringFade,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _RingPainter(
                        value: _value,
                        color: status.color,
                        front: true,
                      ),
                    ),
                  ),
                ),
              ),
              // 6. Oil Health Indicator, menempel di bibir depan podium.
              Positioned(
                left: (w - indicatorW) / 2,
                bottom: 4,
                width: indicatorW,
                height: 72,
                child: _OilHealthModule(
                  oilHealth: widget.oilHealth,
                  value: _value,
                  status: status,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Status & geometri
// ---------------------------------------------------------------------------

class _OilStatus {
  const _OilStatus(this.color, this.label);
  final Color color;
  final String label;

  factory _OilStatus.of(double? v) {
    if (v == null) {
      return const _OilStatus(AppColors.statusGrey, 'Belum tersedia');
    }
    if (v >= 80) return const _OilStatus(Color(0xFF32B56A), 'Baik');
    if (v >= 50) return const _OilStatus(Color(0xFFE99A22), 'Perlu Perhatian');
    if (v >= 25) return const _OilStatus(Color(0xFFE56B32), 'Kurang Baik');
    return const _OilStatus(Color(0xFFE53935), 'Kritis');
  }
}

/// Satu sumber geometri untuk semua lapisan, dihitung dari ukuran showcase.
class _Geo {
  const _Geo._(this.cx, this.cy, this.rx, this.ry, this.t);

  factory _Geo.fromSize(Size s) {
    final rx = s.width * 0.94 / 2; // lebar podium 94% showcase
    final ry = rx * 0.30; // kompresi perspektif (elips)
    final t = (s.width * 0.045).clamp(14.0, 22.0).toDouble(); // tebal podium
    final cy = (s.height - 14) - t - ry;
    return _Geo._(s.width / 2, cy, rx, ry, t);
  }

  final double cx, cy, rx, ry, t;

  static const double ringInset = 9;

  /// Permukaan atas podium.
  Rect get top =>
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2);

  /// Lebar gambar mobil. Sesuaikan 0.80 bila mobil terasa kecil/besar.
  double get carW => rx * 2 * 0.80;

  /// Garis kontak ban. Naikkan/turunkan 0.24 bila asset punya ruang
  /// transparan di bawah mobil.
  double get carBaseY => cy + ry * 0.24;
}

// ---------------------------------------------------------------------------
// Podium: ambient, bayangan, badan, permukaan, ring dalam
// ---------------------------------------------------------------------------

class _PodiumPainter extends CustomPainter {
  const _PodiumPainter({required this.statusColor});
  final Color statusColor;

  @override
  void paint(Canvas canvas, Size size) {
    final g = _Geo.fromSize(size);
    final top = g.top;

    // Cahaya ambient tipis dengan warna status.
    final glow = Rect.fromCenter(
      center: Offset(g.cx, g.cy - g.ry * 0.2),
      width: g.rx * 2.3,
      height: g.ry * 3.2,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            statusColor.withValues(alpha: 0.07),
            statusColor.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );

    // Bayangan jatuh di bawah podium.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(g.cx, g.cy + g.t + 6),
        width: g.rx * 2 * 0.98,
        height: g.ry * 2 * 0.9,
      ),
      Paint()
        ..color = const Color(0x29000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // Badan podium (silinder): elips bawah + persegi + ...
    final bottomOval = top.shift(Offset(0, g.t));
    final side = Path.combine(
      PathOperation.union,
      Path()..addOval(bottomOval),
      Path()..addRect(Rect.fromLTRB(top.left, g.cy, top.right, g.cy + g.t)),
    );
    canvas.drawPath(
      side,
      Paint()
        ..shader =
            const LinearGradient(
              colors: [
                Color(0xFFD5D8DB),
                Color(0xFFF2F3F4),
                Color(0xFFFFFFFF),
                Color(0xFFE3E5E7),
                Color(0xFFC7CACD),
              ],
              stops: [0.0, 0.18, 0.45, 0.8, 1.0],
            ).createShader(
              Rect.fromLTRB(top.left, g.cy, top.right, g.cy + g.t + g.ry),
            ),
    );
    // Garis tipis di tepi bawah bagian depan.
    canvas.drawArc(
      bottomOval,
      0,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x1A000000),
    );

    // Permukaan atas: keramik putih matte.
    canvas.drawOval(
      top,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.35),
          radius: 0.95,
          colors: [Color(0xFFFFFFFF), Color(0xFFF4F5F6), Color(0xFFE8EAEC)],
          stops: [0.0, 0.65, 1.0],
        ).createShader(top),
    );
    // Bevel: terang di atas, abu tipis di bawah.
    canvas.drawOval(
      top.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0x66B0B5BA)],
        ).createShader(top),
    );

    // Ring dalam (recessed) yang membingkai area ban.
    final inner = Rect.fromCenter(
      center: Offset(g.cx, g.cy + g.ry * 0.06),
      width: g.rx * 2 * 0.70,
      height: g.ry * 2 * 0.70,
    );
    canvas.drawOval(
      inner,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFF2F3F4)],
        ).createShader(inner),
    );
    canvas.drawOval(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = const Color(0xFFEDEFF0),
    );
    canvas.drawArc(
      inner.inflate(4),
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x1F000000),
    );
    canvas.drawArc(
      inner.inflate(4),
      0,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFFFFFFF),
    );
    canvas.drawOval(
      inner.deflate(4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFC9CED2),
            Color(0xFFFFFFFF),
            Color(0xFFC9CED2),
            Color(0xFFFFFFFF),
            Color(0xFFC9CED2),
          ],
        ).createShader(inner),
    );
  }

  @override
  bool shouldRepaint(covariant _PodiumPainter old) =>
      old.statusColor != statusColor;
}

// ---------------------------------------------------------------------------
// Ring monitoring di tepi podium. Dua instance: belakang dan depan mobil.
// Progres mulai dari kiri, searah jarum jam.
// ---------------------------------------------------------------------------

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.front})
    : super(repaint: value);

  final Animation<double> value;
  final Color color;
  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    const pi = math.pi;
    final g = _Geo.fromSize(size);
    final rect = g.top.deflate(_Geo.ringInset);

    // Sudut tak terbungkus: belakang = [pi, 2pi], depan = [2pi, 3pi].
    final halfStart = front ? 2 * pi : pi;
    final halfEnd = halfStart + pi;

    // Jalur dasar abu-putih.
    canvas.drawArc(
      rect,
      halfStart,
      pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE4E6E8),
    );

    final v = value.value.clamp(0.0, 100.0);
    final sweep = 2 * pi * v / 100;
    final a = pi; // titik awal: kiri
    final b = pi + sweep;
    final s = math.max(a, halfStart);
    final e = math.min(b, halfEnd);

    if (e > s) {
      // Glow tipis dan terkendali.
      canvas.drawArc(
        rect,
        s,
        e - s,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.butt
          ..color = color.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawArc(
        rect,
        s,
        e - s,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }

    // Penanda ujung progres, digambar di setengah yang memuatnya.
    if (sweep > 0.02 && (b <= 2 * pi) != front) {
      final p = Offset(
        rect.center.dx + rect.width / 2 * math.cos(b),
        rect.center.dy + rect.height / 2 * math.sin(b),
      );
      canvas.drawCircle(p, 4.5, Paint()..color = const Color(0xFFFFFFFF));
      canvas.drawCircle(
        p,
        4.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
    }

    // Highlight bibir depan podium.
    if (front) {
      canvas.drawArc(
        g.top,
        0,
        pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xF2FFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.front != front;
}

// ---------------------------------------------------------------------------
// Bayangan mobil di permukaan podium.
// ---------------------------------------------------------------------------

class _CarShadowPainter extends CustomPainter {
  const _CarShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final g = _Geo.fromSize(size);
    final c = Offset(g.cx, g.carBaseY);

    canvas.drawOval(
      Rect.fromCenter(center: c, width: g.carW * 0.90, height: 20),
      Paint()
        ..color = const Color(0x38000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawOval(
      Rect.fromCenter(center: c, width: g.carW * 0.72, height: 7),
      Paint()
        ..color = const Color(0x59000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(covariant _CarShadowPainter old) => false;
}

// ---------------------------------------------------------------------------
// Modul Oil Health Indicator.
// ---------------------------------------------------------------------------

class _OilHealthModule extends StatelessWidget {
  const _OilHealthModule({
    required this.oilHealth,
    required this.value,
    required this.status,
  });

  final double? oilHealth;
  final Animation<double> value;
  final _OilStatus status;

  @override
  Widget build(BuildContext context) {
    final hasValue = oilHealth != null;

    return Semantics(
      container: true,
      label: hasValue
          ? 'Kesehatan oli, estimasi ${oilHealth!.round()} persen, ${status.label}'
          : 'Kesehatan oli belum tersedia',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.border),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFF7F8F8)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: status.color.withValues(alpha: 0.12),
              ),
              child: Icon(
                Icons.water_drop_rounded,
                size: 20,
                color: status.color,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kesehatan Oli',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.secondary,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        AnimatedBuilder(
                          animation: value,
                          builder: (context, _) => Text(
                            hasValue ? '${value.value.round()}%' : '--',
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 28,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status.label,
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: status.color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CarInfoCard extends StatelessWidget {
  const CarInfoCard({
    required this.carName,
    this.hasWarning = false,
    this.hasCoolantWarning = false,
    this.healthScore,
    this.healthStatus,
    this.unacknowledgedAlertsCount = 0,
    this.alertSeverity,
    this.isRefreshingHealth = false,
    this.onDetailTap,
    super.key,
  });

  final String carName;
  final bool hasWarning;
  final bool hasCoolantWarning;
  final double? healthScore;
  final String? healthStatus;
  final int unacknowledgedAlertsCount;
  final String? alertSeverity;
  final bool isRefreshingHealth;
  final VoidCallback? onDetailTap;

  @override
  Widget build(BuildContext context) {
    final normalizedStatus = _resolveHealthStatus(healthStatus, healthScore);
    final normalizedAlertSeverity = alertSeverity?.trim().toUpperCase();
    final isCritical =
        normalizedStatus == 'CRITICAL' ||
        hasCoolantWarning ||
        normalizedAlertSeverity == 'CRITICAL';
    final isWarning =
        normalizedStatus == 'WARNING' ||
        normalizedAlertSeverity == 'HIGH' ||
        (!isCritical && unacknowledgedAlertsCount > 0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 5,
            spreadRadius: 1,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  carName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ),
              if (healthScore != null && healthStatus != null) ...[
                const SizedBox(width: 8),
                _HealthScoreBadge(
                  score: healthScore!,
                  status: normalizedStatus,
                  isRefreshing: isRefreshingHealth,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _StatusRow(
                  hasWarning: hasWarning,
                  isCritical: isCritical,
                  isWarning: isWarning,
                  hasCoolantWarning: hasCoolantWarning,
                  unacknowledgedAlertsCount: unacknowledgedAlertsCount,
                  alertSeverity: normalizedAlertSeverity,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap:
                    onDetailTap ??
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const DetailMobilScreen(),
                        ),
                      );
                    },
                behavior: HitTestBehavior.opaque,
                child: const Text(
                  'Lihat detail mobil →',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0x80000000),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HealthScoreBadge extends StatelessWidget {
  const _HealthScoreBadge({
    required this.score,
    required this.status,
    required this.isRefreshing,
  });

  final double score;
  final String status;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context) {
    final isCritical = status == 'CRITICAL';
    final isWarning = status == 'WARNING';
    final accentColor = isCritical
        ? AppColors.anomali
        : isWarning
        ? const Color(0xFFB45309)
        : AppColors.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: 0.22)),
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
          if (isRefreshing) ...[
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: accentColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'Kondisi Mobil ${score.toStringAsFixed(0)}%',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.hasWarning,
    required this.isCritical,
    required this.isWarning,
    required this.hasCoolantWarning,
    required this.unacknowledgedAlertsCount,
    required this.alertSeverity,
  });

  final bool hasWarning;
  final bool isCritical;
  final bool isWarning;
  final bool hasCoolantWarning;
  final int unacknowledgedAlertsCount;
  final String? alertSeverity;

  @override
  Widget build(BuildContext context) {
    final iconColor = isCritical
        ? AppColors.anomali
        : (isWarning || hasWarning)
        ? const Color(0xFFF59E0B)
        : AppColors.success;
    final titleColor = isCritical
        ? AppColors.anomali
        : (isWarning || hasWarning)
        ? const Color(0xFFB45309)
        : AppColors.black;

    String title = 'Status normal';
    String subtitle = 'Telemetri OBD-II aktif membaca sensor';
    if (hasCoolantWarning) {
      title = 'Suhu Mesin Tinggi';
      subtitle = 'Periksa sistem pendingin segera';
    } else if (alertSeverity == 'CRITICAL') {
      title = 'Masalah Kritis Aktif';
      subtitle = 'Severity CRITICAL perlu ditinjau';
    } else if (alertSeverity == 'HIGH') {
      title = 'Peringatan Tinggi Aktif';
      subtitle = 'Severity HIGH perlu ditinjau';
    } else if (unacknowledgedAlertsCount > 0) {
      title = 'Peringatan Anomali Aktif ($unacknowledgedAlertsCount)';
      subtitle = 'Ada peringatan real-time belum ditinjau';
    } else if (isCritical) {
      title = 'Kesehatan Mesin Kritis';
      subtitle = 'Segera periksa diagnostik & servis';
    } else if (isWarning) {
      title = 'Perlu Perhatian';
      subtitle = 'Skor kesehatan kendaraan menurun';
    }

    return Row(
      children: [
        Icon(
          (hasWarning || isCritical || isWarning)
              ? Icons.warning_amber_rounded
              : Icons.check_circle,
          size: 25,
          color: iconColor,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: titleColor,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Color(0x80000000),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _resolveHealthStatus(String? healthStatus, double? healthScore) {
  final normalizedStatus = healthStatus?.trim().toUpperCase();
  if (normalizedStatus == 'CRITICAL' || normalizedStatus == 'WARNING') {
    return normalizedStatus!;
  }

  if (healthScore != null) {
    if (healthScore < 70) return 'CRITICAL';
    if (healthScore < 90) return 'WARNING';
  }

  return 'NORMAL';
}

class _RealtimeAnomalyBanner extends StatefulWidget {
  const _RealtimeAnomalyBanner({
    required this.alert,
    required this.coolantTempC,
    required this.isOfflineSync,
    required this.onHistoryTap,
  });

  final AnomalyAlertRecord? alert;
  final double? coolantTempC;
  final bool isOfflineSync;
  final VoidCallback onHistoryTap;

  @override
  State<_RealtimeAnomalyBanner> createState() => _RealtimeAnomalyBannerState();
}

class _RealtimeAnomalyBannerState extends State<_RealtimeAnomalyBanner>
    with TickerProviderStateMixin {
  static const Duration _autoCollapse = Duration(seconds: 5);
  static const Duration _criticalReminder = Duration(seconds: 45);

  late final AnimationController _ping;
  late final AnimationController _expand = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1, // mulai dalam keadaan terbuka
  );
  late final AnimationController _countdown = AnimationController(
    vsync: this,
    duration: _autoCollapse,
  );
  late final Animation<double> _expandCurve = CurvedAnimation(
    parent: _expand,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  Timer? _reminder;
  bool _expanded = true;
  bool _auto = true; // true = hitung mundur menutup sedang berjalan
  bool _reduceMotion = false;

  // ---- Penentu level & identitas alert -----------------------------------

  static bool _criticalOf(_RealtimeAnomalyBanner w) =>
      w.alert?.isCriticalOrHigh ??
      (w.coolantTempC != null && w.coolantTempC! >= 105);

  static String _keyOf(_RealtimeAnomalyBanner w) {
    final a = w.alert;
    if (a == null) return 'coolant';
    return a.id.isNotEmpty ? a.id : a.title;
  }

  bool get _isCritical => _criticalOf(widget);

  Duration get _pingDuration => _isCritical
      ? const Duration(milliseconds: 1600)
      : const Duration(milliseconds: 3200);

  // ---- Lifecycle ---------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _ping = AnimationController(vsync: this, duration: _pingDuration);

    _countdown.addStatusListener((status) {
      // Selesai menghitung mundur -> tutup, kecuali sudah dibatalkan.
      if (status == AnimationStatus.dismissed && _auto && _expanded) {
        _collapse();
      }
    });

    _countdown.reverse(from: 1.0);
    if (_isCritical) HapticFeedback.mediumImpact();
    _syncReminder();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
    _expand.duration = _reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 280);
    _syncPing();
  }

  @override
  void didUpdateWidget(covariant _RealtimeAnomalyBanner oldWidget) {
    super.didUpdateWidget(oldWidget);

    final wasCritical = _criticalOf(oldWidget);
    final nowCritical = _isCritical;
    final keyChanged = _keyOf(oldWidget) != _keyOf(widget);

    // Muncul lagi hanya untuk alert BARU atau eskalasi ke kritis,
    // bukan di setiap update telemetri.
    if (keyChanged || (nowCritical && !wasCritical)) {
      _showAuto(haptic: nowCritical);
    }
    if (nowCritical != wasCritical) {
      _syncPing();
      _syncReminder();
    }
  }

  @override
  void dispose() {
    _reminder?.cancel();
    _ping.dispose();
    _expand.dispose();
    _countdown.dispose();
    super.dispose();
  }

  // ---- Aksi buka / tutup -------------------------------------------------

  /// Buka lalu tutup otomatis setelah 5 detik.
  void _showAuto({bool haptic = false}) {
    if (haptic) HapticFeedback.mediumImpact();
    setState(() {
      _expanded = true;
      _auto = true;
    });
    _expand.forward();
    _countdown.reverse(from: 1.0);
  }

  void _collapse() {
    _auto = false;
    _countdown.stop();
    setState(() => _expanded = false);
    _expand.reverse();
  }

  /// Dibuka manual oleh user: tidak menutup sendiri.
  void _pinOpen() {
    _auto = false;
    _countdown.stop();
    setState(() => _expanded = true);
    _expand.forward();
  }

  void _toggle() => _expanded ? _collapse() : _pinOpen();

  void _syncReminder() {
    _reminder?.cancel();
    _reminder = null;
    if (!_isCritical) return;
    _reminder = Timer.periodic(_criticalReminder, (_) {
      if (mounted && !_expanded) _showAuto(haptic: true);
    });
  }

  void _syncPing() {
    if (_reduceMotion) {
      _ping.stop();
      return;
    }
    if (_ping.duration != _pingDuration) {
      _ping.duration = _pingDuration;
      _ping.repeat();
    } else if (!_ping.isAnimating) {
      _ping.repeat();
    }
  }

  // ---- UI ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isCritical = _isCritical;

    final background = isCritical ? AppColors.anomali : AppColors.warning;
    final foreground = isCritical ? AppColors.white : AppColors.primary;

    final title = widget.alert != null
        ? '[${widget.alert!.severity}] ${widget.alert!.title}'
        : 'Suhu mesin tinggi (${widget.coolantTempC?.toStringAsFixed(0) ?? '--'}°C)';
    final body =
        widget.alert?.description ??
        'Menepi dan matikan mesin. Jangan buka tutup radiator saat panas.';

    final details = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: foreground,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (widget.isOfflineSync)
                Expanded(
                  child: Text(
                    'Belum tersinkron ke server',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                )
              else
                const Spacer(),
              TextButton(
                onPressed: widget.onHistoryTap,
                style: TextButton.styleFrom(
                  foregroundColor: foreground,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(
                  'Lihat riwayat',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                    decorationColor: foreground,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Semantics(
      container: true,
      liveRegion: true,
      label: '${isCritical ? 'Kritis' : 'Perhatian'}. $title. $body',
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Ping tetap jalan saat tertutup: penanda bahwa masalah masih aktif.
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _PingPainter(
                      progress: _ping,
                      color: foreground,
                      waves: isCritical ? 3 : 2,
                      maxAlpha: isCritical ? 0.18 : 0.10,
                    ),
                  ),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Baris judul: selalu terlihat, tap = buka/tutup.
                InkWell(
                  onTap: _toggle,
                  splashColor: foreground.withValues(alpha: 0.12),
                  highlightColor: foreground.withValues(alpha: 0.06),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      14,
                      10,
                      _expanded ? 6 : 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: _expanded ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 15,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                              color: foreground,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0,
                          duration: _reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 26,
                            color: foreground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Isi: dilipat habis saat tertutup (tidak bisa disentuh).
                AnimatedBuilder(
                  animation: _expand,
                  child: details,
                  builder: (context, child) {
                    if (_expand.value == 0) return const SizedBox.shrink();
                    return ClipRect(
                      child: SizeTransition(
                        sizeFactor: _expandCurve,
                        alignment: AlignmentDirectional.topStart,
                        child: FadeTransition(
                          opacity: _expandCurve,
                          child: child,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            // Garis hitung mundur penutupan otomatis (hanya saat mode auto).
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 3,
              child: AnimatedBuilder(
                animation: _countdown,
                builder: (context, _) {
                  if (!_auto || !_expanded) return const SizedBox.shrink();
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: _countdown.value.clamp(0.0, 1.0),
                      child: ColoredBox(
                        color: foreground.withValues(alpha: 0.35),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Menggambar gelombang lingkaran yang membesar dari sisi kanan kartu
/// lalu memudar, seperti ping radar.
class _PingPainter extends CustomPainter {
  _PingPainter({
    required this.progress,
    required this.color,
    required this.waves,
    required this.maxAlpha,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final int waves;
  final double maxAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * 0.92, size.height * 0.4);
    final maxRadius = math.max(size.width * 0.8, size.height);

    for (var i = 0; i < waves; i++) {
      // Tiap gelombang digeser fasenya agar muncul bergantian.
      final t = (progress.value + i / waves) % 1.0;
      final radius = maxRadius * Curves.easeOut.transform(t);
      final alpha = maxAlpha * (1 - t);
      canvas.drawCircle(
        origin,
        radius,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PingPainter old) =>
      old.color != color || old.waves != waves || old.maxAlpha != maxAlpha;
}

class _TelemetryRowOne extends StatelessWidget {
  const _TelemetryRowOne({required this.left, required this.right});
  final List<TelemetryItem> left;
  final List<TelemetryItem> right;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _TelemetryGroupCard(items: left)),
        const SizedBox(width: 6),
        Expanded(child: _TelemetryGroupCard(items: right)),
      ],
    );
  }
}

class _TelemetryGroupCard extends StatelessWidget {
  const _TelemetryGroupCard({required this.items});
  final List<TelemetryItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 6, 5, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 5,
            spreadRadius: 1,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _TelemetryTile(item: items[i], boxHeight: 72)),
          ],
        ],
      ),
    );
  }
}

class _TelemetryWideCard extends StatelessWidget {
  const _TelemetryWideCard({required this.items});
  final List<TelemetryItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 5,
            spreadRadius: 1,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _TelemetryTile(item: items[i], boxHeight: 52)),
          ],
        ],
      ),
    );
  }
}

class _TelemetryTile extends StatelessWidget {
  const _TelemetryTile({required this.item, required this.boxHeight});
  final TelemetryItem item;
  final double boxHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: boxHeight,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(13.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 5,
                spreadRadius: 1,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: FittedBox(fit: BoxFit.scaleDown, child: _TelemetryValue(item)),
        ),
        const SizedBox(height: 6),
        Text(
          item.label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
      ],
    );
  }
}

class _TelemetryValue extends StatelessWidget {
  const _TelemetryValue(this.item);
  final TelemetryItem item;

  static const _big = TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.bold,
    color: AppColors.black,
    height: 1.1,
  );
  static const _small = TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.bold,
    color: AppColors.black,
  );

  @override
  Widget build(BuildContext context) {
    final parsedTemp = item.isTemperature ? double.tryParse(item.value) : null;
    final isHot = parsedTemp != null && parsedTemp >= 105;
    final color = isHot ? AppColors.anomali : AppColors.black;

    if (item.isTemperature) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: item.value,
              style: _big.copyWith(color: color),
            ),
            WidgetSpan(
              alignment: PlaceholderAlignment.top,
              child: Padding(
                padding: const EdgeInsets.only(left: 2, top: 3),
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 0.8),
                  ),
                ),
              ),
            ),
            TextSpan(
              text: ' C',
              style: _big.copyWith(fontWeight: FontWeight.w200, color: color),
            ),
          ],
        ),
      );
    }

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: item.value, style: _big),
          if (item.unit != null) TextSpan(text: item.unit, style: _small),
        ],
      ),
    );
  }
}
