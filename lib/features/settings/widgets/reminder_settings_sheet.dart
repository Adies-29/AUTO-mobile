// Pengganti ReminderSettingsSheet. Alurnya dibalik:
//   rekomendasi sistem dulu -> satu tombol "Jadwalkan" -> form manual hanya
//   sebagai opsi lanjutan.
//
// Yang perlu kamu sambungkan (lihat parameter konstruktor):
//   - drivingProfile       : skor agresi dari model ML + statistik perjalanan
//   - currentOdometerKm    : odometer saat ini
//   - lastServiceOdometerKm: odometer saat servis terakhir
//   - firstTripDate        : isi HANYA bila user belum pernah mencatat servis,
//                            supaya hitungan dimulai dari perjalanan pertama.
// Semuanya boleh null. UI otomatis jatuh ke interval standar dan menjelaskannya.
//
// Sesuaikan path import `service_recommendation.dart` dengan struktur projectmu.

import 'package:auto/core/models/maintenance_model.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/services/service_recommendation.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ReminderSettingsSheet extends StatefulWidget {
  const ReminderSettingsSheet({
    super.key,
    this.drivingProfile,
    this.currentOdometerKm,
    this.lastServiceOdometerKm,
    this.firstTripDate,
  });

  final DrivingProfile? drivingProfile;
  final double? currentOdometerKm;
  final double? lastServiceOdometerKm;
  final DateTime? firstTripDate;

  @override
  State<ReminderSettingsSheet> createState() => _ReminderSettingsSheetState();
}

class _ReminderSettingsSheetState extends State<ReminderSettingsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _baselineController;
  late final TextEditingController _dueDateController;
  late final TextEditingController _odometerController;

  MaintenanceType _type = MaintenanceType.oilChange;

  late DateTime _baselineDate;
  double? _baselineOdo;
  bool _baselineFromTrip = false;

  late ServiceRecommendation _rec;
  late DateTime _dueDate;
  bool _manualOpen = false;
  bool _dueEdited = false;
  bool _odoEdited = false;

  // Batas maksimum per jenis perawatan. Nilai oli mengikuti aturan awal
  // (5.000 km atau 2 bulan). TODO: sesuaikan untuk jenis lain.
  ServiceIntervalConfig _configFor(MaintenanceType t) {
    if (t == MaintenanceType.oilChange) {
      return const ServiceIntervalConfig(maxKm: 5000, maxMonths: 2);
    }
    return const ServiceIntervalConfig(maxKm: 10000, maxMonths: 6);
  }

  @override
  void initState() {
    super.initState();
    final reminder = context.read<ReminderProvider>();

    _baselineFromTrip = widget.firstTripDate != null;
    _baselineDate = widget.firstTripDate ?? reminder.lastServiceDate;
    _baselineOdo = widget.lastServiceOdometerKm;

    _titleController = TextEditingController(text: _type.label);
    _baselineController = TextEditingController(
      text: reminder.formatDate(_baselineDate),
    );
    _dueDateController = TextEditingController();
    _odometerController = TextEditingController();
    _recompute();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _baselineController.dispose();
    _dueDateController.dispose();
    _odometerController.dispose();
    super.dispose();
  }

  /// Hitung ulang rekomendasi. Nilai yang sudah diedit manual tidak ditimpa.
  void _recompute() {
    final reminder = context.read<ReminderProvider>();
    _rec = ServiceRecommender.recommend(
      config: _configFor(_type),
      baselineDate: _baselineDate,
      baselineOdometerKm: _baselineOdo,
      currentOdometerKm: widget.currentOdometerKm,
      profile: widget.drivingProfile,
    );
    if (!_dueEdited) {
      _dueDate = _rec.dueDate;
      _dueDateController.text = reminder.formatDate(_dueDate);
    }
    if (!_odoEdited) {
      _odometerController.text = _rec.dueOdometerKm == null
          ? ''
          : _rec.dueOdometerKm!.round().toString();
    }
  }

  void _resetToRecommendation() {
    setState(() {
      _dueEdited = false;
      _odoEdited = false;
      _recompute();
    });
  }

  Future<DateTime?> _pickDate(DateTime initial) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            onSurface: AppColors.primary,
          ),
        ),
        child: child!,
      ),
    );
  }

  Future<void> _pickBaseline() async {
    final reminder = context.read<ReminderProvider>();
    final picked = await _pickDate(_baselineDate);
    if (picked == null || !mounted) return;
    setState(() {
      _baselineDate = picked;
      _baselineFromTrip = false;
      _baselineController.text = reminder.formatDate(picked);
      _recompute();
    });
  }

  Future<void> _pickDue() async {
    final reminder = context.read<ReminderProvider>();
    final picked = await _pickDate(_dueDate);
    if (picked == null || !mounted) return;
    setState(() {
      _dueDate = picked;
      _dueEdited = true;
      _dueDateController.text = reminder.formatDate(picked);
    });
  }

  /// "Baru saja servis": reset hitungan dari hari ini.
  Future<void> _markServicedToday() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sudah servis hari ini?'),
        content: const Text(
          'Hitungan jadwal berikutnya akan dimulai dari hari ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, sudah'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final reminder = context.read<ReminderProvider>();
    final vehicleId = context.read<VehiclesProvider>().activeVehicle?.id;
    final today = DateTime.now();
    await reminder.setLastServiceDate(today, vehicleId: vehicleId);
    if (!mounted) return;

    setState(() {
      _baselineDate = today;
      _baselineFromTrip = false;
      _baselineOdo = widget.currentOdometerKm ?? _baselineOdo;
      _baselineController.text = reminder.formatDate(today);
      _dueEdited = false;
      _odoEdited = false;
      _recompute();
    });
  }

  String? _buildNotes(ReminderProvider reminder) {
    final parts = <String>[];
    if (_type == MaintenanceType.oilChange && !_baselineFromTrip) {
      parts.add('Ganti oli terakhir: ${reminder.formatDate(_baselineDate)}');
    }
    if (!_dueEdited && _rec.usedProfile && _rec.style != null) {
      parts.add(
        'Rekomendasi sistem (gaya berkendara ${_rec.style!.label}, '
        'interval ${formatThousands(_rec.intervalKm)} km / '
        '${_rec.intervalDays} hari)',
      );
    }
    return parts.isEmpty ? null : parts.join(' • ');
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final reminder = context.read<ReminderProvider>();
    final activeVehicle = context.read<VehiclesProvider>().activeVehicle;
    final auth = context.read<AuthProvider>();

    // Jangan mencatat tanggal perjalanan pertama sebagai "servis terakhir".
    if (!_baselineFromTrip) {
      await reminder.setLastServiceDate(
        _baselineDate,
        vehicleId: activeVehicle?.id,
      );
      if (!mounted) return;
    }

    if (activeVehicle == null || !auth.isLoggedIn || auth.isOfflineSession) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Pengingat lokal tersimpan (mode offline / tanpa mobil aktif)',
            ),
          ),
        );
      return;
    }

    final rawOdo = _odometerController.text.trim();
    final targetOdo = rawOdo.isEmpty ? null : double.tryParse(rawOdo);

    try {
      await reminder.createMaintenanceSchedule(
        vehicleId: activeVehicle.id,
        type: _type,
        title: _titleController.text.trim(),
        status: MaintenanceStatus.scheduled,
        dueDate: _dueDate,
        targetOdometerKm: targetOdo,
        notes: _buildNotes(reminder),
        // Bila hitungan dimulai dari perjalanan pertama, pakai nilai yang
        // sudah tersimpan (perilaku lama), bukan tanggal perjalanan.
        lastOilDate: _baselineFromTrip
            ? reminder.lastServiceDate
            : _baselineDate,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Jadwal servis berhasil disimpan ke server'),
          ),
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

  // ---- UI ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final reminder = context.watch<ReminderProvider>();
    final activeVehicle = context.watch<VehiclesProvider>().activeVehicle;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final baselineNote = _baselineFromTrip
        ? 'Dihitung sejak perjalanan pertama, ${reminder.formatDate(_baselineDate)}'
        : 'Dihitung sejak servis terakhir, ${reminder.formatDate(_baselineDate)}';

    return Container(
      padding: EdgeInsets.fromLTRB(24, 16, 24, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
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
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Jadwal Servis',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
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
                    const SizedBox(height: 16),
                    _TypeChips(
                      selected: _type,
                      onSelected: (t) => setState(() {
                        final oldLabel = _type.label;
                        _type = t;
                        if (_titleController.text.trim().isEmpty ||
                            _titleController.text.trim() == oldLabel) {
                          _titleController.text = t.label;
                        }
                        _dueEdited = false;
                        _odoEdited = false;
                        _recompute();
                      }),
                    ),
                    const SizedBox(height: 14),
                    _RecommendationCard(
                      rec: _rec,
                      dueDateText: reminder.formatDate(_rec.dueDate),
                      baselineNote: baselineNote,
                    ),
                    const SizedBox(height: 14),
                    _DrivingStyleSection(
                      profile: widget.drivingProfile,
                      reasons: _rec.reasons,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        TextButton(
                          onPressed: _markServicedToday,
                          style: _linkStyle,
                          child: const Text('Baru saja servis?'),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _manualOpen = !_manualOpen),
                          style: _linkStyle,
                          iconAlignment: IconAlignment.end,
                          icon: AnimatedRotation(
                            turns: _manualOpen ? 0.5 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                            ),
                          ),
                          label: const Text('Atur manual'),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _manualOpen
                          ? _buildManualSection(reminder)
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: reminder.isSubmitting ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
                child: reminder.isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : Text(
                        _dueEdited
                            ? 'Simpan jadwal manual'
                            : 'Jadwalkan ${reminder.formatDate(_dueDate)}',
                        style: const TextStyle(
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
    );
  }

  static final ButtonStyle _linkStyle = TextButton.styleFrom(
    foregroundColor: AppColors.primary,
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    textStyle: const TextStyle(
      fontFamily: 'Manrope',
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
    ),
  );

  InputDecoration _fieldDecoration({String? hint, Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFFF2F2F7),
      suffixIcon: suffix,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontFamily: 'Manrope',
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _buildManualSection(ReminderProvider reminder) {
    const fieldText = TextStyle(
      fontFamily: 'Manrope',
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Judul Jadwal'),
          TextFormField(
            controller: _titleController,
            style: fieldText,
            decoration: _fieldDecoration(hint: 'Contoh: Ganti Oli Berkala'),
            validator: (v) {
              final t = v?.trim() ?? '';
              if (t.isEmpty) return 'Judul jadwal wajib diisi';
              if (t.length > 200) return 'Maksimal 200 karakter';
              return null;
            },
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Terakhir servis'),
                    TextField(
                      controller: _baselineController,
                      readOnly: true,
                      onTap: _pickBaseline,
                      style: fieldText,
                      decoration: _fieldDecoration(
                        suffix: const Icon(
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
                    _label('Tanggal target'),
                    TextField(
                      controller: _dueDateController,
                      readOnly: true,
                      onTap: _pickDue,
                      style: fieldText,
                      decoration: _fieldDecoration(
                        suffix: const Icon(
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
          _label('Target odometer km (opsional)'),
          TextFormField(
            controller: _odometerController,
            keyboardType: TextInputType.number,
            style: fieldText,
            decoration: _fieldDecoration(hint: 'Contoh: 25000'),
            onChanged: (_) => _odoEdited = true,
            validator: (v) {
              final raw = v?.trim() ?? '';
              if (raw.isEmpty) return null;
              final parsed = double.tryParse(raw);
              if (parsed == null || parsed < 0) return 'Odometer >= 0';
              return null;
            },
          ),
          if (_dueEdited || _odoEdited)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _resetToRecommendation,
                style: _linkStyle,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                label: const Text('Kembali ke rekomendasi sistem'),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pilihan jenis perawatan
// ---------------------------------------------------------------------------

class _TypeChips extends StatelessWidget {
  const _TypeChips({required this.selected, required this.onSelected});
  final MaintenanceType selected;
  final ValueChanged<MaintenanceType> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final t in MaintenanceType.values) ...[
            GestureDetector(
              onTap: () => onSelected(t),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                constraints: const BoxConstraints(minHeight: 40),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: t == selected
                      ? AppColors.primary
                      : const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  t.label,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: t == selected
                        ? AppColors.white
                        : AppColors.secondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kartu rekomendasi utama
// ---------------------------------------------------------------------------

Color _urgencyColor(ServiceUrgency u) => switch (u) {
  ServiceUrgency.onTrack => AppColors.success,
  ServiceUrgency.soon => AppColors.warning,
  ServiceUrgency.overdue => AppColors.anomali,
};

Color _urgencyOn(ServiceUrgency u) =>
    u == ServiceUrgency.soon ? AppColors.primary : AppColors.white;

String _urgencyLabel(ServiceUrgency u) => switch (u) {
  ServiceUrgency.onTrack => 'Sesuai jadwal',
  ServiceUrgency.soon => 'Segera servis',
  ServiceUrgency.overdue => 'Terlambat',
};

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.rec,
    required this.dueDateText,
    required this.baselineNote,
  });

  final ServiceRecommendation rec;
  final String dueDateText;
  final String baselineNote;

  @override
  Widget build(BuildContext context) {
    final color = _urgencyColor(rec.urgency);
    final overdue = rec.urgency == ServiceUrgency.overdue;
    final headline = overdue ? 'Waktunya servis' : '${rec.daysLeft} hari lagi';

    final sub = StringBuffer(dueDateText);
    if (rec.dueOdometerKm != null) {
      sub.write(' • odometer ${formatThousands(rec.dueOdometerKm!)} km');
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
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
              const Expanded(
                child: Text(
                  'Servis berikutnya',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _urgencyLabel(rec.urgency),
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: _urgencyOn(rec.urgency),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            headline,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 30,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub.toString(),
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 14),
          _ProgressRow(
            label: 'Waktu',
            value: '${rec.elapsedDays} / ${rec.intervalDays} hari',
            progress: rec.timeProgress,
            color: color,
          ),
          if (rec.kmProgress != null) ...[
            const SizedBox(height: 10),
            _ProgressRow(
              label: 'Jarak',
              value:
                  '${formatThousands(rec.kmUsed!)} / ${formatThousands(rec.intervalKm)} km',
              progress: rec.kmProgress!,
              color: color,
            ),
          ],
          const SizedBox(height: 12),
          Text(
            baselineNote,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 11,
              color: AppColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.label,
    required this.value,
    required this.progress,
    required this.color,
  });

  final String label;
  final String value;
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0).toDouble();
    return Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.secondary,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: target),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              backgroundColor: AppColors.border,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Gaya berkendara + alasan rekomendasi
// ---------------------------------------------------------------------------

class _DrivingStyleSection extends StatelessWidget {
  const _DrivingStyleSection({required this.profile, required this.reasons});
  final DrivingProfile? profile;
  final List<String> reasons;

  @override
  Widget build(BuildContext context) {
    final reliable = profile?.isReliable ?? false;
    final active = reliable ? profile!.style : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Gaya berkendara kamu',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final s in DrivingStyle.values) ...[
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s == active
                        ? AppColors.primary
                        : const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    s.label,
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: s == active
                          ? AppColors.white
                          : AppColors.statusGrey,
                    ),
                  ),
                ),
              ),
              if (s != DrivingStyle.values.last) const SizedBox(width: 6),
            ],
          ],
        ),
        if (!reliable) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: profile?.analysisProgress ?? 0,
                    minHeight: 4,
                    backgroundColor: AppColors.border,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Menganalisis ${((profile?.analysisProgress ?? 0) * 100).round()}%',
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        const Text(
          'Kenapa jadwal ini?',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 6),
        for (final r in reasons)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.secondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r,
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 12,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                      color: AppColors.secondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
