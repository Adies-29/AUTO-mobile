import 'package:auto/core/models/maintenance_model.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ReminderSettingsSheet extends StatefulWidget {
  const ReminderSettingsSheet({super.key});

  @override
  State<ReminderSettingsSheet> createState() => _ReminderSettingsSheetState();
}

class _ReminderSettingsSheetState extends State<ReminderSettingsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _oilDateController;
  late final TextEditingController _dueDateController;
  late final TextEditingController _titleController;
  late final TextEditingController _odometerController;

  MaintenanceType _selectedType = MaintenanceType.oilChange;
  late DateTime _selectedOilDate;
  late DateTime _selectedDueDate;

  @override
  void initState() {
    super.initState();
    final provider = context.read<ReminderProvider>();
    _selectedOilDate = provider.lastServiceDate;
    _selectedDueDate = ReminderProvider.addMonths(_selectedOilDate, 3);
    _oilDateController = TextEditingController(
      text: provider.formatDate(_selectedOilDate),
    );
    _dueDateController = TextEditingController(
      text: provider.formatDate(_selectedDueDate),
    );
    _titleController = TextEditingController(text: _selectedType.label);
    _odometerController = TextEditingController();
  }

  @override
  void dispose() {
    _oilDateController.dispose();
    _dueDateController.dispose();
    _titleController.dispose();
    _odometerController.dispose();
    super.dispose();
  }

  Future<void> _pickOilDate(BuildContext context) async {
    final provider = context.read<ReminderProvider>();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedOilDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.primary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      await provider.setLastServiceDate(picked);
      if (!mounted) return;
      setState(() {
        _selectedOilDate = picked;
        _oilDateController.text = provider.formatDate(picked);
        if (_selectedType == MaintenanceType.oilChange) {
          _selectedDueDate = ReminderProvider.addMonths(picked, 3);
          _dueDateController.text = provider.formatDate(_selectedDueDate);
        }
      });
    }
  }

  Future<void> _pickDueDate(BuildContext context) async {
    final provider = context.read<ReminderProvider>();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.primary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedDueDate = picked;
        _dueDateController.text = provider.formatDate(picked);
      });
    }
  }

  Future<void> _saveAndSchedule() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final reminder = context.read<ReminderProvider>();
    final activeVehicle = context.read<VehiclesProvider>().activeVehicle;
    final auth = context.read<AuthProvider>();

    await reminder.setLastServiceDate(
      _selectedOilDate,
      vehicleId: activeVehicle?.id,
    );
    if (!mounted) return;

    if (activeVehicle == null || !auth.isLoggedIn || auth.isOfflineSession) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Pengingat lokal tersimpan (mode offline / tanpa mobil aktif)'),
          ),
        );
      return;
    }

    final targetOdo = _odometerController.text.trim().isEmpty
        ? null
        : double.tryParse(_odometerController.text.trim());

    try {
      await reminder.createMaintenanceSchedule(
        vehicleId: activeVehicle.id,
        type: _selectedType,
        title: _titleController.text.trim(),
        status: MaintenanceStatus.scheduled,
        dueDate: _selectedDueDate,
        targetOdometerKm: targetOdo,
        notes: _selectedType == MaintenanceType.oilChange
            ? 'Ganti oli terakhir: ${reminder.formatDate(_selectedOilDate)}'
            : null,
        lastOilDate: _selectedOilDate,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Jadwal servis berhasil disimpan ke server')),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal menyimpan jadwal ke server: $e')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ReminderProvider>();
    final activeVehicle = context.watch<VehiclesProvider>().activeVehicle;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomInset),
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
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.black.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.calendar_month_rounded,
                      color: AppColors.black,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Atur Jadwal Servis',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          activeVehicle != null
                              ? '${activeVehicle.displayName} • ${activeVehicle.licensePlate}'
                              : 'Pilih mobil aktif di Garasi untuk sinkronisasi server',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
              if (activeVehicle == null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Pilih mobil aktif di Garasi untuk sinkronisasi ke server; perubahan tetap disimpan lokal.',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                'Jenis Perawatan',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<MaintenanceType>(
                initialValue: _selectedType,
                isExpanded: true,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFFF2F2F7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                items: MaintenanceType.values
                    .map(
                      (type) => DropdownMenuItem<MaintenanceType>(
                        value: type,
                        child: Text(
                          '${type.label} (${type.wireValue})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    final oldLabel = _selectedType.label;
                    _selectedType = value;
                    if (_titleController.text.trim().isEmpty ||
                        _titleController.text.trim() == oldLabel) {
                      _titleController.text = value.label;
                    }
                  });
                },
              ),
              const SizedBox(height: 14),
              const Text(
                'Judul Jadwal',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _titleController,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Contoh: Ganti Oli Berkala',
                  filled: true,
                  fillColor: const Color(0xFFF2F2F7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                validator: (v) {
                  final trimmed = v?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Judul jadwal wajib diisi';
                  if (trimmed.length > 200) return 'Maksimal 200 karakter';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Terakhir Ganti Oli',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _oilDateController,
                          readOnly: true,
                          onTap: () => _pickOilDate(context),
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFFF2F2F7),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            suffixIcon: const Icon(
                              Icons.history,
                              size: 18,
                              color: AppColors.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tanggal Target Servis',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _dueDateController,
                          readOnly: true,
                          onTap: () => _pickDueDate(context),
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFFF2F2F7),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                              color: AppColors.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Target Odometer km (Opsional)',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _odometerController,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Contoh: 25000',
                  filled: true,
                  fillColor: const Color(0xFFF2F2F7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                validator: (v) {
                  final raw = v?.trim() ?? '';
                  if (raw.isEmpty) return null;
                  final parsed = double.tryParse(raw);
                  if (parsed == null || parsed < 0) return 'Odometer >= 0';
                  return null;
                },
              ),
              const SizedBox(height: 18),
              const Divider(color: AppColors.border),
              const SizedBox(height: 12),
              const Text(
                'Estimasi Servis Berikutnya (Ketuk untuk pakai)',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              _buildPredictionCard(
                'Ganti Oli (3 Bulan)',
                ReminderProvider.addMonths(_selectedOilDate, 3),
                provider,
              ),
              const SizedBox(height: 8),
              _buildPredictionCard(
                'Servis Besar (6 Bulan)',
                ReminderProvider.addMonths(_selectedOilDate, 6),
                provider,
              ),
              const SizedBox(height: 8),
              _buildPredictionCard(
                'Servis Tahunan (1 Tahun)',
                ReminderProvider.addMonths(_selectedOilDate, 12),
                provider,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: provider.isSubmitting ? null : _saveAndSchedule,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: provider.isSubmitting
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Menyimpan...',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        )
                      : const Text(
                          'Simpan & Jadwalkan',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 15,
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

  Widget _buildPredictionCard(
    String title,
    DateTime targetDate,
    ReminderProvider provider,
  ) {
    return InkWell(
      onTap: () {
        setState(() {
          _selectedDueDate = targetDate;
          _dueDateController.text = provider.formatDate(targetDate);
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9F9F9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                color: AppColors.secondary,
              ),
            ),
            Text(
              provider.formatDate(targetDate),
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
