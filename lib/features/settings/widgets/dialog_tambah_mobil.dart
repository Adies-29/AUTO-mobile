import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/shared/widgets/dialog_kenapadaftar_mobil.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DialogTambahMobil extends StatelessWidget {
  const DialogTambahMobil({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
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
          bottom: const TabBar(
            labelColor: AppColors.black,
            unselectedLabelColor: AppColors.secondary,
            indicatorColor: AppColors.blue,
            indicatorWeight: 3,
            labelStyle: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
            unselectedLabelStyle: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
            tabs: [
              Tab(text: 'Isi Manual'),
              Tab(text: 'Foto Mobil'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _ManualFormTab(),
            _ScanFotoTab(),
          ],
        ),
      ),
    );
  }
}

class _ManualFormTab extends StatefulWidget {
  const _ManualFormTab();

  @override
  State<_ManualFormTab> createState() => _ManualFormTabState();
}

class _ManualFormTabState extends State<_ManualFormTab> {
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

  final List<Map<String, String>> _presetCars = const [
    {'full': 'Toyota Avanza 2022', 'brand': 'Toyota', 'model': 'Avanza', 'year': '2022'},
    {'full': 'Honda Brio 2023', 'brand': 'Honda', 'model': 'Brio', 'year': '2023'},
    {'full': 'Mitsubishi Xpander 2021', 'brand': 'Mitsubishi', 'model': 'Xpander', 'year': '2021'},
    {'full': 'Suzuki Ertiga 2020', 'brand': 'Suzuki', 'model': 'Ertiga', 'year': '2020'},
    {'full': 'Daihatsu Terios 2022', 'brand': 'Daihatsu', 'model': 'Terios', 'year': '2022'},
  ];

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
        vin: _vinController.text.trim().isEmpty ? null : _vinController.text.trim(),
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
        ..showSnackBar(
          SnackBar(content: Text('Gagal mendaftarkan mobil: $e')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSubmitting = context.watch<VehiclesProvider>().isSubmitting;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('Pilih Cepat Preset Mobil (Opsional)', requiredField: false),
                  const SizedBox(height: 8),
                  Autocomplete<Map<String, String>>(
                    displayStringForOption: (option) => option['full']!,
                    optionsBuilder: (textEditingValue) {
                      if (textEditingValue.text.isEmpty) {
                        return _presetCars;
                      }
                      return _presetCars.where((option) {
                        return option['full']!
                            .toLowerCase()
                            .contains(textEditingValue.text.toLowerCase());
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
                              decoration: _buildInputDecoration('Toyota / Honda...'),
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
                              decoration: _buildInputDecoration('Avanza / Brio...'),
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
                                if (parsed == null || parsed < 1980 || parsed > 2030) {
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
                                if (parsed == null || parsed < 100 || parsed > 15000) {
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
                  _buildLabel('Nomor Rangka / VIN (Opsional)', requiredField: false),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _vinController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'Manrope',
                      color: AppColors.black,
                    ),
                    decoration: _buildInputDecoration('Contoh: MHKA4DA2J00000099'),
                  ),
                  const SizedBox(height: 18),
                  _buildLabel('Terakhir Ganti Oli (Opsional)', requiredField: false),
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
                    decoration: _buildInputDecoration('Pilih Tanggal...').copyWith(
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
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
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

class _ScanFotoTab extends StatelessWidget {
  const _ScanFotoTab();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          const Spacer(),
          Container(
            width: 150,
            height: 150,
            decoration: const BoxDecoration(
              color: Color(0xFFF2F2F7),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.photo_camera_outlined,
              size: 64,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Foto Mobil Anda tampak Depan/Samping',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Posisikan kamera Anda dengan jelas menghadap mobil. Sementara ini silakan gunakan tab Isi Manual untuk mendaftarkan mobil.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              height: 1.5,
              color: AppColors.secondary,
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () {
                DefaultTabController.of(context).animateTo(0);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.black,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: const Text(
                'Isi Manual Sekarang',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
