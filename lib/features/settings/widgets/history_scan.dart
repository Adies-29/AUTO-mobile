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
  _HistoryCategory _selectedCategory = _HistoryCategory.dtc;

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
        unawaited(
          context.read<DiagnosticsProvider>().fetchVehicleHistory(target.id),
        );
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

  Future<void> _handleAcknowledge(
    BuildContext context,
    AnomalyAlertRecord alert,
    String vehicleId,
  ) async {
    final diagnostics = context.read<DiagnosticsProvider>();
    final vehicles = context.read<VehiclesProvider>();
    try {
      final ok = await diagnostics.acknowledgeAlert(
        alert.id,
        vehicleId: vehicleId,
        onVehicleHealthChanged: (id) async {
          await vehicles.refreshVehicle(id);
        },
      );
      if (!context.mounted) return;
      if (ok) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Alert ditandai sudah ditinjau • Skor kesehatan diperbarui',
              ),
            ),
          );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Gagal menandai alert: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetVehicle = _findTargetVehicle(context.watch<VehiclesProvider>());
    final diagnostics = context.watch<DiagnosticsProvider>();

    final titleVehicle = targetVehicle != null
        ? '${targetVehicle.brand} ${targetVehicle.model}'
        : 'Kendaraan';
    final unresolvedDtcCount = diagnostics.dtcHistory
        .where((dtc) => !dtc.isResolved)
        .length;
    final unreviewedAlertCount = diagnostics.alertHistory
        .where((alert) => !alert.isAcknowledged)
        .length;

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: MyAppBar(title: 'History Scan $titleVehicle'),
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
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildCategoryOption(
                          label: 'Kode DTC ECU',
                          key: const ValueKey('history-dtc-segment'),
                          issueCount: unresolvedDtcCount,
                          isSelected: _selectedCategory == _HistoryCategory.dtc,
                          onPressed: () {
                            setState(() {
                              _selectedCategory = _HistoryCategory.dtc;
                            });
                          },
                        ),
                        _buildCategoryOption(
                          label: 'Anomaly Alert',
                          key: const ValueKey('history-alert-segment'),
                          issueCount: unreviewedAlertCount,
                          isSelected:
                              _selectedCategory == _HistoryCategory.anomaly,
                          onPressed: () {
                            setState(() {
                              _selectedCategory = _HistoryCategory.anomaly;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => diagnostics.fetchVehicleHistory(
                      _resolvedVehicleId ?? targetVehicle.id,
                    ),
                    child: _buildHistoryList(
                      context,
                      diagnostics,
                      targetVehicle.id,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildCategoryOption({
    required String label,
    required Key key,
    required int issueCount,
    required bool isSelected,
    required VoidCallback onPressed,
  }) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            key: key,
            decoration: BoxDecoration(
              color: isSelected ? AppColors.black : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? AppColors.white : AppColors.black,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Manrope',
                    fontSize: 14,
                  ),
                ),
                if (issueCount > 0)
                  Positioned(
                    right: 8,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.anomali,
                        shape: BoxShape.circle,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Text(
                            issueCount > 99 ? '99+' : '$issueCount',
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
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

    final showingDtcs = _selectedCategory == _HistoryCategory.dtc;
    final isSelectedHistoryEmpty = showingDtcs ? dtcs.isEmpty : alerts.isEmpty;

    if (diagnostics.isLoadingHistory && dtcs.isEmpty && alerts.isEmpty) {
      return ListView(
        key: PageStorageKey<_HistoryCategory>(_selectedCategory),
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 140),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }

    if (diagnostics.historyErrorMessage != null &&
        dtcs.isEmpty &&
        alerts.isEmpty) {
      return ListView(
        key: PageStorageKey<_HistoryCategory>(_selectedCategory),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          const Icon(
            Icons.cloud_off_rounded,
            size: 52,
            color: AppColors.anomali,
          ),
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

    if (isSelectedHistoryEmpty) {
      final title = showingDtcs
          ? 'Belum ada riwayat Kode DTC ECU'
          : 'Belum ada riwayat Anomaly Alert';
      final description = showingDtcs
          ? 'Riwayat hasil pemindaian ECU Mode 03 akan tampil di sini.'
          : 'Riwayat anomali telemetri akan tampil di sini.';

      return ListView(
        key: PageStorageKey<_HistoryCategory>(_selectedCategory),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 90),
          const Icon(
            Icons.verified_outlined,
            size: 64,
            color: AppColors.success,
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              color: AppColors.secondary,
            ),
          ),
        ],
      );
    }

    if (showingDtcs) {
      return ListView(
        key: PageStorageKey<_HistoryCategory>(_selectedCategory),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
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
      );
    }

    return ListView(
      key: PageStorageKey<_HistoryCategory>(_selectedCategory),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: [
        for (var i = 0; i < alerts.length; i++) ...[
          _AlertHistoryItem(
            alert: alerts[i],
            formattedDate: _formatDate(alerts[i].createdAt),
            isAcknowledging: diagnostics.isAcknowledgingAlert(alerts[i].id),
            onAcknowledge: () =>
                _handleAcknowledge(context, alerts[i], vehicleId),
          ),
          if (i < alerts.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

enum _HistoryCategory { dtc, anomaly }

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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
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
                        record.description ??
                            'Kode kesalahan ECU (${record.code})',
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
    required this.isAcknowledging,
    required this.onAcknowledge,
  });

  final AnomalyAlertRecord alert;
  final String formattedDate;
  final bool isAcknowledging;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final isCritical = alert.isCriticalOrHigh;
    final ackColor = alert.isAcknowledged
        ? AppColors.success
        : (isCritical ? AppColors.anomali : const Color(0xFFB45309));
    final borderColor = (!alert.isAcknowledged && isCritical)
        ? AppColors.anomali.withValues(alpha: 0.30)
        : AppColors.border;

    final chips = alert.metricChips;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formattedDate,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    color: AppColors.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ackColor.withValues(alpha: 0.22)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: ackColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      alert.isAcknowledged
                          ? 'Sudah Ditinjau'
                          : 'Belum Ditinjau',
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.black,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${alert.source} • ${alert.severity}',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: isCritical ? AppColors.anomali : const Color(0xFFB45309),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                alert.isAcknowledged
                    ? Icons.check_circle_outline_rounded
                    : Icons.notifications_active_outlined,
                size: 20,
                color: alert.isAcknowledged
                    ? AppColors.success
                    : (isCritical ? AppColors.anomali : AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.title,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alert.description,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: chips
                  .map(
                    (chip) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 5,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        chip,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          if (!alert.isAcknowledged) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                height: 34,
                child: ElevatedButton(
                  onPressed: isAcknowledging ? null : onAcknowledge,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primary.withValues(
                      alpha: 0.7,
                    ),
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isAcknowledging) ...[
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        isAcknowledging ? 'Menyimpan...' : 'Tandai Ditinjau',
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
