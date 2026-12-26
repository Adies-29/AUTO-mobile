import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/diagnostic/screens/diagnostic_detail.dart';
import 'package:auto/features/diagnostic/screens/dialog_pengertian_diag.dart';
import 'package:auto/features/diagnostic/screens/models/dtc_model.dart';
import 'package:auto/features/settings/widgets/garasi.dart';
import 'package:auto/features/settings/widgets/history_scan.dart';
import 'package:auto/features/shared/widgets/app_button.dart';
import 'package:auto/features/shared/widgets/bottom_nav_bar.dart';
import 'package:auto/features/shared/widgets/dtc_card.dart';
import 'package:auto/features/shared/widgets/tanya_ai.dart';
import 'package:auto/main.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DiagnosticResultsScreen extends StatefulWidget {
  final List<DtcModel>? dtcList;
  final bool isTab;

  const DiagnosticResultsScreen({super.key, this.dtcList, this.isTab = false});

  @override
  State<DiagnosticResultsScreen> createState() =>
      _DiagnosticResultsScreenState();
}

class _DiagnosticResultsScreenState extends State<DiagnosticResultsScreen> {
  Future<void> _performRealDtcScan() async {
    final obd = context.read<ObdConnectionProvider>();
    final vehiclesProvider = context.read<VehiclesProvider>();
    final diagnosticsProvider = context.read<DiagnosticsProvider>();
    final carStatus = context.read<CarStatusProvider>();

    if (!obd.isConnected) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Adapter OBD-II belum terhubung. Hubungkan Wi-Fi OBD-II di tab Home terlebih dahulu.',
            ),
          ),
        );
      return;
    }

    final targetVehicleId =
        vehiclesProvider.activeVehicle?.id ??
        vehiclesProvider.selectedVehicleId;
    if (targetVehicleId == null || targetVehicleId.isEmpty) {
      final openGarage = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Pilih Mobil Aktif'),
          content: const Text(
            'Silakan pilih atau daftarkan mobil di Garasi terlebih dahulu sebelum memindai DTC.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Buka Garasi'),
            ),
          ],
        ),
      );

      if (openGarage == true && mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const Garasi()),
        );
      }
      return;
    }

    try {
      final results = await diagnosticsProvider.scanAndSyncDtcs(
        vehicleId: targetVehicleId,
        readEcuDtcs: obd.scanDtcs,
        onHealthUpdated: (healthScore, healthStatus) {
          vehiclesProvider.updateVehicleHealth(
            targetVehicleId,
            healthScore: healthScore,
            healthStatus: healthStatus,
          );
        },
      );

      if (!mounted) return;
      final activeVehicle = vehiclesProvider.activeVehicle;
      final hasActiveHealth = activeVehicle?.id == targetVehicleId;
      carStatus.updateCarStatus(
        hasError: results.isNotEmpty || obd.hasCoolantWarning,
        dtcList: results,
        isConnected: obd.isConnected,
        healthScore: hasActiveHealth ? activeVehicle?.healthScore : null,
        healthStatus: hasActiveHealth ? activeVehicle?.healthStatus : null,
      );

      if (!diagnosticsProvider.syncedToBackend &&
          diagnosticsProvider.scanErrorMessage != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(diagnosticsProvider.scanErrorMessage!)),
          );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal memindai DTC Mode 03: $e')),
        );
    }
  }

  Future<void> _confirmAndClearDtcs() async {
    final obd = context.read<ObdConnectionProvider>();
    final vehiclesProvider = context.read<VehiclesProvider>();
    final diagnosticsProvider = context.read<DiagnosticsProvider>();
    final carStatus = context.read<CarStatusProvider>();

    if (!obd.isConnected) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Adapter OBD-II belum terhubung. Hubungkan Wi-Fi OBD-II terlebih dahulu.',
            ),
          ),
        );
      return;
    }

    final targetVehicleId =
        vehiclesProvider.activeVehicle?.id ??
        vehiclesProvider.selectedVehicleId;
    if (targetVehicleId == null || targetVehicleId.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Pilih mobil aktif di Garasi terlebih dahulu.'),
          ),
        );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Hapus Kode DTC (Mode 04)?',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
        content: const Text(
          'Perintah Mode 04 akan mereset memori kode error & lampu Check Engine pada ECU, lalu menyinkronkan status DTC di server menjadi RESOLVED. Lanjutkan?',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 13,
            color: AppColors.secondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Batal',
              style: TextStyle(
                fontFamily: 'Manrope',
                color: AppColors.secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.anomali,
              foregroundColor: AppColors.white,
              elevation: 0,
            ),
            child: const Text(
              'Hapus DTC',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final result = await diagnosticsProvider.clearAndSyncDtcs(
        vehicleId: targetVehicleId,
        clearEcuDtcs: obd.clearDtcs,
        onHealthUpdated: (healthScore, healthStatus) {
          vehiclesProvider.updateVehicleHealth(
            targetVehicleId,
            healthScore: healthScore,
            healthStatus: healthStatus,
          );
        },
        onVehicleHealthChanged: (id) async {
          await vehiclesProvider.refreshVehicle(id);
        },
      );

      if (!mounted) return;
      if (result.ecuCleared) {
        final activeVehicle = vehiclesProvider.activeVehicle;
        final hasActiveHealth = activeVehicle?.id == targetVehicleId;
        carStatus.updateCarStatus(
          hasError: result.remainingDtcs.isNotEmpty || obd.hasCoolantWarning,
          dtcList: result.remainingDtcs,
          isConnected: obd.isConnected,
          healthScore: hasActiveHealth ? activeVehicle?.healthScore : null,
          healthStatus: hasActiveHealth ? activeVehicle?.healthStatus : null,
        );
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal menghapus DTC Mode 04: $e')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final diagnostics = context.watch<DiagnosticsProvider>();
    final vehiclesProvider = context.watch<VehiclesProvider>();
    final obd = context.watch<ObdConnectionProvider>();
    final activeVehicle = vehiclesProvider.activeVehicle;

    final List<DtcModel> currentList = diagnostics.hasCompletedScan
        ? diagnostics.lastScannedDtcs
        : (widget.dtcList ?? const []);
    final bool showHealthyAfterScan =
        diagnostics.hasCompletedScan && currentList.isEmpty;
    final bool showReadyPrompt =
        !diagnostics.hasCompletedScan && widget.dtcList == null;

    final confirmed = currentList
        .where((d) => d.status == 'Terkonfirmasi')
        .toList();
    final pending = currentList.where((d) => d.status == 'Pending').toList();
    final permanent = currentList
        .where((d) => d.status == 'Permanent')
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: widget.isTab
            ? null
            : IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
              ),
        title: const Text(
          'Diagnostic',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        elevation: 0,
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primary,
        actions: [
          if (activeVehicle != null)
            IconButton(
              tooltip: 'Riwayat Scan',
              icon: const Icon(Icons.history, color: Colors.black, size: 26),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => HistoryScanScreen(vehicle: activeVehicle),
                  ),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: IconButton(
              icon: const Icon(
                Icons.help_outline,
                color: Colors.black,
                size: 28,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const DialogPengertianDiag(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const Garasi()),
                );
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.directions_car_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        activeVehicle != null
                            ? '${activeVehicle.displayName} (${activeVehicle.licensePlate})'
                            : 'Belum ada mobil aktif — ketuk untuk pilih di Garasi',
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    if (activeVehicle != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: activeVehicle.isCriticalHealth
                              ? AppColors.anomali.withValues(alpha: 0.14)
                              : activeVehicle.isWarningHealth
                              ? const Color(0xFFF59E0B).withValues(alpha: 0.14)
                              : AppColors.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Skor ${activeVehicle.healthScore.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: activeVehicle.isCriticalHealth
                                ? AppColors.anomali
                                : activeVehicle.isWarningHealth
                                ? const Color(0xFFB45309)
                                : AppColors.success,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                Container(
                  width: 116,
                  height: 116,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        (showReadyPrompt
                                ? AppColors.blue
                                : currentList.isEmpty
                                ? AppColors.success
                                : AppColors.anomali)
                            .withValues(alpha: 0.15),
                  ),
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          (showReadyPrompt
                                  ? AppColors.blue
                                  : currentList.isEmpty
                                  ? AppColors.success
                                  : AppColors.anomali)
                              .withValues(alpha: 0.25),
                    ),
                    child:
                        (diagnostics.isScanning || diagnostics.isClearingDtcs)
                        ? const Padding(
                            padding: EdgeInsets.all(22),
                            child: CircularProgressIndicator(strokeWidth: 3),
                          )
                        : Icon(
                            showReadyPrompt
                                ? Icons.qr_code_scanner_rounded
                                : currentList.isEmpty
                                ? Icons.check
                                : Icons.warning_rounded,
                            size: 46,
                            color: showReadyPrompt
                                ? AppColors.blue
                                : currentList.isEmpty
                                ? AppColors.success
                                : AppColors.anomali,
                          ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  diagnostics.isClearingDtcs
                      ? 'Menghapus DTC ECU (Mode 04)...'
                      : diagnostics.isScanning
                      ? 'Memindai ECU (Mode 03)...'
                      : showReadyPrompt
                      ? 'Siap Memindai ECU\nTekan Scan DTC di bawah'
                      : showHealthyAfterScan || currentList.isEmpty
                      ? 'Mesin Sehat — Tidak Ada\nKode Kerusakan'
                      : '${currentList.length} Kode Kerusakan\nDitemukan',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                if (diagnostics.hasCompletedScan &&
                    !diagnostics.syncedToBackend &&
                    diagnostics.scanErrorMessage != null) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      diagnostics.scanErrorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: currentList.isEmpty
                ? const SizedBox()
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      if (confirmed.isNotEmpty)
                        ExpansionTile(
                          title: Text(
                            'Terkonfirmasi DTC (${confirmed.length})',
                          ),
                          initiallyExpanded: true,
                          children: confirmed
                              .map((dtc) => _buildDtcCard(context, dtc))
                              .toList(),
                        ),
                      if (pending.isNotEmpty)
                        ExpansionTile(
                          title: Text('Pending DTC (${pending.length})'),
                          children: pending
                              .map((dtc) => _buildDtcCard(context, dtc))
                              .toList(),
                        ),
                      if (permanent.isNotEmpty)
                        ExpansionTile(
                          title: Text('Permanent DTC (${permanent.length})'),
                          children: permanent
                              .map((dtc) => _buildDtcCard(context, dtc))
                              .toList(),
                        ),
                      const SizedBox(height: 24),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (currentList.isNotEmpty && obd.isConnected) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: double.infinity,
                      height: AppSpacing.buttonHeight,
                      child: OutlinedButton.icon(
                        onPressed:
                            (diagnostics.isScanning ||
                                diagnostics.isClearingDtcs)
                            ? null
                            : _confirmAndClearDtcs,
                        icon: const Icon(
                          Icons.cleaning_services_outlined,
                          size: 18,
                        ),
                        label: Text(
                          diagnostics.isClearingDtcs
                              ? 'Menghapus DTC...'
                              : 'Hapus DTC (Mode 04)',
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.anomali.withValues(
                            alpha: 0.10,
                          ),
                          foregroundColor: AppColors.anomali,
                          side: const BorderSide(
                            color: AppColors.anomali,
                            width: 1.2,
                          ),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                AppButton(
                  label: diagnostics.isScanning
                      ? 'Memindai...'
                      : diagnostics.hasCompletedScan
                      ? 'Scan Ulang DTC'
                      : 'Scan DTC',
                  variant: AppButtonVariant.filled,
                  onPressed:
                      (diagnostics.isScanning || diagnostics.isClearingDtcs)
                      ? null
                      : _performRealDtcScan,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: widget.isTab
          ? null
          : BottomNavBar(
              currentIndex: 2,
              onTap: (index) {
                if (index == 2) {
                  Navigator.pop(context);
                } else {
                  Navigator.popUntil(context, (route) => route.isFirst);
                  MainScreen.mainKey.currentState?.selectTab(index);
                }
              },
            ),
    );
  }

  Widget _buildDtcCard(BuildContext context, DtcModel dtc) {
    return DtcCard(
      code: dtc.code,
      title: dtc.title,
      description: dtc.description,
      onCardPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => DiagnosticDetailScreen(dtc: dtc),
          ),
        );
      },
      onAIPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => TanyaAiScreen(dtcContext: dtc),
          ),
        );
      },
    );
  }
}
