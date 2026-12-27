import 'vehicle_catalog_model.dart';

class VehicleModel {
  const VehicleModel({
    required this.id,
    required this.userId,
    this.catalogId,
    required this.licensePlate,
    this.vin,
    required this.brand,
    required this.model,
    required this.year,
    this.engineCapacityCc,
    this.verificationStatus = 'VERIFIED',
    required this.currentOdometerKm,
    required this.healthScore,
    required this.healthStatus,
    this.lastSeenAt,
    this.createdAt,
    this.updatedAt,
    this.catalog,
  });

  final String id;
  final String userId;
  final String? catalogId;
  final String licensePlate;
  final String? vin;
  final String brand;
  final String model;
  final int year;
  final int? engineCapacityCc;
  final String verificationStatus;
  final double currentOdometerKm;
  final double healthScore;
  final String healthStatus;
  final DateTime? lastSeenAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final VehicleCatalogItem? catalog;

  String get displayName => '$brand $model';
  String get displayTitle => '$brand $model ($year)';

  bool get isPendingCatalog =>
      verificationStatus.toUpperCase() == 'PENDING_CATALOG';
  bool get isVerifiedCatalog => !isPendingCatalog;

  bool get isNormalHealth => healthStatus.toUpperCase() == 'NORMAL';
  bool get isWarningHealth => healthStatus.toUpperCase() == 'WARNING';
  bool get isCriticalHealth => healthStatus.toUpperCase() == 'CRITICAL';

  VehicleModel copyWith({
    String? id,
    String? userId,
    String? catalogId,
    String? licensePlate,
    String? vin,
    String? brand,
    String? model,
    int? year,
    int? engineCapacityCc,
    String? verificationStatus,
    double? currentOdometerKm,
    double? healthScore,
    String? healthStatus,
    DateTime? lastSeenAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    VehicleCatalogItem? catalog,
  }) {
    return VehicleModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      catalogId: catalogId ?? this.catalogId,
      licensePlate: licensePlate ?? this.licensePlate,
      vin: vin ?? this.vin,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      year: year ?? this.year,
      engineCapacityCc: engineCapacityCc ?? this.engineCapacityCc,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      currentOdometerKm: currentOdometerKm ?? this.currentOdometerKm,
      healthScore: healthScore ?? this.healthScore,
      healthStatus: healthStatus ?? this.healthStatus,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      catalog: catalog ?? this.catalog,
    );
  }

  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['verificationStatus']?.toString().trim();
    final rawCatalog = json['catalog'];
    final parsedCatalog = rawCatalog is Map<String, dynamic>
        ? VehicleCatalogItem.fromJson(rawCatalog)
        : null;

    return VehicleModel(
      id: json['id']?.toString() ?? '',
      userId: json['userId']?.toString() ?? '',
      catalogId: json['catalogId']?.toString(),
      licensePlate: json['licensePlate']?.toString() ?? '',
      vin: json['vin']?.toString(),
      brand: json['brand']?.toString() ?? '',
      model: json['model']?.toString() ?? '',
      year: (json['year'] as num?)?.toInt() ?? 0,
      engineCapacityCc: (json['engineCapacityCc'] as num?)?.toInt(),
      verificationStatus: (rawStatus != null && rawStatus.isNotEmpty)
          ? rawStatus.toUpperCase()
          : 'VERIFIED',
      currentOdometerKm: (json['currentOdometerKm'] as num?)?.toDouble() ?? 0.0,
      healthScore: (json['healthScore'] as num?)?.toDouble() ?? 100.0,
      healthStatus: json['healthStatus']?.toString() ?? 'NORMAL',
      lastSeenAt: _parseDate(json['lastSeenAt']),
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
      catalog: (parsedCatalog != null && parsedCatalog.id.isNotEmpty)
          ? parsedCatalog
          : null,
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }
}
