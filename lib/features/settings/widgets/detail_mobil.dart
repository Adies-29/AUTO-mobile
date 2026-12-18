import 'package:auto/core/models/vehicle_catalog_model.dart';
import 'package:auto/core/models/vehicle_model.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'history_scan.dart';

ObdConnectionProvider? _maybeWatchObdProvider(BuildContext context) {
  try {
    return Provider.of<ObdConnectionProvider>(context);
  } on ProviderNotFoundException {
    return null;
  }
}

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
    final obd = _maybeWatchObdProvider(context);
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
            if (resolved.isPendingCatalog) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7E6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 14,
                      color: Color(0xFFB45309),
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Menunggu Verifikasi Katalog',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                  value: (obd?.isConnected ?? false) && isActive
                      ? 'Terhubung'
                      : 'Siaga',
                  valueColor: (obd?.isConnected ?? false) && isActive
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
    final result = await showDialog<_EditVehiclePayload>(
      context: context,
      builder: (_) => _EditVehicleDialog(target: target),
    );

    if (result != null && context.mounted) {
      try {
        await context.read<VehiclesProvider>().updateVehicle(
          target.id,
          catalogId: result.catalogId,
          licensePlate: result.licensePlate,
          year: result.year,
          currentOdometerKm: result.currentOdometerKm,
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

class _EditVehiclePayload {
  const _EditVehiclePayload({
    required this.licensePlate,
    required this.year,
    this.currentOdometerKm,
    this.catalogId,
  });

  final String licensePlate;
  final int year;
  final double? currentOdometerKm;
  final String? catalogId;
}

class _EditVehicleDialog extends StatefulWidget {
  const _EditVehicleDialog({required this.target});

  final VehicleModel target;

  @override
  State<_EditVehicleDialog> createState() => _EditVehicleDialogState();
}

class _EditVehicleDialogState extends State<_EditVehicleDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _plateCtrl;
  late final TextEditingController _yearCtrl;
  late final TextEditingController _odoCtrl;

  String? _selectedBrand;
  String? _selectedCatalogId;

  @override
  void initState() {
    super.initState();
    _plateCtrl = TextEditingController(text: widget.target.licensePlate);
    _yearCtrl = TextEditingController(text: widget.target.year.toString());
    _odoCtrl = TextEditingController(
      text: widget.target.currentOdometerKm.toStringAsFixed(0),
    );
    _selectedCatalogId = widget.target.catalogId;
    _selectedBrand = widget.target.catalog?.brand;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<VehiclesProvider>();
      if (provider.catalogs.isEmpty) {
        provider.fetchVehicleCatalogs();
      }
    });
  }

  @override
  void dispose() {
    _plateCtrl.dispose();
    _yearCtrl.dispose();
    _odoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VehiclesProvider>();
    final catalogs = provider.catalogs;
    final brands = provider.catalogBrands;

    // Resolve initial brand if target.catalogId exists in fetched catalogs
    if (_selectedBrand == null && _selectedCatalogId != null) {
      for (final item in catalogs) {
        if (item.id == _selectedCatalogId) {
          _selectedBrand = item.brand;
          break;
        }
      }
    }

    final effectiveBrand =
        (_selectedBrand != null && brands.contains(_selectedBrand))
            ? _selectedBrand
            : null;
    final variants = effectiveBrand == null
        ? const <VehicleCatalogItem>[]
        : catalogs
            .where((c) => c.brand == effectiveBrand)
            .toList(growable: false);
    final effectiveCatalogId =
        (_selectedCatalogId != null &&
                variants.any((v) => v.id == _selectedCatalogId))
            ? _selectedCatalogId
            : null;

    return AlertDialog(
      title: const Text('Edit Kendaraan'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Spesifikasi Saat Ini (Terkunci)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.secondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.target.brand} ${widget.target.model}'
                        '${widget.target.engineCapacityCc != null ? ' • ${widget.target.engineCapacityCc} cc' : ''}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                        ),
                      ),
                      if (widget.target.isPendingCatalog) ...[
                        const SizedBox(height: 4),
                        const Text(
                          'Status: Menunggu Verifikasi Katalog',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (catalogs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    widget.target.catalogId == null
                        ? 'Pilih Katalog Resmi (Opsional)'
                        : 'Ganti Varian Katalog (Opsional)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    key: ValueKey('edit_brand_$effectiveBrand'),
                    initialValue: effectiveBrand,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Merek Katalog',
                      isDense: true,
                    ),
                    items: brands
                        .map(
                          (b) => DropdownMenuItem<String>(
                            value: b,
                            child: Text(b, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      setState(() {
                        _selectedBrand = value;
                        _selectedCatalogId = null;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey('edit_variant_${effectiveBrand}_$effectiveCatalogId'),
                    initialValue: effectiveCatalogId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Model & Varian Katalog',
                      isDense: true,
                    ),
                    items: variants
                        .map(
                          (v) => DropdownMenuItem<String>(
                            value: v.id,
                            child: Text(
                              v.fullSpecLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: effectiveBrand == null
                        ? null
                        : (value) {
                            setState(() {
                              _selectedCatalogId = value;
                            });
                          },
                  ),
                ] else if (provider.isLoadingCatalogs) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                const SizedBox(height: 10),
                TextFormField(
                  controller: _plateCtrl,
                  decoration: const InputDecoration(labelText: 'Plat Nomor'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                TextFormField(
                  controller: _yearCtrl,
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
                  controller: _odoCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Odometer (km)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final catalogChanged =
                _selectedCatalogId != null &&
                _selectedCatalogId != widget.target.catalogId;
            Navigator.pop(
              context,
              _EditVehiclePayload(
                licensePlate: _plateCtrl.text.trim(),
                year: int.parse(_yearCtrl.text.trim()),
                currentOdometerKm: double.tryParse(_odoCtrl.text.trim()),
                catalogId: catalogChanged ? _selectedCatalogId : null,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
