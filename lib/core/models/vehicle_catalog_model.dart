class VehicleCatalogItem {
  const VehicleCatalogItem({
    required this.id,
    required this.brand,
    required this.model,
    required this.variant,
    required this.engineCapacityCc,
    required this.fuelType,
    this.transmission,
    this.visionClassName,
    this.isActive = true,
  });

  final String id;
  final String brand;
  final String model;
  final String variant;
  final int engineCapacityCc;
  final String fuelType;
  final String? transmission;
  final String? visionClassName;
  final bool isActive;

  String get displayName => '$brand $model $variant'.trim();

  String get modelAndVariant => '$model $variant'.trim();

  String get fuelTypeLabel {
    switch (fuelType.toUpperCase()) {
      case 'PETROL':
        return 'Bensin';
      case 'DIESEL':
        return 'Solar';
      case 'HYBRID':
        return 'Hybrid';
      case 'EV':
        return 'Listrik';
      default:
        return fuelType;
    }
  }

  String get variantDetailLabel {
    final parts = <String>[
      variant,
      '$engineCapacityCc cc',
      fuelTypeLabel,
      if (transmission != null && transmission!.trim().isNotEmpty)
        transmission!.trim(),
    ];
    return parts.join(' • ');
  }

  String get fullSpecLabel {
    final parts = <String>[
      '$model $variant'.trim(),
      '$engineCapacityCc cc',
      fuelTypeLabel,
      if (transmission != null && transmission!.trim().isNotEmpty)
        transmission!.trim(),
    ];
    return parts.join(' • ');
  }

  factory VehicleCatalogItem.fromJson(Map<String, dynamic> json) {
    final transmissionRaw = json['transmission']?.toString().trim();
    final visionRaw = json['visionClassName']?.toString().trim();
    return VehicleCatalogItem(
      id: json['id']?.toString() ?? '',
      brand: json['brand']?.toString().trim() ?? '',
      model: json['model']?.toString().trim() ?? '',
      variant: json['variant']?.toString().trim() ?? '',
      engineCapacityCc: (json['engineCapacityCc'] as num?)?.toInt() ?? 0,
      fuelType: json['fuelType']?.toString().trim().toUpperCase() ?? 'PETROL',
      transmission:
          (transmissionRaw != null && transmissionRaw.isNotEmpty)
              ? transmissionRaw
              : null,
      visionClassName:
          (visionRaw != null && visionRaw.isNotEmpty) ? visionRaw : null,
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'brand': brand,
        'model': model,
        'variant': variant,
        'engineCapacityCc': engineCapacityCc,
        'fuelType': fuelType,
        if (transmission != null) 'transmission': transmission,
        if (visionClassName != null) 'visionClassName': visionClassName,
        'isActive': isActive,
      };
}

enum VinDecodeMatchType {
  exactCatalog('EXACT_CATALOG'),
  externalApi('EXTERNAL_API'),
  partialWmi('PARTIAL_WMI'),
  unresolved('UNRESOLVED');

  const VinDecodeMatchType(this.wireValue);
  final String wireValue;

  static VinDecodeMatchType fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    for (final value in values) {
      if (value.wireValue == normalized) return value;
    }
    return VinDecodeMatchType.unresolved;
  }
}

enum VinDecodeSource {
  localRule('LOCAL_RULE'),
  nhtsaVpic('NHTSA_VPIC'),
  localWmi('LOCAL_WMI'),
  none('NONE');

  const VinDecodeSource(this.wireValue);
  final String wireValue;

  static VinDecodeSource fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    for (final value in values) {
      if (value.wireValue == normalized) return value;
    }
    return VinDecodeSource.none;
  }
}

class VinDecodeResult {
  const VinDecodeResult({
    required this.vin,
    required this.wmi,
    this.decodedYear,
    required this.matchType,
    required this.source,
    required this.needsAdminCatalogMapping,
    this.brand,
    this.model,
    this.engineCapacityCc,
    this.matchedPrefix,
    this.catalog,
  });

  final String vin;
  final String wmi;
  final int? decodedYear;
  final VinDecodeMatchType matchType;
  final VinDecodeSource source;
  final bool needsAdminCatalogMapping;
  final String? brand;
  final String? model;
  final int? engineCapacityCc;
  final String? matchedPrefix;
  final VehicleCatalogItem? catalog;

  bool get isExactCatalog =>
      matchType == VinDecodeMatchType.exactCatalog && catalog != null;

  bool get isExternalApi => matchType == VinDecodeMatchType.externalApi;

  bool get isPendingCatalog =>
      needsAdminCatalogMapping || catalog == null;

  factory VinDecodeResult.fromJson(Map<String, dynamic> json) {
    final rawCatalog = json['catalog'];
    final parsedCatalog = rawCatalog is Map<String, dynamic>
        ? VehicleCatalogItem.fromJson(rawCatalog)
        : null;

    final brandRaw = json['brand']?.toString().trim();
    final modelRaw = json['model']?.toString().trim();
    final prefixRaw = json['matchedPrefix']?.toString().trim();

    return VinDecodeResult(
      vin: json['vin']?.toString().trim().toUpperCase() ?? '',
      wmi: json['wmi']?.toString().trim().toUpperCase() ?? '',
      decodedYear: (json['decodedYear'] as num?)?.toInt(),
      matchType:
          VinDecodeMatchType.fromWireValue(json['matchType']?.toString()),
      source: VinDecodeSource.fromWireValue(json['source']?.toString()),
      needsAdminCatalogMapping:
          json['needsAdminCatalogMapping'] as bool? ?? true,
      brand: (brandRaw != null && brandRaw.isNotEmpty) ? brandRaw : null,
      model: (modelRaw != null && modelRaw.isNotEmpty) ? modelRaw : null,
      engineCapacityCc: (json['engineCapacityCc'] as num?)?.toInt(),
      matchedPrefix:
          (prefixRaw != null && prefixRaw.isNotEmpty) ? prefixRaw : null,
      catalog: (parsedCatalog != null && parsedCatalog.id.isNotEmpty)
          ? parsedCatalog
          : null,
    );
  }
}
