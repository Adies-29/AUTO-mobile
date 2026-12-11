enum MaintenanceType {
  oilChange('OIL_CHANGE', 'Ganti Oli Mesin'),
  coolantFlush('COOLANT_FLUSH', 'Kuras Cairan Radiator'),
  batteryCheck('BATTERY_CHECK', 'Pemeriksaan Aki & Alternator'),
  sparkPlugReplacement('SPARK_PLUG_REPLACEMENT', 'Penggantian Busi'),
  airFilterCleaning('AIR_FILTER_CLEANING', 'Pembersihan Filter Udara'),
  generalInspection('GENERAL_INSPECTION', 'Inspeksi Umum Mesin'),
  ecuDiagnostic('ECU_DIAGNOSTIC', 'Diagnostik ECU');

  const MaintenanceType(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static MaintenanceType fromWire(String? value) {
    final normalized = value?.trim().toUpperCase();
    for (final item in MaintenanceType.values) {
      if (item.wireValue == normalized) {
        return item;
      }
    }
    return MaintenanceType.generalInspection;
  }
}

enum MaintenanceStatus {
  pending('PENDING', 'Menunggu'),
  scheduled('SCHEDULED', 'Terjadwal'),
  inProgress('IN_PROGRESS', 'Dikerjakan'),
  completed('COMPLETED', 'Selesai'),
  overdue('OVERDUE', 'Terlambat');

  const MaintenanceStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static MaintenanceStatus fromWire(String? value) {
    final normalized = value?.trim().toUpperCase();
    for (final item in MaintenanceStatus.values) {
      if (item.wireValue == normalized) {
        return item;
      }
    }
    return MaintenanceStatus.pending;
  }
}

class MaintenanceRecordModel {
  const MaintenanceRecordModel({
    required this.id,
    required this.vehicleId,
    required this.type,
    required this.status,
    required this.title,
    this.notes,
    this.triggeredByAlertId,
    this.targetOdometerKm,
    this.dueDate,
    this.completedAt,
    this.costEstimate,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String vehicleId;
  final MaintenanceType type;
  final MaintenanceStatus status;
  final String title;
  final String? notes;
  final String? triggeredByAlertId;
  final double? targetOdometerKm;
  final DateTime? dueDate;
  final DateTime? completedAt;
  final double? costEstimate;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isCompleted => status == MaintenanceStatus.completed;
  bool get isActive => !isCompleted;
  bool get isAutoTriggered =>
      triggeredByAlertId != null && triggeredByAlertId!.isNotEmpty;

  bool isOverdueAt(DateTime now) {
    if (isCompleted) return false;
    if (status == MaintenanceStatus.overdue) return true;
    final due = dueDate?.toLocal();
    if (due == null) return false;
    final todayStart = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    return dueDay.isBefore(todayStart);
  }

  int? daysUntilDue(DateTime now) {
    final due = dueDate?.toLocal();
    if (due == null) return null;
    final todayStart = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    return dueDay.difference(todayStart).inDays;
  }

  String dueSummaryLabel(DateTime now) {
    if (isCompleted) return 'Selesai';
    final days = daysUntilDue(now);
    if (days == null) {
      return isAutoTriggered ? 'Tindak Lanjut' : status.label;
    }
    if (days < 0) return 'Terlambat ${days.abs()} Hari';
    if (days == 0) return 'Hari Ini';
    return '$days Hari Lagi';
  }

  MaintenanceRecordModel copyWith({
    MaintenanceStatus? status,
    String? notes,
    DateTime? completedAt,
    double? costEstimate,
    DateTime? updatedAt,
  }) {
    return MaintenanceRecordModel(
      id: id,
      vehicleId: vehicleId,
      type: type,
      status: status ?? this.status,
      title: title,
      notes: notes ?? this.notes,
      triggeredByAlertId: triggeredByAlertId,
      targetOdometerKm: targetOdometerKm,
      dueDate: dueDate,
      completedAt: completedAt ?? this.completedAt,
      costEstimate: costEstimate ?? this.costEstimate,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory MaintenanceRecordModel.fromJson(Map<String, dynamic> json) {
    return MaintenanceRecordModel(
      id: json['id']?.toString() ?? '',
      vehicleId: json['vehicleId']?.toString() ?? '',
      type: MaintenanceType.fromWire(json['type']?.toString()),
      status: MaintenanceStatus.fromWire(json['status']?.toString()),
      title: json['title']?.toString() ?? 'Perawatan Kendaraan',
      notes: json['notes']?.toString(),
      triggeredByAlertId: json['triggeredByAlertId']?.toString(),
      targetOdometerKm: (json['targetOdometerKm'] as num?)?.toDouble(),
      dueDate: _parseDate(json['dueDate']),
      completedAt: _parseDate(json['completedAt']),
      costEstimate: _parseNum(json['costEstimate']),
      createdAt: _parseDate(json['createdAt']) ?? DateTime.now(),
      updatedAt: _parseDate(json['updatedAt']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'vehicleId': vehicleId,
      'type': type.wireValue,
      'status': status.wireValue,
      'title': title,
      if (notes != null) 'notes': notes,
      if (triggeredByAlertId != null) 'triggeredByAlertId': triggeredByAlertId,
      if (targetOdometerKm != null) 'targetOdometerKm': targetOdometerKm,
      if (dueDate != null) 'dueDate': dueDate!.toUtc().toIso8601String(),
      if (completedAt != null) 'completedAt': completedAt!.toUtc().toIso8601String(),
      if (costEstimate != null) 'costEstimate': costEstimate,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  static double? _parseNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}
