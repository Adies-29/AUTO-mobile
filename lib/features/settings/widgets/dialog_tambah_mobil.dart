import 'dart:async';

import 'package:auto/core/models/vehicle_catalog_model.dart';
import 'package:auto/core/models/vehicle_identification_model.dart';
import 'package:auto/core/obd/obd_vin_parser.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/shared/widgets/dialog_kenapadaftar_mobil.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'visual_search_camera_screen.dart';

export 'visual_search_camera_screen.dart'
    show PickedVehiclePhoto, VehicleImagePicker;

ObdConnectionProvider? _maybeWatchObdProvider(BuildContext context) {
  try {
    return Provider.of<ObdConnectionProvider>(context);
  } on ProviderNotFoundException {
    return null;
  }
}

ObdConnectionProvider? _maybeReadObdProvider(BuildContext context) {
  try {
    return Provider.of<ObdConnectionProvider>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  }
}

class DialogTambahMobil extends StatefulWidget {
  const DialogTambahMobil({super.key, this.imagePickerOverride});

  final VehicleImagePicker? imagePickerOverride;

  @override
  State<DialogTambahMobil> createState() => _DialogTambahMobilState();
}

class _DialogTambahMobilState extends State<DialogTambahMobil>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.read<VehiclesProvider>().fetchVehicleCatalogs());
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _switchToVinTab() {
    _tabController.animateTo(1);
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
            Tab(text: 'Katalog & Scan AI'),
            Tab(text: 'Kode VIN'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _CatalogAndScanTab(
            imagePickerOverride: widget.imagePickerOverride,
            onSwitchToVinTab: _switchToVinTab,
          ),
          const _VinFallbackTab(),
        ],
      ),
    );
  }
}

class _CatalogAndScanTab extends StatefulWidget {
  const _CatalogAndScanTab({
    this.imagePickerOverride,
    required this.onSwitchToVinTab,
  });

  final VehicleImagePicker? imagePickerOverride;
  final VoidCallback onSwitchToVinTab;

  @override
  State<_CatalogAndScanTab> createState() => _CatalogAndScanTabState();
}

class _CatalogAndScanTabState extends State<_CatalogAndScanTab>
    with AutomaticKeepAliveClientMixin {
  static const List<String> _supportedModels = [
    'Avanza G',
    'Kijang Innova',
    'Brio',
    'Creta',
    'Gran Max',
  ];

  final _formKey = GlobalKey<FormState>();
  final _catalogAutocompleteController = TextEditingController();
  final _catalogAutocompleteFocusNode = FocusNode();
  final _plateController = TextEditingController();
  final _yearController = TextEditingController();
  final _odometerController = TextEditingController();
  final _dateController = TextEditingController();

  String? _selectedBrand;
  VehicleCatalogItem? _selectedCatalog;
  DateTime? _selectedOilDate;
  String? _catalogValidationError;

  // AI Scan state
  Uint8List? _selectedPhotoBytes;
  bool _isIdentifying = false;
  VehicleIdentificationResult? _scanResult;
  String? _identifyError;
  VehiclePredictionCandidate? _selectedLowConfidenceCandidate;
  List<VehicleCatalogItem> _candidateCatalogVariants = const [];
  bool _isLoadingCandidateVariants = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _catalogAutocompleteController.dispose();
    _catalogAutocompleteFocusNode.dispose();
    _plateController.dispose();
    _yearController.dispose();
    _odometerController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  Future<void> _openVisualSearch() async {
    final override = widget.imagePickerOverride;
    final picked = await Navigator.of(context).push<PickedVehiclePhoto>(
      MaterialPageRoute<PickedVehiclePhoto>(
        fullscreenDialog: true,
        builder: (_) => VisualSearchCameraScreen(
          availableCamerasLoader: override != null ? () async => const [] : null,
          cameraCaptureOverride:
              override != null ? () => override(ImageSource.camera) : null,
          galleryPickerOverride:
              override != null ? () => override(ImageSource.gallery) : null,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _identifyPickedPhoto(picked);
  }

  Future<void> _identifyPickedPhoto(PickedVehiclePhoto picked) async {
    try {
      setState(() {
        _selectedPhotoBytes = picked.bytes;
        _isIdentifying = true;
        _scanResult = null;
        _identifyError = null;
        _selectedLowConfidenceCandidate = null;
        _candidateCatalogVariants = const [];
        _catalogValidationError = null;
      });

      final provider = context.read<VehiclesProvider>();
      final result = await provider.identifyVehicleFromPhoto(
        bytes: picked.bytes,
        filename: picked.filename,
        mimeType: picked.mimeType,
      );

      if (!mounted) return;

      var allCatalogs = provider.catalogs;
      if (result.isMatched &&
          result.matchedCatalogs.isEmpty &&
          allCatalogs.isEmpty &&
          result.prediction != null) {
        allCatalogs = await provider.fetchVehicleCatalogs(
          visionClassName: result.prediction!.label,
        );
        if (!mounted) return;
      }

      final autoSelected = result.isMatched
          ? _pickAutoCatalogForMatched(result, allCatalogs)
          : null;
      final predictedBrand = result.isMatched ? result.prediction?.brand : null;
      final matchedBrandOption = predictedBrand == null
          ? null
          : _matchCatalogBrand(predictedBrand, provider.catalogBrands);

      setState(() {
        _isIdentifying = false;
        _scanResult = result;
        if (autoSelected != null) {
          _selectedCatalog = autoSelected;
          _selectedBrand = autoSelected.brand;
          _catalogAutocompleteController.text = autoSelected.displayName;
          _catalogAutocompleteController.selection = TextSelection.collapsed(
            offset: autoSelected.displayName.length,
          );
          _catalogValidationError = null;
        } else if (matchedBrandOption != null && matchedBrandOption.isNotEmpty) {
          _selectedBrand = matchedBrandOption;
          _selectedCatalog = null;
          _catalogAutocompleteController.clear();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isIdentifying = false;
        _scanResult = null;
        _identifyError = e.toString();
      });
    }
  }

  VehicleCatalogItem? _pickAutoCatalogForMatched(
    VehicleIdentificationResult result,
    List<VehicleCatalogItem> allCatalogs,
  ) {
    final variants = _resolveMatchedVariants(result, allCatalogs);
    if (variants.isEmpty) return null;

    final prediction = result.prediction;
    final targetLabel = prediction?.label.toLowerCase();
    final exactVisionMatches = targetLabel == null
        ? variants
        : variants
            .where((c) => c.visionClassName?.toLowerCase() == targetLabel)
            .toList(growable: false);

    final candidates =
        exactVisionMatches.isNotEmpty ? exactVisionMatches : variants;
    final suggestedCc = prediction?.suggestedEngineCapacityCc;
    if (suggestedCc == null || candidates.length == 1) {
      return candidates.first;
    }

    var best = candidates.first;
    var bestDiff = (best.engineCapacityCc - suggestedCc).abs();
    for (final item in candidates.skip(1)) {
      final diff = (item.engineCapacityCc - suggestedCc).abs();
      if (diff < bestDiff) {
        best = item;
        bestDiff = diff;
      }
    }
    return best;
  }

  List<VehicleCatalogItem> _resolveMatchedVariants(
    VehicleIdentificationResult result,
    List<VehicleCatalogItem> allCatalogs,
  ) {
    if (result.matchedCatalogs.isNotEmpty) {
      return result.matchedCatalogs;
    }
    final prediction = result.prediction;
    if (prediction == null) return const [];
    final targetLabel = prediction.label.toLowerCase();
    final byVision = allCatalogs
        .where((c) => c.visionClassName?.toLowerCase() == targetLabel)
        .toList(growable: false);
    if (byVision.isNotEmpty) return byVision;

    return allCatalogs
        .where(
          (c) =>
              c.brand.toLowerCase() == prediction.brand.toLowerCase() &&
              c.model.toLowerCase() == prediction.model.toLowerCase(),
        )
        .toList(growable: false);
  }

  Future<void> _handleSelectLowConfidenceCandidate(
    VehiclePredictionCandidate candidate,
    VehicleIdentificationResult result,
  ) async {
    final provider = context.read<VehiclesProvider>();
    final targetLabel = candidate.label.toLowerCase();

    var filtered = result.matchedCatalogs
        .where((c) => c.visionClassName?.toLowerCase() == targetLabel)
        .toList(growable: false);

    if (filtered.isEmpty) {
      filtered = provider.catalogs
          .where(
            (c) =>
                c.visionClassName?.toLowerCase() == targetLabel ||
                (c.brand.toLowerCase() == candidate.brand.toLowerCase() &&
                    c.model.toLowerCase() == candidate.model.toLowerCase()),
          )
          .toList(growable: false);
    }

    final resolvedBrand = _matchCatalogBrand(candidate.brand, provider.catalogBrands);

    if (filtered.isNotEmpty) {
      setState(() {
        _selectedLowConfidenceCandidate = candidate;
        _candidateCatalogVariants = filtered;
        _selectedBrand = resolvedBrand ?? candidate.brand;
        if (filtered.length == 1) {
          _selectedCatalog = filtered.first;
          _catalogAutocompleteController.text = filtered.first.displayName;
        } else if (_selectedCatalog != null &&
            !filtered.any((c) => c.id == _selectedCatalog!.id)) {
          _selectedCatalog = null;
          _catalogAutocompleteController.clear();
        }
        _catalogValidationError = null;
      });
      return;
    }

    setState(() {
      _selectedLowConfidenceCandidate = candidate;
      _selectedBrand = resolvedBrand ?? candidate.brand;
      _catalogAutocompleteController.clear();
      _isLoadingCandidateVariants = true;
      _candidateCatalogVariants = const [];
      _catalogValidationError = null;
    });

    final fetched = await provider.fetchVehicleCatalogs(
      visionClassName: candidate.label,
    );
    if (!mounted) return;
    setState(() {
      _isLoadingCandidateVariants = false;
      _candidateCatalogVariants = fetched;
      if (fetched.length == 1) {
        _selectedCatalog = fetched.first;
        _catalogAutocompleteController.text = fetched.first.displayName;
      } else {
        _selectedCatalog = null;
        _catalogAutocompleteController.clear();
      }
    });
  }

  String? _matchCatalogBrand(String rawBrand, List<String> catalogBrands) {
    final lower = rawBrand.trim().toLowerCase();
    for (final brand in catalogBrands) {
      if (brand.toLowerCase() == lower) {
        return brand;
      }
    }
    return null;
  }

  void _dismissScanFeedback() {
    setState(() {
      _selectedPhotoBytes = null;
      _isIdentifying = false;
      _scanResult = null;
      _identifyError = null;
      _selectedLowConfidenceCandidate = null;
      _candidateCatalogVariants = const [];
      _isLoadingCandidateVariants = false;
    });
  }

  void _selectCatalogItem(VehicleCatalogItem item) {
    setState(() {
      _selectedCatalog = item;
      _selectedBrand = item.brand;
      _catalogAutocompleteController.text = item.displayName;
      _catalogAutocompleteController.selection = TextSelection.collapsed(
        offset: item.displayName.length,
      );
      _catalogValidationError = null;
    });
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
    final catalog = _selectedCatalog;
    if (catalog == null) {
      setState(() {
        _catalogValidationError =
            'Pilih kendaraan dari katalog resmi atau scan foto terlebih dahulu.';
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Pilih model & varian dari katalog resmi atau gunakan Kode VIN.',
            ),
          ),
        );
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final provider = context.read<VehiclesProvider>();
    final reminder = context.read<ReminderProvider>();
    final year = int.parse(_yearController.text.trim());
    final odometer = _odometerController.text.trim().isEmpty
        ? null
        : double.tryParse(_odometerController.text.trim());

    try {
      await provider.createVehicleFromCatalog(
        catalogId: catalog.id,
        licensePlate: _plateController.text.trim(),
        year: year,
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
    final provider = context.watch<VehiclesProvider>();
    final catalogs = provider.catalogs;
    final brands = provider.catalogBrands;
    final isSubmitting = provider.isSubmitting;

    final effectiveBrand =
        (_selectedBrand != null && brands.contains(_selectedBrand))
            ? _selectedBrand
            : null;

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
                  if (_isIdentifying ||
                      _identifyError != null ||
                      _scanResult != null) ...[
                    _buildAiScanFeedback(provider),
                    const SizedBox(height: 16),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildLabel('Pilih dari Katalog Resmi'),
                      if (catalogs.isEmpty && !provider.isLoadingCatalogs)
                        TextButton.icon(
                          onPressed: () =>
                              provider.fetchVehicleCatalogs(forceRefresh: true),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Muat Ulang'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (provider.isLoadingCatalogs) ...[
                    const LinearProgressIndicator(minHeight: 2),
                    const SizedBox(height: 10),
                  ],
                  if (!provider.isLoadingCatalogs && catalogs.isEmpty)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F2F7),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Text(
                              'Daftar katalog belum tersedia saat ini. Periksa koneksi server atau gunakan tab Kode VIN.',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 12,
                                color: AppColors.secondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildVisualSearchButton(),
                      ],
                    )
                  else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('catalog_brand_$effectiveBrand'),
                            initialValue: effectiveBrand,
                            isExpanded: true,
                            decoration: _buildInputDecoration(
                              'Pilih Merek Kendaraan',
                            ),
                            items: brands
                                .map(
                                  (brand) => DropdownMenuItem<String>(
                                    value: brand,
                                    child: Text(
                                      brand,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: (value) {
                              setState(() {
                                final brandChanged = value != _selectedBrand;
                                _selectedBrand = value;
                                if (brandChanged) {
                                  if (_selectedCatalog != null &&
                                      _selectedCatalog!.brand != value) {
                                    _selectedCatalog = null;
                                    _catalogAutocompleteController.clear();
                                  } else if (_selectedCatalog == null) {
                                    _catalogAutocompleteController.clear();
                                  }
                                }
                                _catalogValidationError = null;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildVisualSearchButton(),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _CatalogAutocompleteField(
                      catalogs: catalogs,
                      effectiveBrand: effectiveBrand,
                      selectedCatalog: _selectedCatalog,
                      controller: _catalogAutocompleteController,
                      focusNode: _catalogAutocompleteFocusNode,
                      onSelected: (picked) {
                        _selectCatalogItem(picked);
                        _catalogAutocompleteFocusNode.unfocus();
                      },
                      onTextChanged: (value) {
                        final cleaned = value.trim().toLowerCase();
                        if (_selectedCatalog != null &&
                            cleaned !=
                                _selectedCatalog!.displayName.toLowerCase()) {
                          setState(() {
                            _selectedCatalog = null;
                          });
                        }
                      },
                      onCleared: () {
                        setState(() {
                          _selectedCatalog = null;
                          _catalogValidationError = null;
                        });
                      },
                    ),
                  ],
                  if (_catalogValidationError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _catalogValidationError!,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.anomali,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: widget.onSwitchToVinTab,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(
                        Icons.qr_code_2_outlined,
                        size: 16,
                        color: AppColors.blue,
                      ),
                      label: const Text(
                        'Mobil belum ada di daftar? Gunakan Kode VIN',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildLabel('Plat Nomor'),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('catalog_plate_input'),
                    controller: _plateController,
                    textCapitalization: TextCapitalization.characters,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Plat nomor wajib diisi'
                            : null,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.black,
                      fontFamily: 'Manrope',
                    ),
                    decoration: _buildInputDecoration('Contoh: B 1234 OBD'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Tahun'),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: const Key('catalog_year_input'),
                              controller: _yearController,
                              keyboardType: TextInputType.number,
                              validator: (v) {
                                final parsed = int.tryParse(v?.trim() ?? '');
                                if (parsed == null ||
                                    parsed < 1980 ||
                                    parsed > 2030) {
                                  return 'Tahun 1980-2030';
                                }
                                return null;
                              },
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.black,
                                fontFamily: 'Manrope',
                              ),
                              decoration: _buildInputDecoration('2022'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Odometer (km)', requiredField: false),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: const Key('catalog_odometer_input'),
                              controller: _odometerController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.black,
                                fontFamily: 'Manrope',
                              ),
                              decoration: _buildInputDecoration('Contoh: 15000'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildLabel(
                    'Tanggal Terakhir Ganti Oli / Servis',
                    requiredField: false,
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _dateController,
                    readOnly: true,
                    onTap: () => _selectDate(context),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.black,
                      fontFamily: 'Manrope',
                    ),
                    decoration: _buildInputDecoration('Pilih Tanggal...').copyWith(
                      suffixIcon: const Icon(
                        Icons.calendar_today_outlined,
                        color: AppColors.black,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: GestureDetector(
                      onTap: () {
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
        _buildSaveBottomBar(isSubmitting: isSubmitting, onPressed: _submit),
      ],
    );
  }

  Widget _buildVisualSearchButton() {
    return Tooltip(
      message: 'Visual Search (Scan Foto Mobil)',
      child: SizedBox(
        width: 48,
        height: 48,
        child: Material(
          color: const Color(0xFFF2F2F7),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            key: const Key('catalog_visual_search_button'),
            borderRadius: BorderRadius.circular(8),
            onTap: _isIdentifying ? null : _openVisualSearch,
            child: Center(
              child: _isIdentifying
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  : const Icon(
                      Icons.photo_camera_outlined,
                      color: AppColors.primary,
                      size: 22,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAiScanFeedback(VehiclesProvider provider) {
    if (_isIdentifying && _selectedPhotoBytes != null) {
      return _ScanCardContainer(
        backgroundColor: const Color(0xFFF2F2F7),
        borderColor: AppColors.border,
        child: Column(
          children: [
            _buildPhotoPreview(_selectedPhotoBytes!),
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Mengidentifikasi kendaraan...',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (_identifyError != null) {
      return _ScanCardContainer(
        backgroundColor: const Color(0xFFFFF0EE),
        borderColor: AppColors.anomali.withValues(alpha: 0.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_selectedPhotoBytes != null) ...[
              _buildPhotoPreview(_selectedPhotoBytes!),
              const SizedBox(height: 12),
            ],
            const Text(
              'Foto Belum Bisa Diproses',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _identifyError!,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                color: AppColors.secondary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton(
                  onPressed: _openVisualSearch,
                  child: const Text('Foto Ulang'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: widget.onSwitchToVinTab,
                  child: const Text('Gunakan Kode VIN'),
                ),
                const Spacer(),
                IconButton(
                  key: const Key('ai_scan_dismiss_button'),
                  tooltip: 'Tutup',
                  onPressed: _dismissScanFeedback,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final result = _scanResult;
    if (result != null && _selectedPhotoBytes != null) {
      switch (result.status) {
        case VehicleIdentificationStatus.matched:
          if (result.prediction != null) {
            return _buildAiMatchedCard(result, result.prediction!, provider);
          }
          return _buildAiNoVehicleCard(result.reason);
        case VehicleIdentificationStatus.lowConfidence:
          return _buildAiLowConfidenceCard(result);
        case VehicleIdentificationStatus.unsupportedVehicle:
          return _buildAiUnsupportedCard();
        case VehicleIdentificationStatus.noVehicleDetected:
          return _buildAiNoVehicleCard(result.reason);
      }
    }

    return const SizedBox.shrink();
  }

  Widget _buildAiMatchedCard(
    VehicleIdentificationResult result,
    VehiclePredictionCandidate prediction,
    VehiclesProvider provider,
  ) {
    final autoCatalog =
        _selectedCatalog ?? _pickAutoCatalogForMatched(result, provider.catalogs);
    final pct = (prediction.confidence * 100).round();

    return _ScanCardContainer(
      backgroundColor: const Color(0xFFEAF7EF),
      borderColor: AppColors.success.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPhotoPreview(_selectedPhotoBytes!),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.check_circle_outline, color: AppColors.success, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Terdeteksi: ${prediction.brand} ${prediction.model} ($pct%)',
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              TextButton(
                onPressed: _openVisualSearch,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Foto Ulang', style: TextStyle(fontSize: 12)),
              ),
              IconButton(
                key: const Key('ai_scan_dismiss_button'),
                tooltip: 'Tutup',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: _dismissScanFeedback,
                icon: const Icon(Icons.close, size: 16, color: AppColors.secondary),
              ),
            ],
          ),
          if (autoCatalog != null) ...[
            const SizedBox(height: 6),
            Text(
              'Merek & model diisi otomatis dari hasil scan AI (${prediction.label}). Anda tetap dapat menyesuaikan pilihan di bawah bila kurang sesuai.',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                color: AppColors.secondary,
                height: 1.4,
              ),
            ),
          ] else ...[
            const SizedBox(height: 6),
            const Text(
              'Belum ada katalog aktif yang terhubung ke label AI Vision ini. Pilih dari katalog di bawah atau gunakan Kode VIN.',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                color: AppColors.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAiLowConfidenceCard(VehicleIdentificationResult result) {
    final candidates = result.topCandidates.take(3).toList(growable: false);

    return _ScanCardContainer(
      backgroundColor: const Color(0xFFFFF5E5),
      borderColor: AppColors.warning.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPhotoPreview(_selectedPhotoBytes!),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Keyakinan AI Rendah',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              TextButton(
                onPressed: _openVisualSearch,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Foto Ulang', style: TextStyle(fontSize: 12)),
              ),
              IconButton(
                key: const Key('ai_scan_dismiss_button'),
                tooltip: 'Tutup',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: _dismissScanFeedback,
                icon: const Icon(Icons.close, size: 16, color: AppColors.secondary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Sebaiknya foto ulang, atau ketuk kandidat untuk memfilter varian resmi di katalog.',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12,
              color: AppColors.secondary,
              height: 1.4,
            ),
          ),
          if (candidates.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: candidates.map((candidate) {
                final pct = (candidate.confidence * 100).round();
                final isSelected =
                    _selectedLowConfidenceCandidate?.label == candidate.label;
                return ChoiceChip(
                  label: Text('${candidate.brand} ${candidate.model} ($pct%)'),
                  selected: isSelected,
                  onSelected: (_) =>
                      _handleSelectLowConfidenceCandidate(candidate, result),
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.white,
                  labelStyle: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? AppColors.white : AppColors.primary,
                  ),
                );
              }).toList(growable: false),
            ),
          ],
          if (_selectedLowConfidenceCandidate != null) ...[
            const SizedBox(height: 10),
            if (_isLoadingCandidateVariants)
              const LinearProgressIndicator(minHeight: 2)
            else if (_candidateCatalogVariants.isNotEmpty) ...[
              Text(
                'Varian katalog untuk ${_selectedLowConfidenceCandidate!.brand} ${_selectedLowConfidenceCandidate!.model}:',
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 6),
              ..._candidateCatalogVariants.map(_buildVariantOptionTile),
            ] else
              const Text(
                'Varian untuk kandidat ini tidak ditemukan di katalog aktif. Pilih dari katalog lengkap di bawah atau gunakan Kode VIN.',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 11.5,
                  color: AppColors.secondary,
                ),
              ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: widget.onSwitchToVinTab,
              child: const Text('Gunakan Kode VIN'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiUnsupportedCard() {
    return _ScanCardContainer(
      backgroundColor: const Color(0xFFEDF4FF),
      borderColor: AppColors.blueAccent.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPhotoPreview(_selectedPhotoBytes!),
          const SizedBox(height: 12),
          const Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.blueAccent, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Mobil Ini Belum Bisa Dikenali Otomatis',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Model belum termasuk 5 kelas AI Vision (${_supportedModels.join(', ')}). Pilih dari Katalog Resmi di bawah atau gunakan Kode VIN.',
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12,
              color: AppColors.secondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ElevatedButton(
                onPressed: widget.onSwitchToVinTab,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                ),
                child: const Text('Gunakan Kode VIN'),
              ),
              OutlinedButton(
                onPressed: _openVisualSearch,
                child: const Text('Foto Ulang'),
              ),
              TextButton(
                onPressed: _dismissScanFeedback,
                child: const Text('Tutup'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAiNoVehicleCard(String? reason) {
    final description = switch (reason) {
      'too_small_or_low_conf' =>
        'Mobil terlalu kecil atau kurang jelas di foto. Dekatkan kamera dari sudut serong depan dan pastikan cahayanya terang.',
      'non_car_dominant' =>
        'Ada objek lain (orang atau motor) yang lebih menonjol di foto. Pastikan seluruh bodi mobil terlihat dan terang.',
      _ => 'Pastikan seluruh bodi mobil terlihat jelas dan terang dari sudut serong depan.',
    };

    return _ScanCardContainer(
      backgroundColor: const Color(0xFFFFF0EE),
      borderColor: AppColors.anomali.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPhotoPreview(_selectedPhotoBytes!),
          const SizedBox(height: 12),
          const Row(
            children: [
              Icon(Icons.error_outline, color: AppColors.anomali, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Mobil Tidak Terlihat di Foto',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12,
              color: AppColors.secondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ElevatedButton(
                onPressed: _openVisualSearch,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                ),
                child: const Text('Foto Ulang'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: widget.onSwitchToVinTab,
                child: const Text('Gunakan Kode VIN'),
              ),
              const Spacer(),
              IconButton(
                key: const Key('ai_scan_dismiss_button'),
                tooltip: 'Tutup',
                onPressed: _dismissScanFeedback,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVariantOptionTile(VehicleCatalogItem item) {
    final isSelected = _selectedCatalog?.id == item.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        key: Key('ai_variant_${item.id}'),
        onTap: () => _selectCatalogItem(item),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayName,
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? AppColors.white : AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.variantDetailLabel,
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11.5,
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.85)
                            : AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 18,
                color: isSelected ? AppColors.white : AppColors.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPreview(Uint8List bytes) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(
        bytes,
        height: 150,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          height: 120,
          width: double.infinity,
          color: const Color(0xFFE5E5EA),
          alignment: Alignment.center,
          child: const Icon(
            Icons.directions_car_outlined,
            size: 40,
            color: AppColors.secondary,
          ),
        ),
      ),
    );
  }
}

class _VinFallbackTab extends StatefulWidget {
  const _VinFallbackTab();

  @override
  State<_VinFallbackTab> createState() => _VinFallbackTabState();
}

class _VinFallbackTabState extends State<_VinFallbackTab>
    with AutomaticKeepAliveClientMixin {
  static final RegExp _forbiddenVinChars = RegExp(r'[IOQ]');

  final _formKey = GlobalKey<FormState>();
  final _vinController = TextEditingController();
  final _plateController = TextEditingController();
  final _yearController = TextEditingController();
  final _odometerController = TextEditingController();
  final _dateController = TextEditingController();

  DateTime? _selectedOilDate;
  VinDecodeResult? _decodedResult;
  String? _vinActionError;
  bool _isReadingObdVin = false;

  @override
  bool get wantKeepAlive => true;

  String get _normalizedVin => _vinController.text
      .replaceAll(RegExp(r'[\s-]+'), '')
      .toUpperCase();

  @override
  void dispose() {
    _vinController.dispose();
    _plateController.dispose();
    _yearController.dispose();
    _odometerController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  Future<void> _handleReadFromObd() async {
    final obd = _maybeReadObdProvider(context);
    if (obd == null || !obd.isConnected) {
      setState(() {
        _vinActionError =
            'Hubungkan adapter OBD-II terlebih dahulu atau ketik 17 karakter VIN dari STNK.';
      });
      return;
    }

    setState(() {
      _isReadingObdVin = true;
      _vinActionError = null;
    });

    try {
      final vin = await obd.readVin();
      if (!mounted) return;

      if (vin == null) {
        setState(() {
          _isReadingObdVin = false;
          _vinActionError =
              'ECU belum merespons VIN (Mode 09 02). Silakan ketik 17 karakter VIN dari STNK.';
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'ECU tidak mengembalikan VIN Mode 09 02. Masukkan VIN dari STNK.',
              ),
            ),
          );
        return;
      }

      _vinController.value = TextEditingValue(
        text: vin,
        selection: TextSelection.collapsed(offset: vin.length),
      );
      setState(() {
        _isReadingObdVin = false;
      });
      await _handleDecodeVin(vin);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isReadingObdVin = false;
        _vinActionError =
            'Gagal membaca VIN dari adapter OBD-II. Masukkan VIN secara manual.';
      });
    }
  }

  Future<void> _handleDecodeVin([String? explicitVin]) async {
    final normalized = ObdVinParser.normalizeVin(explicitVin ?? _normalizedVin);
    if (normalized == null) {
      setState(() {
        _decodedResult = null;
        _vinActionError =
            'VIN wajib tepat 17 karakter huruf/angka ISO 3779 (tanpa huruf I, O, Q).';
      });
      return;
    }

    setState(() {
      _vinActionError = null;
    });

    try {
      final result = await context.read<VehiclesProvider>().decodeVin(normalized);
      if (!mounted) return;
      setState(() {
        _decodedResult = result;
        _vinActionError = null;
        if (result.decodedYear != null) {
          _yearController.text = result.decodedYear.toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _decodedResult = null;
        _vinActionError = e.toString();
      });
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedOilDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedOilDate = picked;
        _dateController.text = '${picked.day}/${picked.month}/${picked.year}';
      });
    }
  }

  Future<void> _submit() async {
    final decoded = _decodedResult;
    if (decoded == null || decoded.vin != _normalizedVin) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final provider = context.read<VehiclesProvider>();
    final reminder = context.read<ReminderProvider>();
    final year = int.parse(_yearController.text.trim());
    final odometer = _odometerController.text.trim().isEmpty
        ? null
        : double.tryParse(_odometerController.text.trim());

    try {
      if (decoded.catalog != null) {
        await provider.createVehicleFromCatalog(
          catalogId: decoded.catalog!.id,
          vin: decoded.vin,
          licensePlate: _plateController.text.trim(),
          year: year,
          currentOdometerKm: odometer,
        );
      } else {
        await provider.createVehicleFromVin(
          vin: decoded.vin,
          licensePlate: _plateController.text.trim(),
          year: year,
          currentOdometerKm: odometer,
        );
      }

      if (_selectedOilDate != null) {
        reminder.setLastServiceDate(_selectedOilDate!);
      }

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              decoded.catalog != null
                  ? 'Mobil berhasil didaftarkan ke garasi'
                  : 'Mobil didaftarkan dan menunggu verifikasi katalog Admin',
            ),
          ),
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
    final vehiclesProvider = context.watch<VehiclesProvider>();
    final obd = _maybeWatchObdProvider(context);
    final isObdConnected = obd?.isConnected ?? false;
    final isDecoding = vehiclesProvider.isDecodingVin;
    final isSubmitting = vehiclesProvider.isSubmitting;
    final decodedMatchesCurrent =
        _decodedResult != null && _decodedResult!.vin == _normalizedVin;
    final canSave =
        decodedMatchesCurrent &&
        !isSubmitting &&
        !isDecoding &&
        !_isReadingObdVin;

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
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'Jika mobil Anda belum ada di katalog resmi, gunakan 17 karakter Nomor Rangka (VIN) dari STNK atau baca otomatis langsung dari ECU OBD-II.',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        color: AppColors.secondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildLabel('Nomor Rangka / VIN (17 Karakter)'),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('vin_input_field'),
                    controller: _vinController,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [_VinTextInputFormatter()],
                    onChanged: (raw) {
                      final cleaned = raw
                          .replaceAll(RegExp(r'[\s-]+'), '')
                          .toUpperCase();
                      setState(() {
                        _vinActionError = null;
                        if (_decodedResult != null &&
                            _decodedResult!.vin != cleaned) {
                          _decodedResult = null;
                        }
                      });
                    },
                    validator: (value) {
                      final cleaned = (value ?? '')
                          .replaceAll(RegExp(r'[\s-]+'), '')
                          .toUpperCase();
                      if (cleaned.isEmpty) {
                        return 'VIN wajib diisi 17 karakter';
                      }
                      if (_forbiddenVinChars.hasMatch(cleaned)) {
                        return 'VIN tidak boleh mengandung huruf I, O, atau Q';
                      }
                      if (ObdVinParser.normalizeVin(cleaned) == null) {
                        return 'VIN wajib tepat 17 karakter alfanumerik ISO 3779';
                      }
                      return null;
                    },
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: AppColors.black,
                      fontFamily: 'Manrope',
                    ),
                    decoration: _buildInputDecoration('Contoh: MHKA4DA2J00000001')
                        .copyWith(
                          suffixText: '${_normalizedVin.length}/17',
                          suffixStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.secondary,
                          ),
                        ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('read_obd_vin_button'),
                          onPressed:
                              isObdConnected && !_isReadingObdVin && !isDecoding
                                  ? _handleReadFromObd
                                  : null,
                          icon: _isReadingObdVin
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.usb_outlined, size: 17),
                          label: Text(
                            _isReadingObdVin
                                ? 'Membaca ECU...'
                                : 'Baca dari OBD-II (09 02)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        key: const Key('decode_vin_button'),
                        onPressed: isDecoding || _isReadingObdVin
                            ? null
                            : () => _handleDecodeVin(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: isDecoding
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Text(
                                'Cek VIN',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ],
                  ),
                  if (!isObdConnected) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Hubungkan adapter OBD-II untuk baca otomatis, atau ketik 17 karakter VIN dari STNK.',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11,
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                  if (_vinActionError != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0EE),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.anomali.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _vinActionError!,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.anomali,
                        ),
                      ),
                    ),
                  ],
                  if (decodedMatchesCurrent) ...[
                    const SizedBox(height: 14),
                    _VinDecodeResultCard(result: _decodedResult!),
                  ],
                  const SizedBox(height: 16),
                  _buildLabel('Plat Nomor'),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('vin_plate_input'),
                    controller: _plateController,
                    textCapitalization: TextCapitalization.characters,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Plat nomor wajib diisi'
                            : null,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.black,
                      fontFamily: 'Manrope',
                    ),
                    decoration: _buildInputDecoration('Contoh: B 1234 OBD'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Tahun'),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: const Key('vin_year_input'),
                              controller: _yearController,
                              keyboardType: TextInputType.number,
                              validator: (v) {
                                final parsed = int.tryParse(v?.trim() ?? '');
                                if (parsed == null ||
                                    parsed < 1980 ||
                                    parsed > 2030) {
                                  return 'Tahun 1980-2030';
                                }
                                return null;
                              },
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.black,
                                fontFamily: 'Manrope',
                              ),
                              decoration: _buildInputDecoration('2022'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Odometer (km)', requiredField: false),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: const Key('vin_odometer_input'),
                              controller: _odometerController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.black,
                                fontFamily: 'Manrope',
                              ),
                              decoration: _buildInputDecoration('Contoh: 15000'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildLabel(
                    'Tanggal Terakhir Ganti Oli / Servis',
                    requiredField: false,
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _dateController,
                    readOnly: true,
                    onTap: () => _selectDate(context),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.black,
                      fontFamily: 'Manrope',
                    ),
                    decoration: _buildInputDecoration('Pilih Tanggal...').copyWith(
                      suffixIcon: const Icon(
                        Icons.calendar_today_outlined,
                        color: AppColors.black,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _buildSaveBottomBar(
          buttonKey: const Key('vin_save_button'),
          isSubmitting: isSubmitting,
          onPressed: canSave ? _submit : null,
        ),
      ],
    );
  }
}

class _VinTextInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text
        .replaceAll(RegExp(r'[\s-]+'), '')
        .toUpperCase();
    final truncated = cleaned.length > 17 ? cleaned.substring(0, 17) : cleaned;
    return TextEditingValue(
      text: truncated,
      selection: TextSelection.collapsed(offset: truncated.length),
    );
  }
}

class _ScanCardContainer extends StatelessWidget {
  const _ScanCardContainer({
    required this.backgroundColor,
    required this.borderColor,
    required this.child,
  });

  final Color backgroundColor;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: child,
    );
  }
}

class _VinDecodeResultCard extends StatelessWidget {
  const _VinDecodeResultCard({required this.result});

  final VinDecodeResult result;

  @override
  Widget build(BuildContext context) {
    final bool isExact = result.isExactCatalog;
    final bool isExternal = result.isExternalApi;

    final Color bgColor = isExact
        ? const Color(0xFFEAF7EF)
        : isExternal
        ? const Color(0xFFEDF4FF)
        : const Color(0xFFFFF5E5);

    final Color accentColor = isExact
        ? AppColors.success
        : isExternal
        ? AppColors.blueAccent
        : const Color(0xFFB45309);

    final String badgeText = isExact
        ? 'Cocok Katalog Resmi'
        : isExternal
        ? 'Terdeteksi Database Global'
        : 'Menunggu Verifikasi Katalog Admin';

    final catalog = result.catalog;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isExact
                    ? Icons.verified_outlined
                    : isExternal
                    ? Icons.public_outlined
                    : Icons.hourglass_top_rounded,
                size: 18,
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (catalog != null) ...[
            Text(
              catalog.displayName,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              catalog.variantDetailLabel,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                color: AppColors.secondary,
              ),
            ),
          ] else ...[
            Text(
              'Merek: ${result.brand ?? 'Belum dikenali'}'
              '${result.model != null ? ' • ${result.model}' : ''}',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            if (result.engineCapacityCc != null) ...[
              const SizedBox(height: 4),
              Text(
                'Kapasitas Mesin: ${result.engineCapacityCc} cc',
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12,
                  color: AppColors.secondary,
                ),
              ),
            ],
            const SizedBox(height: 4),
            const Text(
              'Kendaraan tetap bisa langsung dipakai memantau OBD-II sambil menunggu Admin memetakan katalognya.',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11.5,
                color: AppColors.secondary,
                height: 1.4,
              ),
            ),
          ],
          if (result.decodedYear != null) ...[
            const SizedBox(height: 4),
            Text(
              'Tahun Produksi (VIN): ${result.decodedYear}',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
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

class _CatalogAutocompleteField extends StatefulWidget {
  const _CatalogAutocompleteField({
    required this.catalogs,
    required this.effectiveBrand,
    required this.selectedCatalog,
    required this.controller,
    required this.focusNode,
    required this.onSelected,
    required this.onTextChanged,
    required this.onCleared,
  });

  final List<VehicleCatalogItem> catalogs;
  final String? effectiveBrand;
  final VehicleCatalogItem? selectedCatalog;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<VehicleCatalogItem> onSelected;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onCleared;

  @override
  State<_CatalogAutocompleteField> createState() =>
      _CatalogAutocompleteFieldState();
}

class _CatalogAutocompleteFieldState extends State<_CatalogAutocompleteField> {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleTextChange);
  }

  @override
  void didUpdateWidget(covariant _CatalogAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.focusNode, widget.focusNode)) {
      oldWidget.focusNode.removeListener(_handleFocusChange);
      widget.focusNode.addListener(_handleFocusChange);
    }
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_handleTextChange);
      widget.controller.addListener(_handleTextChange);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    widget.controller.removeListener(_handleTextChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    if (widget.focusNode.hasFocus) {
      if (!_overlayController.isShowing) {
        _overlayController.show();
      }
    } else if (_overlayController.isShowing) {
      _overlayController.hide();
    }
    setState(() {});
  }

  void _handleTextChange() {
    if (!mounted) return;
    if (widget.focusNode.hasFocus && !_overlayController.isShowing) {
      _overlayController.show();
    }
    setState(() {});
  }

  List<VehicleCatalogItem> _computeFilteredOptions() {
    final rawQuery = widget.controller.text.trim().toLowerCase();
    final selectedLabel = widget.selectedCatalog?.displayName.toLowerCase();
    final showAllForBrand =
        rawQuery.isEmpty || (selectedLabel != null && rawQuery == selectedLabel);

    final tokens = showAllForBrand
        ? const <String>[]
        : rawQuery
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList(growable: false);

    return widget.catalogs.where((item) {
      if (widget.effectiveBrand != null && item.brand != widget.effectiveBrand) {
        return false;
      }
      if (tokens.isEmpty) {
        return true;
      }
      final haystack =
          '${item.brand} ${item.model} ${item.variant} ${item.engineCapacityCc} ${item.fuelTypeLabel} ${item.transmission ?? ''}'
              .toLowerCase();
      return tokens.every(haystack.contains);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final options = _computeFilteredOptions();
    final hasText = widget.controller.text.trim().isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) => TextFieldTapRegion(
        child: OverlayPortal(
          controller: _overlayController,
          overlayChildBuilder: (overlayContext) {
            return Align(
              alignment: Alignment.topLeft,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                followerAnchor: Alignment.topLeft,
                offset: const Offset(0, 4),
                child: TextFieldTapRegion(
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(10),
                    color: AppColors.white,
                    child: Container(
                      width: constraints.maxWidth,
                      constraints: const BoxConstraints(maxHeight: 220),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: options.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: Text(
                                'Model/varian tidak ditemukan di katalog.',
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontSize: 12,
                                  color: AppColors.secondary,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              shrinkWrap: true,
                              itemCount: options.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: AppColors.border,
                              ),
                              itemBuilder: (context, index) {
                                final item = options[index];
                                final isSelected =
                                    widget.selectedCatalog?.id == item.id;
                                return InkWell(
                                  key: Key('catalog_option_${item.id}'),
                                  onTap: () {
                                    _overlayController.hide();
                                    widget.onSelected(item);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.displayName,
                                                style: TextStyle(
                                                  fontFamily: 'Manrope',
                                                  fontSize: 13,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                item.variantDetailLabel,
                                                style: const TextStyle(
                                                  fontFamily: 'Manrope',
                                                  fontSize: 11.5,
                                                  color: AppColors.secondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (isSelected)
                                          const Icon(
                                            Icons.check,
                                            size: 16,
                                            color: AppColors.success,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
          child: CompositedTransformTarget(
            link: _layerLink,
            child: TextField(
              key: const Key('catalog_autocomplete_input'),
              controller: widget.controller,
              focusNode: widget.focusNode,
              onChanged: widget.onTextChanged,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.black,
                fontFamily: 'Manrope',
              ),
              decoration: _buildInputDecoration(
                widget.effectiveBrand == null
                    ? 'Ketik merek, model, atau varian (mis. Avanza, Brio)'
                    : 'Ketik atau pilih model & varian ${widget.effectiveBrand}',
              ).copyWith(
                prefixIcon: const Icon(
                  Icons.search,
                  size: 18,
                  color: AppColors.secondary,
                ),
                suffixIcon: hasText
                    ? IconButton(
                        key: const Key('catalog_autocomplete_clear'),
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () {
                          widget.controller.clear();
                          widget.onCleared();
                          widget.focusNode.requestFocus();
                          if (!_overlayController.isShowing) {
                            _overlayController.show();
                          }
                        },
                      )
                    : IconButton(
                        key: const Key('catalog_autocomplete_toggle'),
                        icon: Icon(
                          _overlayController.isShowing
                              ? Icons.arrow_drop_up
                              : Icons.arrow_drop_down,
                          color: AppColors.secondary,
                        ),
                        onPressed: () {
                          if (_overlayController.isShowing) {
                            _overlayController.hide();
                            widget.focusNode.unfocus();
                          } else {
                            widget.focusNode.requestFocus();
                            _overlayController.show();
                          }
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _buildSaveBottomBar({
  Key? buttonKey,
  required bool isSubmitting,
  required VoidCallback? onPressed,
}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenPadding,
      8,
      AppSpacing.screenPadding,
      AppSpacing.screenPadding,
    ),
    child: SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        key: buttonKey,
        onPressed: isSubmitting ? null : onPressed,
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
  );
}
