import 'package:auto/core/models/vehicle_model.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'history_scan.dart';

class DetailMobilScreen extends StatelessWidget {
  const DetailMobilScreen({super.key, this.vehicle});

  final VehicleModel? vehicle;

  VehicleModel? _resolveVehicle(VehiclesProvider provider) {
    if (vehicle == null) return provider.activeVehicle;
    for (final item in provider.vehicles) {
      if (item.id == vehicle!.id) return item;
    }
    return vehicle;
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesProvider = context.watch<VehiclesProvider>();
    final obd = context.watch<ObdConnectionProvider>();
    final resolved = _resolveVehicle(vehiclesProvider);

    if (resolved == null) {
      return Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          backgroundColor: AppColors.white,
          foregroundColor: AppColors.black,
          elevation: 0,
          title: const Text('Spesifikasi'),
        ),
        body: const Center(child: Text('Belum ada kendaraan aktif dipilih.')),
      );
    }

    final isActive = vehiclesProvider.activeVehicle?.id == resolved.id;
    final healthColor = resolved.isCriticalHealth
        ? AppColors.anomali
        : resolved.isWarningHealth
        ? const Color(0xFFF59E0B)
        : AppColors.success;

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.black,
        elevation: 0,
        title: const Text(
          'Spesifikasi Mobil',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit Kendaraan',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _showEditDialog(context, resolved),
          ),
          IconButton(
            tooltip: 'Hapus Kendaraan',
            icon: const Icon(Icons.delete_outline, color: AppColors.primary),
            onPressed: () => _confirmDelete(context, resolved),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    resolved.displayTitle,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blue,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Mobil Aktif',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Plat Nomor: ${resolved.licensePlate}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.secondary,
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Image.asset(
                'assets/images/avanza.png',
                height: 140,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.directions_car,
                  size: 110,
                  color: AppColors.secondary,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildSummaryItem(
                  label: 'Kesehatan',
                  value:
                      '${resolved.healthScore.toStringAsFixed(0)}/100 (${resolved.healthStatus})',
                  valueColor: healthColor,
                ),
                _buildSummaryItem(
                  label: 'OBD-II',
                  value: obd.isConnected && isActive ? 'Terhubung' : 'Siaga',
                  valueColor: obd.isConnected && isActive
                      ? AppColors.blue
                      : AppColors.secondary,
                ),
                _buildSummaryItem(
                  label: 'Odometer',
                  value: '${resolved.currentOdometerKm.toStringAsFixed(0)} km',
                  alignEnd: true,
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Divider(color: AppColors.border),
            const SizedBox(height: 16),
            const Text(
              'Detail Kendaraan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildSpecItem('Merek / Model', resolved.displayName),
                ),
                Expanded(
                  child: _buildSpecItem('Tahun', resolved.year.toString()),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildSpecItem('Plat Nomor', resolved.licensePlate),
                ),
                Expanded(
                  child: _buildSpecItem(
                    'Kapasitas Mesin',
                    resolved.engineCapacityCc != null
                        ? '${resolved.engineCapacityCc} cc'
                        : '-',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSpecItem(
              'VIN / Nomor Rangka',
              (resolved.vin != null && resolved.vin!.isNotEmpty)
                  ? resolved.vin!
                  : '-',
            ),
            const SizedBox(height: 12),
            _buildSpecItem('Vehicle UUID', resolved.id),
            const SizedBox(height: 32),
            if (!isActive) ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await vehiclesProvider.selectActiveVehicle(resolved);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${resolved.displayName} aktif untuk sesi OBD-II',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text(
                    'Jadikan Mobil Aktif OBD-II',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    foregroundColor: AppColors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          HistoryScanScreen(vehicle: resolved),
                    ),
                  );
                },
                icon: const Icon(Icons.history),
                label: const Text(
                  'Cek History Scan & Alerts',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.black,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    VehicleModel target,
  ) async {
    final plateCtrl = TextEditingController(text: target.licensePlate);
    final brandCtrl = TextEditingController(text: target.brand);
    final modelCtrl = TextEditingController(text: target.model);
    final yearCtrl = TextEditingController(text: target.year.toString());
    final odoCtrl = TextEditingController(
      text: target.currentOdometerKm.toStringAsFixed(0),
    );
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Kendaraan'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: plateCtrl,
                  decoration: const InputDecoration(labelText: 'Plat Nomor'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                TextFormField(
                  controller: brandCtrl,
                  decoration: const InputDecoration(labelText: 'Merek'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                TextFormField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(labelText: 'Model'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                TextFormField(
                  controller: yearCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tahun'),
                  validator: (v) {
                    final parsed = int.tryParse(v?.trim() ?? '');
                    return (parsed == null || parsed < 1980 || parsed > 2030)
                        ? 'Tahun 1980-2030'
                        : null;
                  },
                ),
                TextFormField(
                  controller: odoCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Odometer (km)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (saved == true && context.mounted) {
      try {
        await context.read<VehiclesProvider>().updateVehicle(
          target.id,
          licensePlate: plateCtrl.text.trim(),
          brand: brandCtrl.text.trim(),
          model: modelCtrl.text.trim(),
          year: int.parse(yearCtrl.text.trim()),
          currentOdometerKm: double.tryParse(odoCtrl.text.trim()),
        );
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Data kendaraan diperbarui')),
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal memperbarui: $e')));
      }
    }

    plateCtrl.dispose();
    brandCtrl.dispose();
    modelCtrl.dispose();
    yearCtrl.dispose();
    odoCtrl.dispose();
  }

  Future<void> _confirmDelete(BuildContext context, VehicleModel target) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Kendaraan?'),
        content: Text(
          'Kendaraan ${target.displayName} (${target.licensePlate}) akan dihapus dari garasi Anda.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.anomali),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await context.read<VehiclesProvider>().deleteVehicle(target.id);
        if (!context.mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kendaraan berhasil dihapus')),
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus kendaraan: $e')),
        );
      }
    }
  }

  Widget _buildSummaryItem({
    required String label,
    required String value,
    Color? valueColor,
    bool alignEnd = false,
  }) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.secondary),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: valueColor ?? AppColors.black,
          ),
        ),
      ],
    );
  }

  Widget _buildSpecItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.secondary),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.black,
          ),
        ),
      ],
    );
  }
}
