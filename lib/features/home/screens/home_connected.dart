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
          const SizedBox(height: 10),
          const _CarShowcase(),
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

class _CarShowcase extends StatelessWidget {
  const _CarShowcase();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 185,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 16,
            child: Image.asset(
              'assets/images/avanza.png',
              height: 160,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.directions_car,
                size: 100,
                color: Colors.grey,
              ),
            ),
          ),
        ],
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
    final statusLabel = isCritical
        ? 'Kritis'
        : isWarning
        ? 'Perhatian'
        : 'Normal';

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
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _isCritical =>
      widget.alert?.isCriticalOrHigh ??
      (widget.coolantTempC != null && widget.coolantTempC! >= 105);

  Duration get _duration => _isCritical
      ? const Duration(milliseconds: 1600)
      : const Duration(milliseconds: 3200);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _RealtimeAnomalyBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _controller.stop();
      return;
    }
    // Ganti kecepatan saat level berubah (perhatian <-> kritis).
    if (_controller.duration != _duration) {
      _controller.duration = _duration;
      _controller.repeat();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCritical = _isCritical;

    // Teks putih di atas oranye terang kontrasnya rendah, jadi level
    // "perhatian" memakai teks hitam dari palet.
    final background = isCritical ? AppColors.anomali : AppColors.warning;
    final foreground = isCritical ? AppColors.white : AppColors.primary;

    final title = widget.alert != null
        ? '[${widget.alert!.severity}] ${widget.alert!.title}'
        : 'Suhu mesin tinggi (${widget.coolantTempC?.toStringAsFixed(0) ?? '--'}°C)';
    final body =
        widget.alert?.description ??
        'Menepi dan matikan mesin. Jangan buka tutup radiator saat panas.';

    return Semantics(
      container: true,
      liveRegion: true,
      button: true,
      label: '${isCritical ? 'Kritis' : 'Perhatian'}. $title. $body',
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onHistoryTap,
          splashColor: foreground.withValues(alpha: 0.12),
          highlightColor: foreground.withValues(alpha: 0.06),
          child: Stack(
            children: [
              // Lapisan animasi di belakang teks.
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _PingPainter(
                        progress: _controller,
                        color: foreground,
                        waves: isCritical ? 3 : 2,
                        maxAlpha: isCritical ? 0.18 : 0.10,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 15,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                              color: foreground,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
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
                        ],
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
              ),
            ],
          ),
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
