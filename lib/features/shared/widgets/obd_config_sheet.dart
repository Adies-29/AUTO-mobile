import 'package:auto/core/obd/obd_connection_settings.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// Bottom sheet for configuring OBD-II Wi-Fi adapter, backend endpoint, active vehicle,
/// Android dual-network socket binding, and viewing raw ELM327 command logs.
class ObdConfigSheet extends StatefulWidget {
  const ObdConfigSheet({super.key});

  static Future<void> show(BuildContext context) async {
    await context.read<ObdConnectionProvider>().ensureSettingsLoaded();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.5),
      builder: (_) => const ObdConfigSheet(),
    );
  }

  static Future<void> showRawLogModal(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.5),
      builder: (_) => const _RawElm327LogSheet(),
    );
  }

  @override
  State<ObdConfigSheet> createState() => _ObdConfigSheetState();
}

class _ObdConfigSheetState extends State<ObdConfigSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late final TextEditingController _backendUrlController;
  late final TextEditingController _vehicleIdController;
  late String _selectedVehicleId;
  late bool _bindWifiSocket;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<ObdConnectionProvider>().settings;
    final vehiclesProvider = context.read<VehiclesProvider>();
    final initialVehicleId = vehiclesProvider.activeVehicle?.id ?? settings.vehicleId;

    _ipController = TextEditingController(text: settings.obdIp);
    _portController = TextEditingController(text: settings.obdPort.toString());
    _backendUrlController = TextEditingController(text: settings.backendBaseUrl);
    _selectedVehicleId = initialVehicleId;
    _vehicleIdController = TextEditingController(text: initialVehicleId);
    _bindWifiSocket = settings.bindWifiSocket;
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _backendUrlController.dispose();
    _vehicleIdController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final obdProvider = context.read<ObdConnectionProvider>();
      final vehiclesProvider = context.read<VehiclesProvider>();
      final effectiveVehicleId = vehiclesProvider.vehicles.isNotEmpty
          ? _selectedVehicleId
          : _vehicleIdController.text.trim();

      if (vehiclesProvider.vehicles.any((v) => v.id == effectiveVehicleId)) {
        await vehiclesProvider.selectActiveVehicleById(effectiveVehicleId);
      }

      final next = obdProvider.settings.copyWith(
        obdIp: _ipController.text.trim(),
        obdPort: int.parse(_portController.text.trim()),
        backendBaseUrl: _backendUrlController.text.trim(),
        vehicleId: effectiveVehicleId,
        bindWifiSocket: _bindWifiSocket,
      );
      await obdProvider.updateSettings(next);

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konfigurasi OBD & Backend tersimpan')),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _resetDefaults() {
    final vehicles = context.read<VehiclesProvider>().vehicles;
    final fallbackId = vehicles.isNotEmpty
        ? vehicles.first.id
        : ObdConnectionSettings.defaultVehicleId;
    setState(() {
      _ipController.text = ObdConnectionSettings.defaultObdIp;
      _portController.text = ObdConnectionSettings.defaultObdPort.toString();
      _backendUrlController.text = ObdConnectionSettings.platformDefaultBackendBaseUrl;
      _selectedVehicleId = fallbackId;
      _vehicleIdController.text = fallbackId;
      _bindWifiSocket = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final vehicles = context.watch<VehiclesProvider>().vehicles;
    final dropdownValue =
        vehicles.any((v) => v.id == _selectedVehicleId) ? _selectedVehicleId : (vehicles.isNotEmpty ? vehicles.first.id : null);

    return Container(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + bottomInset),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Konfigurasi OBD & Backend',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                  TextButton(
                    onPressed: _resetDefaults,
                    child: const Text(
                      'Reset Default',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _ConfigTextField(
                      controller: _ipController,
                      label: 'OBD Wi-Fi IP',
                      hint: '192.168.0.10',
                      keyboardType: TextInputType.url,
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ConfigTextField(
                      controller: _portController,
                      label: 'OBD Port',
                      hint: '35000',
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final parsed = int.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed < 1 || parsed > 65535) {
                          return 'Port 1-65535';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ConfigTextField(
                controller: _backendUrlController,
                label: 'Backend Base URL',
                hint: ObdConnectionSettings.platformDefaultBackendBaseUrl,
                keyboardType: TextInputType.url,
                validator: (v) {
                  final val = v?.trim() ?? '';
                  if (!val.startsWith('http://') && !val.startsWith('https://')) {
                    return 'Harus diawali http:// atau https://';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  ActionChip(
                    label: const Text(
                      'Localhost (Desktop/Web)',
                      style: TextStyle(fontSize: 11, fontFamily: 'Manrope'),
                    ),
                    onPressed: () {
                      _backendUrlController.text = 'http://localhost:3000';
                    },
                  ),
                  ActionChip(
                    label: const Text(
                      'Emulator Android (10.0.2.2)',
                      style: TextStyle(fontSize: 11, fontFamily: 'Manrope'),
                    ),
                    onPressed: () {
                      _backendUrlController.text = 'http://10.0.2.2:3000';
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'HP fisik Android? Isi IP Wi-Fi komputer (mis. http://192.168.100.65:3000).',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 10,
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 12),
              if (vehicles.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: dropdownValue,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Mobil Aktif (dari Garasi)',
                    labelStyle: const TextStyle(fontSize: 12, color: AppColors.secondary),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.black, width: 1.5),
                    ),
                  ),
                  items: vehicles
                      .map(
                        (v) => DropdownMenuItem<String>(
                          value: v.id,
                          child: Text(
                            '${v.displayName} • ${v.licensePlate}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _selectedVehicleId = value;
                        _vehicleIdController.text = value;
                      });
                    }
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Vehicle UUID: ${dropdownValue ?? _selectedVehicleId}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppColors.secondary,
                  ),
                ),
              ] else ...[
                _ConfigTextField(
                  controller: _vehicleIdController,
                  label: 'Vehicle UUID (Fallback Offline)',
                  hint: ObdConnectionSettings.defaultVehicleId,
                  validator: (v) =>
                      (v == null || v.trim().length < 8) ? 'UUID tidak valid' : null,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Daftar garasi belum termuat. Masuk akun & buka Garasi untuk memilih mobil secara otomatis.',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10,
                    color: AppColors.secondary,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.blue,
                title: const Text(
                  'Bind Socket ke Wi-Fi (Android Dual-Network)',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.black,
                  ),
                ),
                subtitle: const Text(
                  'Aktifkan untuk mobil asli (Wi-Fi OBD tanpa internet + 4G). Matikan saat dry-run ke MacBook/LAN.',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    color: AppColors.subtitleGrey,
                  ),
                ),
                value: _bindWifiSocket,
                onChanged: (val) => setState(() => _bindWifiSocket = val),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => ObdConfigSheet.showRawLogModal(context),
                  icon: const Icon(Icons.terminal, size: 16),
                  label: const Text('Lihat Raw ELM327 Log'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.black,
                    side: BorderSide(color: Colors.grey[300]!),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _saveSettings,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.black,
                    foregroundColor: AppColors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: Text(
                    _saving ? 'Menyimpan...' : 'Simpan Konfigurasi',
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfigTextField extends StatelessWidget {
  const _ConfigTextField({
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(
        fontFamily: 'Manrope',
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(fontSize: 12, color: AppColors.secondary),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.black, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.anomali),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.anomali, width: 1.5),
        ),
      ),
    );
  }
}

class _RawElm327LogSheet extends StatelessWidget {
  const _RawElm327LogSheet();

  @override
  Widget build(BuildContext context) {
    final logs = context.watch<ObdConnectionProvider>().rawLogs;

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Raw ELM327 Log (Max 50 baris)',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.black,
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Salin Log',
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: logs.isEmpty
                        ? null
                        : () {
                            final text = logs.map((e) => e.formatted).join('\n');
                            Clipboard.setData(ClipboardData(text: text));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Raw log disalin ke clipboard')),
                            );
                          },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(14),
              ),
              child: logs.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada traffic AT/PID.\nHubungkan adapter ELM327 untuk melihat log.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      itemCount: logs.length,
                      itemBuilder: (context, index) {
                        final entry = logs[logs.length - 1 - index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            entry.formatted,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFF34D399),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
