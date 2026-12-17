import 'dart:async';
import 'dart:typed_data';

import 'package:auto/core/models/vehicle_identification_model.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/shared/widgets/dialog_kenapadaftar_mobil.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

class PickedVehiclePhoto {
  const PickedVehiclePhoto({
    required this.bytes,
    required this.filename,
    this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String? mimeType;
}

class _VehicleAutoFillDraft {
  const _VehicleAutoFillDraft({
    required this.brand,
    required this.model,
    this.engineCapacityCc,
    required this.sourceLabel,
    this.confidence,
    required this.revision,
  });

  final String brand;
  final String model;
  final int? engineCapacityCc;
  final String sourceLabel;
  final double? confidence;
  final int revision;
}

typedef VehicleImagePicker = Future<PickedVehiclePhoto?> Function(
  ImageSource source,
);

class DialogTambahMobil extends StatefulWidget {
  const DialogTambahMobil({super.key, this.imagePickerOverride});

  final VehicleImagePicker? imagePickerOverride;

  @override
  State<DialogTambahMobil> createState() => _DialogTambahMobilState();
}

class _DialogTambahMobilState extends State<DialogTambahMobil>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  _VehicleAutoFillDraft? _autoFillDraft;
  int _draftRevision = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _applyPhotoDraft({
    required String brand,
    required String model,
    int? engineCapacityCc,
    required String sourceLabel,
    double? confidence,
  }) {
    setState(() {
      _draftRevision += 1;
      _autoFillDraft = _VehicleAutoFillDraft(
        brand: brand,
        model: model,
        engineCapacityCc: engineCapacityCc,
        sourceLabel: sourceLabel,
        confidence: confidence,
        revision: _draftRevision,
      );
    });
    _tabController.animateTo(0);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Data merek & model diisi dari foto. Lengkapi plat nomor & tahun.',
          ),
        ),
      );
  }

  void _switchToManualTab() {
    _tabController.animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Daftarkan Mobil anda',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFamily: 'Manrope',
            color: Colors.black,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.black,
          unselectedLabelColor: AppColors.secondary,
          indicatorColor: AppColors.blue,
          indicatorWeight: 3,
          labelStyle: const TextStyle(
            fontFamily: 'Manrope',
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
          unselectedLabelStyle: const TextStyle(
            fontFamily: 'Manrope',
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
          tabs: const [
            Tab(text: 'Isi Manual'),
            Tab(text: 'Foto Mobil'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _ManualFormTab(autoFillDraft: _autoFillDraft),
          _ScanFotoTab(
            imagePickerOverride: widget.imagePickerOverride,
            onApplyDraft: _applyPhotoDraft,
            onSwitchToManual: _switchToManualTab,
          ),
        ],
      ),
    );
  }
}

class _ManualFormTab extends StatefulWidget {
  const _ManualFormTab({this.autoFillDraft});

  final _VehicleAutoFillDraft? autoFillDraft;

  @override
  State<_ManualFormTab> createState() => _ManualFormTabState();
}

class _ManualFormTabState extends State<_ManualFormTab>
    with AutomaticKeepAliveClientMixin {
  final _formKey = GlobalKey<FormState>();
  final _plateController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController();
  final _vinController = TextEditingController();
  final _ccController = TextEditingController();
  final _odometerController = TextEditingController();
  final _dateController = TextEditingController();

  DateTime? _selectedOilDate;
  bool _showAutoFillBanner = false;
  _VehicleAutoFillDraft? _appliedDraft;

  final List<Map<String, String>> _presetCars = const [
    {
      'full': 'Toyota Avanza G 2022',
      'brand': 'Toyota',
      'model': 'Avanza G',
      'year': '2022',
    },
    {
      'full': 'Honda Brio 2023',
      'brand': 'Honda',
      'model': 'Brio',
      'year': '2023',
    },
    {
      'full': 'Hyundai Creta 2023',
      'brand': 'Hyundai',
      'model': 'Creta',
      'year': '2023',
    },
    {
      'full': 'Toyota Kijang Innova 2022',
      'brand': 'Toyota',
      'model': 'Kijang Innova',
      'year': '2022',
    },
    {
      'full': 'Daihatsu Gran Max 2021',
      'brand': 'Daihatsu',
      'model': 'Gran Max',
      'year': '2021',
    },
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.autoFillDraft != null) {
      _applyDraftToControllers(widget.autoFillDraft!, notify: false);
    }
  }

  @override
  void didUpdateWidget(covariant _ManualFormTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.autoFillDraft;
    if (incoming != null &&
        incoming.revision != oldWidget.autoFillDraft?.revision) {
      _applyDraftToControllers(incoming, notify: true);
    }
  }

  void _applyDraftToControllers(
    _VehicleAutoFillDraft draft, {
    required bool notify,
  }) {
    _brandController.text = draft.brand;
    _modelController.text = draft.model;
    _ccController.text = draft.engineCapacityCc != null
        ? draft.engineCapacityCc.toString()
        : '';

    if (notify) {
      setState(() {
        _appliedDraft = draft;
        _showAutoFillBanner = true;
      });
    } else {
      _appliedDraft = draft;
      _showAutoFillBanner = true;
    }
  }

  @override
  void dispose() {
    _plateController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _vinController.dispose();
    _ccController.dispose();
    _odometerController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedOilDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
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
        _selectedOilDate = picked;
        _dateController.text = '${picked.day}/${picked.month}/${picked.year}';
      });
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final provider = context.read<VehiclesProvider>();
    final reminder = context.read<ReminderProvider>();
    final year = int.parse(_yearController.text.trim());
    final cc = _ccController.text.trim().isEmpty
        ? null
        : int.tryParse(_ccController.text.trim());
    final odometer = _odometerController.text.trim().isEmpty
        ? null
        : double.tryParse(_odometerController.text.trim());

    try {
      await provider.addVehicle(
        licensePlate: _plateController.text.trim(),
        brand: _brandController.text.trim(),
        model: _modelController.text.trim(),
        year: year,
        vin: _vinController.text.trim().isEmpty
            ? null
            : _vinController.text.trim(),
        engineCapacityCc: cc,
        currentOdometerKm: odometer,
      );

      if (_selectedOilDate != null) {
        reminder.setLastServiceDate(_selectedOilDate!);
      }

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Mobil berhasil didaftarkan ke garasi')),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Gagal mendaftarkan mobil: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isSubmitting = context.watch<VehiclesProvider>().isSubmitting;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenPadding,
              vertical: 16,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_showAutoFillBanner && _appliedDraft != null) ...[
                    _AutoFillBanner(
                      draft: _appliedDraft!,
                      onDismiss: () {
                        setState(() => _showAutoFillBanner = false);
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  _buildLabel(
                    'Pilih Cepat Preset Mobil (Opsional)',
                    requiredField: false,
                  ),
                  const SizedBox(height: 8),
                  Autocomplete<Map<String, String>>(
                    displayStringForOption: (option) => option['full']!,
                    optionsBuilder: (textEditingValue) {
                      if (textEditingValue.text.isEmpty) {
                        return _presetCars;
                      }
                      return _presetCars.where((option) {
                        return option['full']!.toLowerCase().contains(
                          textEditingValue.text.toLowerCase(),
                        );
                      });
                    },
                    onSelected: (selection) {
                      setState(() {
                        _brandController.text = selection['brand']!;
                        _modelController.text = selection['model']!;
                        _yearController.text = selection['year']!;
                      });
                    },
                    fieldViewBuilder:
                        (context, textController, focusNode, onSubmitted) {
                          return TextField(
                            controller: textController,
                            focusNode: focusNode,
                            style: const TextStyle(
                              fontSize: 13,
                              fontFamily: 'Manrope',
                              color: AppColors.black,
                            ),
                            decoration: _buildInputDecoration(
                              'Ketik atau pilih preset (Cth: Honda Brio 2023)...',
                            ),
                          );
                        },
                  ),
                  const SizedBox(height: 18),
                  _buildLabel('Plat Nomor'),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _plateController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'Manrope',
                      color: AppColors.black,
                    ),
                    decoration: _buildInputDecoration('Contoh: B 1234 OBD'),
                    validator: (v) {
                      final trimmed = v?.trim() ?? '';
                      if (trimmed.isEmpty) return 'Plat nomor wajib diisi';
                      if (trimmed.length > 30) return 'Maksimal 30 karakter';
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Merek'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _brandController,
                              style: const TextStyle(
                                fontSize: 13,
                                fontFamily: 'Manrope',
                                color: AppColors.black,
                              ),
                              decoration: _buildInputDecoration(
                                'Toyota / Honda...',
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Merek wajib diisi'
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Model'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _modelController,
                              style: const TextStyle(
                                fontSize: 13,
                                fontFamily: 'Manrope',
                                color: AppColors.black,
                              ),
                              decoration: _buildInputDecoration(
                                'Avanza / Brio...',
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Model wajib diisi'
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Tahun'),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _yearController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontSize: 13,
                                fontFamily: 'Manrope',
                                color: AppColors.black,
                              ),
                              decoration: _buildInputDecoration('2022'),
                              validator: (v) {
                                final parsed = int.tryParse(v?.trim() ?? '');
                                if (parsed == null ||
                                    parsed < 1980 ||
                                    parsed > 2030) {
                                  return 'Tahun 1980-2030';
                                }
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Kapasitas (cc)', requiredField: false),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _ccController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontSize: 13,
                                fontFamily: 'Manrope',
                                color: AppColors.black,
                              ),
                              decoration: _buildInputDecoration('1500'),
                              validator: (v) {
                                final raw = v?.trim() ?? '';
                                if (raw.isEmpty) return null;
                                final parsed = int.tryParse(raw);
                                if (parsed == null ||
                                    parsed < 100 ||
                                    parsed > 15000) {
                                  return '100-15000 cc';
                                }
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _buildLabel('Odometer (km)', requiredField: false),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _odometerController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'Manrope',
                      color: AppColors.black,
                    ),
                    decoration: _buildInputDecoration('Contoh: 15000'),
                    validator: (v) {
                      final raw = v?.trim() ?? '';
                      if (raw.isEmpty) return null;
                      final parsed = double.tryParse(raw);
                      if (parsed == null || parsed < 0) return 'Odometer >= 0';
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),
                  _buildLabel(
                    'Nomor Rangka / VIN (Opsional)',
                    requiredField: false,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _vinController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'Manrope',
                      color: AppColors.black,
                    ),
                    decoration: _buildInputDecoration(
                      'Contoh: MHKA4DA2J00000099',
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildLabel(
                    'Terakhir Ganti Oli (Opsional)',
                    requiredField: false,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _dateController,
                    readOnly: true,
                    onTap: () => _selectDate(context),
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'Manrope',
                      color: AppColors.black,
                    ),
                    decoration: _buildInputDecoration('Pilih Tanggal...')
                        .copyWith(
                          suffixIcon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 18,
                            color: AppColors.secondary,
                          ),
                        ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: TextButton(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => const DialogDaftarkanMobil(),
                        );
                      },
                      child: const Text(
                        'Mengapa saya harus mendaftarkan mobil saya ?',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF9E9E9E),
                          fontFamily: 'Manrope',
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Simpan Data',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLabel(String text, {bool requiredField = true}) {
    return RichText(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: AppColors.black,
          fontFamily: 'Manrope',
        ),
        children: [
          if (requiredField)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
        ],
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: Color(0xFF9E9E9E),
        fontFamily: 'Manrope',
      ),
      filled: true,
      fillColor: const Color(0xFFF2F2F7),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide.none,
      ),
    );
  }
}

class _AutoFillBanner extends StatelessWidget {
  const _AutoFillBanner({required this.draft, required this.onDismiss});

  final _VehicleAutoFillDraft draft;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final pct = draft.confidence != null
        ? ' (${(draft.confidence! * 100).round()}%)'
        : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.auto_awesome, size: 18, color: AppColors.success),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Data diisi dari foto: ${draft.brand} ${draft.model}$pct',
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${draft.sourceLabel}. Lengkapi Plat Nomor & Tahun produksi, seluruh kolom tetap dapat diedit.',
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11.5,
                    color: AppColors.secondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 18, color: AppColors.secondary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: 'Tutup info auto-fill',
          ),
        ],
      ),
    );
  }
}

class _ScanFotoTab extends StatefulWidget {
  const _ScanFotoTab({
    this.imagePickerOverride,
    required this.onApplyDraft,
    required this.onSwitchToManual,
  });

  final VehicleImagePicker? imagePickerOverride;
  final void Function({
    required String brand,
    required String model,
    int? engineCapacityCc,
    required String sourceLabel,
    double? confidence,
  })
  onApplyDraft;
  final VoidCallback onSwitchToManual;

  @override
  State<_ScanFotoTab> createState() => _ScanFotoTabState();
}

class _ScanFotoTabState extends State<_ScanFotoTab>
    with AutomaticKeepAliveClientMixin {
  static const List<String> _supportedModels = [
    'Gran Max',
    'Brio',
    'Creta',
    'Avanza G',
    'Kijang Innova',
  ];

  final ImagePicker _picker = ImagePicker();

  Uint8List? _selectedBytes;
  bool _isAnalyzing = false;
  VehicleIdentificationResult? _result;
  String? _errorMessage;

  @override
  bool get wantKeepAlive => true;

  Future<PickedVehiclePhoto?> _pickImage(ImageSource source) async {
    if (widget.imagePickerOverride != null) {
      return widget.imagePickerOverride!(source);
    }

    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (file == null) return null;

    final bytes = await file.readAsBytes();
    final filename = file.name.trim().isNotEmpty
        ? file.name.trim()
        : 'vehicle.jpg';
    return PickedVehiclePhoto(
      bytes: bytes,
      filename: filename,
      mimeType: _resolveMimeType(file.mimeType, filename),
    );
  }

  String _resolveMimeType(String? rawMime, String filename) {
    final trimmed = rawMime?.trim().toLowerCase() ?? '';
    if (trimmed == 'image/jpeg' ||
        trimmed == 'image/png' ||
        trimmed == 'image/webp') {
      return trimmed;
    }
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _handlePickAndIdentify(ImageSource source) async {
    if (_isAnalyzing) return;

    PickedVehiclePhoto? picked;
    try {
      picked = await _pickImage(source);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Kamera atau galeri tidak bisa dibuka. Periksa izin aplikasi di pengaturan perangkat.';
      });
      return;
    }

    if (picked == null || !mounted) {
      return;
    }

    setState(() {
      _selectedBytes = picked!.bytes;
      _isAnalyzing = true;
      _result = null;
      _errorMessage = null;
    });

    final provider = context.read<VehiclesProvider>();
    try {
      final result = await provider.identifyVehicleFromPhoto(
        bytes: picked.bytes,
        filename: picked.filename,
        mimeType: picked.mimeType,
      );
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _result = result;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _result = null;
        // Pesan teknis (exception) tidak ditampilkan ke user.
        _errorMessage = 'Foto belum bisa diproses. Periksa koneksi internet lalu coba lagi.';
      });
    }
  }

  void _resetToInitial() {
    setState(() {
      _selectedBytes = null;
      _isAnalyzing = false;
      _result = null;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_isAnalyzing && _selectedBytes != null) {
      return _buildAnalyzingState();
    }

    if (_errorMessage != null) {
      return _buildFailureState(
        title: 'Foto Belum Bisa Diproses',
        description: _errorMessage!,
      );
    }

    final result = _result;
    if (result != null && _selectedBytes != null) {
      switch (result.status) {
        case VehicleIdentificationStatus.matched:
          if (result.prediction != null) {
            return _buildMatchedState(result, result.prediction!);
          }
          return _buildFailureState(
            title: 'Mobil Tidak Terlihat di Foto',
            description: _noVehicleMessage(result.reason),
            cardColor: const Color(0xFFFFF0EE),
          );
        case VehicleIdentificationStatus.unsupportedVehicle:
          return _buildUnsupportedState();
        case VehicleIdentificationStatus.lowConfidence:
          return _buildLowConfidenceState(result);
        case VehicleIdentificationStatus.noVehicleDetected:
          return _buildFailureState(
            title: 'Mobil Tidak Terlihat di Foto',
            description: _noVehicleMessage(result.reason),
            cardColor: const Color(0xFFFFF0EE),
          );
      }
    }

    return _buildInitialState();
  }

  String _noVehicleMessage(String? reason) {
    switch (reason) {
      case 'too_small_or_low_conf':
        return 'Mobil terlalu kecil atau kurang jelas di foto. Dekatkan kamera dari sudut serong depan dan pastikan cahayanya terang.';
      case 'non_car_dominant':
        return 'Ada objek lain (orang atau motor) yang lebih menonjol di foto. Pastikan seluruh bodi mobil terlihat dan terang.';
      case 'not_a_car':
      default:
        return 'Pastikan seluruh bodi mobil terlihat jelas dan terang dari sudut serong depan.';
    }
  }

  Widget _buildInitialState() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border, width: 1.5),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(
                          color: AppColors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.photo_camera_outlined,
                          size: 36,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Foto dari sudut serong depan agar seluruh bodi mobil terlihat jelas',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Pastikan cahaya cukup terang dan mobil tidak terpotong atau terhalang objek lain.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12.5,
                          color: AppColors.secondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Model yang bisa dikenali otomatis:',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _supportedModels
                      .map(
                        (model) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2F2F7),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            model,
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: Column(
            children: [
              _primaryButton(
                label: 'Ambil Foto (Kamera)',
                icon: Icons.camera_alt_outlined,
                onPressed: () => _handlePickAndIdentify(ImageSource.camera),
              ),
              const SizedBox(height: 10),
              _outlinedButton(
                label: 'Pilih dari Galeri',
                icon: Icons.photo_library_outlined,
                onPressed: () => _handlePickAndIdentify(ImageSource.gallery),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAnalyzingState() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    _buildPhotoPreview(_selectedBytes!),
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.35),
                          child: const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sedang mengenali mobil...',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Mohon tunggu sebentar, kami sedang mencocokkan foto dengan model mobil.',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 13,
                          color: AppColors.secondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: _primaryButton(label: 'Memproses...', onPressed: null),
        ),
      ],
    );
  }

  // Berhasil: tidak ada persentase, cukup "Mobil Dikenali".
  Widget _buildMatchedState(
    VehicleIdentificationResult result,
    VehiclePredictionCandidate prediction,
  ) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              children: [
                _buildPhotoPreview(_selectedBytes!),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: _resultCardDecoration(const Color(0xFFEAF7EF)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            color: AppColors.success,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Mobil Dikenali',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(
                        height: 1,
                        color: AppColors.success.withValues(alpha: 0.25),
                      ),
                      const SizedBox(height: 12),
                      _specRow('Merek', prediction.brand),
                      const SizedBox(height: 6),
                      _specRow('Model', prediction.model),
                      const SizedBox(height: 6),
                      _specRow(
                        'Kapasitas Mesin',
                        prediction.suggestedEngineCapacityCc != null
                            ? '${prediction.suggestedEngineCapacityCc} cc'
                            : '-',
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Sudah sesuai? Lanjutkan untuk melengkapi data mobil.',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          color: AppColors.secondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: Column(
            children: [
              _primaryButton(
                label: 'Lanjutkan',
                onPressed: () {
                  widget.onApplyDraft(
                    brand: prediction.brand,
                    model: prediction.model,
                    engineCapacityCc: prediction.suggestedEngineCapacityCc,
                    sourceLabel: 'Dikenali dari foto',
                    confidence: prediction.confidence,
                  );
                },
              ),
              const SizedBox(height: 10),
              _outlinedButton(label: 'Foto Ulang', onPressed: _resetToInitial),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUnsupportedState() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              children: [
                _buildPhotoPreview(_selectedBytes!),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: _resultCardDecoration(const Color(0xFFEDF4FF)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: AppColors.blueAccent,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Mobil Ini Belum Bisa Dikenali Otomatis',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Mobil terlihat di foto, tapi modelnya belum ada di daftar yang bisa dikenali (${_supportedModels.join(', ')}). Silakan isi data mobil secara manual.',
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 13,
                          color: AppColors.secondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: Column(
            children: [
              _primaryButton(
                label: 'Isi Data Manual',
                onPressed: widget.onSwitchToManual,
              ),
              const SizedBox(height: 10),
              _outlinedButton(label: 'Foto Ulang', onPressed: _resetToInitial),
            ],
          ),
        ),
      ],
    );
  }

  // Foto kurang jelas: anjurkan foto ulang (tombol utama). Bila ternyata
  // mobilnya memang salah satu saran, user bisa langsung menambahkannya.
  Widget _buildLowConfidenceState(VehicleIdentificationResult result) {
    final candidates = result.topCandidates.take(3).toList(growable: false);

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              children: [
                _buildPhotoPreview(_selectedBytes!),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: _resultCardDecoration(const Color(0xFFFFF5E5)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.warning,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Foto Kurang Jelas',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Sebaiknya foto ulang dari sudut serong depan dengan cahaya yang terang.',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          color: AppColors.secondary,
                          height: 1.4,
                        ),
                      ),
                      if (candidates.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const Text(
                          'Kalau salah satu ini benar mobilmu, tambahkan:',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...candidates.map(
                          (candidate) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                widget.onApplyDraft(
                                  brand: candidate.brand,
                                  model: candidate.model,
                                  engineCapacityCc:
                                      candidate.suggestedEngineCapacityCc,
                                  sourceLabel: 'Dipilih dari saran',
                                  confidence: candidate.confidence,
                                );
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x12000000),
                                      blurRadius: 6,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${candidate.brand} ${candidate.model}',
                                            style: const TextStyle(
                                              fontFamily: 'Manrope',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          if (candidate
                                                  .suggestedEngineCapacityCc !=
                                              null)
                                            Text(
                                              '${candidate.suggestedEngineCapacityCc} cc',
                                              style: const TextStyle(
                                                fontFamily: 'Manrope',
                                                fontSize: 11.5,
                                                color: AppColors.secondary,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        'Tambahkan',
                                        style: TextStyle(
                                          fontFamily: 'Manrope',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: Column(
            children: [
              _primaryButton(label: 'Foto Ulang', onPressed: _resetToInitial),
              const SizedBox(height: 10),
              _outlinedButton(
                label: 'Isi Data Manual',
                onPressed: widget.onSwitchToManual,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFailureState({
    required String title,
    required String description,
    Color cardColor = AppColors.white,
  }) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              children: [
                if (_selectedBytes != null) ...[
                  _buildPhotoPreview(_selectedBytes!),
                  const SizedBox(height: 18),
                ],
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppColors.anomali,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        description,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 13,
                          color: AppColors.secondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            0,
            AppSpacing.screenPadding,
            AppSpacing.screenPadding,
          ),
          child: Column(
            children: [
              _primaryButton(label: 'Foto Ulang', onPressed: _resetToInitial),
              const SizedBox(height: 10),
              _outlinedButton(
                label: 'Isi Data Manual',
                onPressed: widget.onSwitchToManual,
              ),
            ],
          ),
        ),
      ],
    );
  }

  BoxDecoration _resultCardDecoration(Color color) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 10,
          offset: Offset(0, 4),
        ),
      ],
    );
  }

  Widget _buildPhotoPreview(Uint8List bytes) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.memory(
        bytes,
        width: double.infinity,
        height: 200,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: double.infinity,
          height: 200,
          color: const Color(0xFFF2F2F7),
          alignment: Alignment.center,
          child: const Icon(
            Icons.directions_car_outlined,
            size: 54,
            color: AppColors.secondary,
          ),
        ),
      ),
    );
  }

  Widget _specRow(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              color: AppColors.secondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _primaryButton({
    required String label,
    IconData? icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 19),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _outlinedButton({
    required String label,
    IconData? icon,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.border, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 19),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
