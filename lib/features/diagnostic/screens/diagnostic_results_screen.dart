import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/diagnostics_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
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

  const DiagnosticResultsScreen({
    super.key,
    this.dtcList,
    this.isTab = false,
  });

  @override
  State<DiagnosticResultsScreen> createState() => _DiagnosticResultsScreenState();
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
        vehiclesProvider.activeVehicle?.id ?? vehiclesProvider.selectedVehicleId;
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
      carStatus.updateCarStatus(
        hasError: results.isNotEmpty || obd.hasCoolantWarning,
        dtcList: results,
        isConnected: obd.isConnected,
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

  @override
  Widget build(BuildContext context) {
    final diagnostics = context.watch<DiagnosticsProvider>();
    final vehiclesProvider = context.watch<VehiclesProvider>();
    final activeVehicle = vehiclesProvider.activeVehicle;

    final List<DtcModel> currentList = diagnostics.hasCompletedScan
        ? diagnostics.lastScannedDtcs
        : (widget.dtcList ?? const []);
    final bool showHealthyAfterScan =
        diagnostics.hasCompletedScan && currentList.isEmpty;
    final bool showReadyPrompt =
        !diagnostics.hasCompletedScan && widget.dtcList == null;

    final confirmed =
        currentList.where((d) => d.status == 'Terkonfirmasi').toList();
    final pending = currentList.where((d) => d.status == 'Pending').toList();
    final permanent =
        currentList.where((d) => d.status == 'Permanent').toList();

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
              icon: const Icon(Icons.help_outline, color: Colors.black, size: 28),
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
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                    color: (showReadyPrompt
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
                      color: (showReadyPrompt
                              ? AppColors.blue
                              : currentList.isEmpty
                                  ? AppColors.success
                                  : AppColors.anomali)
                          .withValues(alpha: 0.25),
                    ),
                    child: diagnostics.isScanning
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
                  diagnostics.isScanning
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
                          title: Text('Terkonfirmasi DTC (${confirmed.length})'),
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
            child: AppButton(
              label: diagnostics.isScanning
                  ? 'Memindai...'
                  : diagnostics.hasCompletedScan
                      ? 'Scan Ulang DTC'
                      : 'Scan DTC',
              variant: AppButtonVariant.filled,
              onPressed: diagnostics.isScanning ? null : _performRealDtcScan,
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
