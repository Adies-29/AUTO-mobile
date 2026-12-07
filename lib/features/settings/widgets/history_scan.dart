import 'dart:async';

import 'package:auto/core/models/vehicle_model.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/diagnostic/screens/diagnostic_detail.dart';
import 'package:auto/features/shared/widgets/my_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class HistoryScanScreen extends StatefulWidget {
  const HistoryScanScreen({super.key, this.vehicle});

  final VehicleModel? vehicle;

  @override
  State<HistoryScanScreen> createState() => _HistoryScanScreenState();
}

class _HistoryScanScreenState extends State<HistoryScanScreen> {
  String? _resolvedVehicleId;

  VehicleModel? _findTargetVehicle(VehiclesProvider vehiclesProvider) {
    return widget.vehicle ?? vehiclesProvider.activeVehicle;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _findTargetVehicle(context.read<VehiclesProvider>());
      if (target != null) {
        _resolvedVehicleId = target.id;
        unawaited(context.read<DiagnosticsProvider>().fetchVehicleHistory(target.id));
      }
    });
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$mm-$dd $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    final targetVehicle = _findTargetVehicle(context.watch<VehiclesProvider>());
    final diagnostics = context.watch<DiagnosticsProvider>();

    final titleVehicle = targetVehicle != null
        ? '${targetVehicle.brand} ${targetVehicle.model}'
        : 'Kendaraan';

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: MyAppBar(title: 'History Scan ($titleVehicle)'),
      body: targetVehicle == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Pilih mobil aktif di Garasi terlebih dahulu untuk melihat riwayat pemindaian.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    color: AppColors.secondary,
                  ),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: () => diagnostics.fetchVehicleHistory(
                _resolvedVehicleId ?? targetVehicle.id,
              ),
              child: _buildHistoryList(context, diagnostics, targetVehicle.id),
            ),
    );
  }

  Widget _buildHistoryList(
    BuildContext context,
    DiagnosticsProvider diagnostics,
    String vehicleId,
  ) {
    final dtcs = diagnostics.dtcHistory;
    final alerts = diagnostics.alertHistory;

    if (diagnostics.isLoadingHistory && dtcs.isEmpty && alerts.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 140),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }

    if (diagnostics.historyErrorMessage != null && dtcs.isEmpty && alerts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          const Icon(Icons.cloud_off_rounded, size: 52, color: AppColors.anomali),
          const SizedBox(height: 12),
          Text(
            diagnostics.historyErrorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton.icon(
              onPressed: () => diagnostics.fetchVehicleHistory(vehicleId),
              icon: const Icon(Icons.refresh),
              label: const Text('Muat Ulang'),
            ),
          ),
        ],
      );
    }

    if (dtcs.isEmpty && alerts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 90),
          Icon(Icons.verified_outlined, size: 64, color: AppColors.success),
          SizedBox(height: 14),
          Text(
            'Belum ada riwayat DTC atau Anomaly Alert',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Riwayat hasil pemindaian ECU Mode 03 dan anomali telemetri dari PostgreSQL akan tampil di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              color: AppColors.secondary,
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: [
        if (dtcs.isNotEmpty) ...[
          const Text(
            'Riwayat Kode DTC ECU',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < dtcs.length; i++) ...[
            _DtcHistoryItem(
              record: dtcs[i],
              formattedDate: _formatDate(dtcs[i].detectedAt),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        DiagnosticDetailScreen(dtc: dtcs[i].toDtcModel()),
                  ),
                );
              },
            ),
            if (i < dtcs.length - 1)
              const Divider(color: AppColors.border, height: 24),
          ],
        ],
        if (alerts.isNotEmpty) ...[
          if (dtcs.isNotEmpty) const SizedBox(height: 24),
          const Text(
            'Riwayat Anomaly Alerts',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < alerts.length; i++) ...[
            _AlertHistoryItem(
              alert: alerts[i],
              formattedDate: _formatDate(alerts[i].createdAt),
            ),
            if (i < alerts.length - 1)
              const Divider(color: AppColors.border, height: 24),
          ],
        ],
      ],
    );
  }
}

class _DtcHistoryItem extends StatelessWidget {
  const _DtcHistoryItem({
    required this.record,
    required this.formattedDate,
    required this.onTap,
  });

  final DtcLogRecord record;
  final String formattedDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isWarning = !record.isResolved;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formattedDate,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: (isWarning ? AppColors.anomali : AppColors.success)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isWarning ? 'Aktif' : 'Resolved',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isWarning ? AppColors.anomali : AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isWarning ? Icons.error_outline_rounded : Icons.check_circle,
                  color: isWarning ? AppColors.anomali : AppColors.success,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.code,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.black,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        record.description ?? 'Kode kesalahan ECU (${record.code})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertHistoryItem extends StatelessWidget {
  const _AlertHistoryItem({
    required this.alert,
    required this.formattedDate,
  });

  final AnomalyAlertRecord alert;
  final String formattedDate;

  @override
  Widget build(BuildContext context) {
    final isCritical =
        alert.severity == 'CRITICAL' || alert.severity == 'HIGH';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              formattedDate,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.secondary,
              ),
            ),
            Text(
              '${alert.source} • ${alert.severity}',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: isCritical ? AppColors.anomali : const Color(0xFFB45309),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.notifications_active_outlined,
              size: 20,
              color: isCritical ? AppColors.anomali : AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alert.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    alert.description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
