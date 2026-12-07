import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/diagnostic/screens/diagnostic_results_screen.dart';
import 'package:auto/features/diagnostic/screens/dialog_pengertian_diag.dart';
import 'package:auto/features/settings/widgets/history_scan.dart';
import 'package:auto/features/shared/widgets/not_connected_state.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DiagnosticScreen extends StatelessWidget {
  const DiagnosticScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final obd = context.watch<ObdConnectionProvider>();
    final carStatus = context.watch<CarStatusProvider>();
    final activeVehicle = context.watch<VehiclesProvider>().activeVehicle;

    if (obd.isConnected || carStatus.isConnected) {
      return const DiagnosticResultsScreen(isTab: true);
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          'Diagnostic',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFamily: 'Manrope',
            color: Colors.black,
          ),
        ),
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
      body: const NotConnectedState(
        icon: Icons.wifi_off_rounded,
        message:
            'Hubungkan adaptor OBD-II Wi-Fi dan pilih mobil aktif terlebih dahulu untuk memindai DTC (Mode 03).',
      ),
    );
  }
}
