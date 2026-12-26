import 'package:flutter/foundation.dart';

import '../../features/diagnostic/screens/models/dtc_model.dart';
import '../network/api_client.dart';

class DtcLogRecord {
  const DtcLogRecord({
    required this.id,
    required this.vehicleId,
    required this.code,
    this.description,
    required this.isResolved,
    required this.detectedAt,
    this.resolvedAt,
  });

  final String id;
  final String vehicleId;
  final String code;
  final String? description;
  final bool isResolved;
  final DateTime detectedAt;
  final DateTime? resolvedAt;

  factory DtcLogRecord.fromJson(Map<String, dynamic> json) {
    return DtcLogRecord(
      id: json['id']?.toString() ?? '',
      vehicleId: json['vehicleId']?.toString() ?? '',
      code: json['code']?.toString().toUpperCase() ?? '',
      description: json['description']?.toString(),
      isResolved: json['isResolved'] == true,
      detectedAt:
          DateTime.tryParse(json['detectedAt']?.toString() ?? '') ??
          DateTime.now(),
      resolvedAt: DateTime.tryParse(json['resolvedAt']?.toString() ?? ''),
    );
  }

  DtcLogRecord copyWith({bool? isResolved, DateTime? resolvedAt}) {
    return DtcLogRecord(
      id: id,
      vehicleId: vehicleId,
      code: code,
      description: description,
      isResolved: isResolved ?? this.isResolved,
      detectedAt: detectedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }

  DtcModel toDtcModel() {
    final parsed = _splitTitleAndDescription(code, description);
    return DtcModel(
      code: code,
      title: parsed.$1,
      description: parsed.$2,
      status: isResolved ? 'Resolved' : 'Terkonfirmasi',
      detailDescription: description,
    );
  }
}

class AnomalyAlertRecord {
  const AnomalyAlertRecord({
    required this.id,
    required this.vehicleId,
    required this.source,
    required this.severity,
    required this.title,
    required this.description,
    required this.isAcknowledged,
    required this.createdAt,
    this.metricsSnapshot,
  });

  final String id;
  final String vehicleId;
  final String source;
  final String severity;
  final String title;
  final String description;
  final bool isAcknowledged;
  final DateTime createdAt;
  final Map<String, dynamic>? metricsSnapshot;

  bool get isCriticalOrHigh =>
      severity.toUpperCase() == 'CRITICAL' || severity.toUpperCase() == 'HIGH';

  List<String> get metricChips {
    final snapshot = metricsSnapshot;
    if (snapshot == null || snapshot.isEmpty) return const [];
    final chips = <String>[];
    final coolant = (snapshot['coolantTempC'] as num?)?.toDouble();
    final voltage = (snapshot['controlModuleVoltageV'] as num?)?.toDouble();
    final rpm = (snapshot['engineRpm'] as num?)?.toDouble();
    final load = (snapshot['engineLoadPct'] as num?)?.toDouble();
    final intake = (snapshot['intakeAirTempC'] as num?)?.toDouble();
    final dtcCode = snapshot['dtcCode']?.toString();
    final anomalyScore = (snapshot['anomalyScore'] as num?)?.toDouble();

    if (dtcCode != null && dtcCode.isNotEmpty) chips.add('DTC $dtcCode');
    if (coolant != null) chips.add('ECT ${coolant.toStringAsFixed(1)}°C');
    if (voltage != null) chips.add('Volt ${voltage.toStringAsFixed(1)}V');
    if (rpm != null) chips.add('RPM ${rpm.toStringAsFixed(0)}');
    if (load != null) chips.add('Load ${load.toStringAsFixed(0)}%');
    if (intake != null) chips.add('IAT ${intake.toStringAsFixed(0)}°C');
    if (anomalyScore != null) {
      chips.add('Score ${anomalyScore.toStringAsFixed(2)}');
    }
    return chips;
  }

  AnomalyAlertRecord copyWith({bool? isAcknowledged}) {
    return AnomalyAlertRecord(
      id: id,
      vehicleId: vehicleId,
      source: source,
      severity: severity,
      title: title,
      description: description,
      isAcknowledged: isAcknowledged ?? this.isAcknowledged,
      createdAt: createdAt,
      metricsSnapshot: metricsSnapshot,
    );
  }

  factory AnomalyAlertRecord.fromJson(Map<String, dynamic> json) {
    final rawSnapshot = json['metricsSnapshot'];
    Map<String, dynamic>? snapshot;
    if (rawSnapshot is Map<String, dynamic>) {
      snapshot = rawSnapshot;
    } else if (rawSnapshot is Map) {
      snapshot = Map<String, dynamic>.from(rawSnapshot);
    }
    return AnomalyAlertRecord(
      id: json['id']?.toString() ?? '',
      vehicleId: json['vehicleId']?.toString() ?? '',
      source: json['source']?.toString() ?? 'OBD_DTC',
      severity: json['severity']?.toString() ?? 'HIGH',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      isAcknowledged: json['isAcknowledged'] == true,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      metricsSnapshot: snapshot,
    );
  }
}

class ClearDtcResult {
  const ClearDtcResult({
    required this.ecuCleared,
    required this.syncedToBackend,
    required this.resolvedCount,
    required this.remainingDtcs,
    required this.message,
    this.healthScore,
    this.healthStatus,
  });

  final bool ecuCleared;
  final bool syncedToBackend;
  final int resolvedCount;
  final List<DtcModel> remainingDtcs;
  final double? healthScore;
  final String? healthStatus;
  final String message;
}

(String, String) _splitTitleAndDescription(
  String code,
  String? rawDescription,
) {
  final cleaned = rawDescription?.trim() ?? '';
  if (cleaned.isEmpty) {
    return (
      'Kode Error ECU $code',
      'Diperlukan pemeriksaan sistem kendaraan via scanner OBD-II',
    );
  }
  final separatorIdx = cleaned.indexOf(' — ');
  if (separatorIdx > 0) {
    final title = cleaned.substring(0, separatorIdx).trim();
    final desc = cleaned.substring(separatorIdx + 3).trim();
    return (
      title.isNotEmpty ? title : 'Kode Error ECU $code',
      desc.isNotEmpty ? desc : cleaned,
    );
  }
  return ('Kode Error ECU $code', cleaned);
}

class DiagnosticsProvider extends ChangeNotifier {
  DiagnosticsProvider({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  List<DtcModel> _lastScannedDtcs = [];
  bool _hasCompletedScan = false;
  bool _isScanning = false;
  bool _syncedToBackend = true;
  DateTime? _lastScannedAt;
  double? _lastHealthScore;
  String? _lastHealthStatus;
  String? _scanErrorMessage;

  List<DtcLogRecord> _dtcHistory = [];
  List<AnomalyAlertRecord> _alertHistory = [];
  bool _isLoadingHistory = false;
  String? _historyErrorMessage;
  String? _activeVehicleId;
  AnomalyAlertRecord? _latestRealtimeAlert;
  int _realtimeAlertSequence = 0;
  final Set<String> _acknowledgingAlertIds = {};
  bool _isClearingDtcs = false;
  bool _disposed = false;

  List<DtcModel> get lastScannedDtcs => List.unmodifiable(_lastScannedDtcs);
  bool get hasCompletedScan => _hasCompletedScan;
  bool get isScanning => _isScanning;
  bool get isClearingDtcs => _isClearingDtcs;
  bool get syncedToBackend => _syncedToBackend;
  DateTime? get lastScannedAt => _lastScannedAt;
  double? get lastHealthScore => _lastHealthScore;
  String? get lastHealthStatus => _lastHealthStatus;
  String? get scanErrorMessage => _scanErrorMessage;

  List<DtcLogRecord> get dtcHistory => List.unmodifiable(_dtcHistory);
  List<AnomalyAlertRecord> get alertHistory => List.unmodifiable(_alertHistory);
  bool get isLoadingHistory => _isLoadingHistory;
  String? get historyErrorMessage => _historyErrorMessage;
  AnomalyAlertRecord? get latestRealtimeAlert => _latestRealtimeAlert;
  int get realtimeAlertSequence => _realtimeAlertSequence;
  int get unacknowledgedAlertsCount =>
      _alertHistory.where((a) => !a.isAcknowledged).length;
  AnomalyAlertRecord? get latestUnacknowledgedAlert {
    for (final alert in _alertHistory) {
      if (!alert.isAcknowledged) return alert;
    }
    return null;
  }

  bool isAcknowledgingAlert(String alertId) =>
      _acknowledgingAlertIds.contains(alertId);

  void setActiveVehicleId(String? vehicleId) {
    final normalized = vehicleId?.trim();
    if (_activeVehicleId == normalized) return;
    _activeVehicleId = normalized;
    _latestRealtimeAlert = null;
    _dtcHistory = [];
    _alertHistory = [];
    _historyErrorMessage = null;
    _notify();
  }

  /// Prepends a real-time alert from WebSocket `/telemetry`, deduplicating by alert ID.
  bool prependRealtimeAlert(Map<String, dynamic> json) {
    final alert = AnomalyAlertRecord.fromJson(json);
    if (alert.vehicleId.isEmpty) return false;
    if (_activeVehicleId != null &&
        _activeVehicleId!.isNotEmpty &&
        alert.vehicleId != _activeVehicleId) {
      return false;
    }
    if (alert.id.isNotEmpty &&
        _alertHistory.any((existing) => existing.id == alert.id)) {
      return false;
    }

    _alertHistory = [alert, ..._alertHistory];
    _latestRealtimeAlert = alert;
    _realtimeAlertSequence += 1;
    _notify();
    return true;
  }

  Future<bool> acknowledgeAlert(
    String alertId, {
    String? vehicleId,
    Future<void> Function(String vehicleId)? onVehicleHealthChanged,
  }) async {
    if (_acknowledgingAlertIds.contains(alertId)) return false;
    _acknowledgingAlertIds.add(alertId);
    _notify();

    try {
      final response = await _apiClient.patch(
        '/api/v1/diagnostics/alerts/$alertId/acknowledge',
      );
      AnomalyAlertRecord? updated;
      if (response is Map<String, dynamic>) {
        updated = AnomalyAlertRecord.fromJson(response);
      }

      _alertHistory = _alertHistory
          .map((item) {
            if (item.id != alertId) return item;
            return updated ?? item.copyWith(isAcknowledged: true);
          })
          .toList(growable: false);

      if (_latestRealtimeAlert?.id == alertId) {
        _latestRealtimeAlert = null;
      }

      final targetVehicleId = updated?.vehicleId.isNotEmpty == true
          ? updated!.vehicleId
          : (vehicleId ?? _activeVehicleId ?? '');
      if (targetVehicleId.isNotEmpty) {
        await onVehicleHealthChanged?.call(targetVehicleId);
      }
      return true;
    } finally {
      _acknowledgingAlertIds.remove(alertId);
      _notify();
    }
  }

  /// Executes OBD-II Mode 04 clear on the ECU, resolves unresolved backend DTC logs,
  /// and re-syncs with `/api/v1/diagnostics/dtc/sync` so PostgreSQL status becomes RESOLVED.
  Future<ClearDtcResult> clearAndSyncDtcs({
    required String vehicleId,
    required Future<bool> Function() clearEcuDtcs,
    Future<List<String>> Function()? verifyEcuDtcs,
    void Function(double healthScore, String healthStatus)? onHealthUpdated,
    Future<void> Function(String vehicleId)? onVehicleHealthChanged,
  }) async {
    _isClearingDtcs = true;
    _scanErrorMessage = null;
    _notify();

    try {
      final cleared = await clearEcuDtcs();
      if (!cleared) {
        return ClearDtcResult(
          ecuCleared: false,
          syncedToBackend: false,
          resolvedCount: 0,
          remainingDtcs: lastScannedDtcs,
          message:
              'ECU menolak atau tidak mengonfirmasi penghapusan DTC (Mode 04).',
        );
      }

      final remainingCodes = verifyEcuDtcs != null
          ? (await verifyEcuDtcs())
                .map((e) => e.trim().toUpperCase())
                .where((e) => e.isNotEmpty)
                .toSet()
                .toList(growable: false)
          : const <String>[];

      try {
        final rawUnresolved = await _apiClient.get(
          '/api/v1/diagnostics/vehicles/$vehicleId/dtc',
          queryParameters: {'onlyUnresolved': 'true'},
        );
        final unresolved = rawUnresolved is List
            ? rawUnresolved
                  .whereType<Map<String, dynamic>>()
                  .map(DtcLogRecord.fromJson)
                  .where((r) => !remainingCodes.contains(r.code))
                  .toList(growable: false)
            : const <DtcLogRecord>[];

        var resolvedCount = 0;
        if (unresolved.isNotEmpty) {
          await Future.wait(
            unresolved.map(
              (record) => _apiClient.patch(
                '/api/v1/diagnostics/dtc/${record.id}/resolve',
              ),
            ),
          );
          resolvedCount = unresolved.length;
        }

        final syncResponse = await _apiClient.post(
          '/api/v1/diagnostics/dtc/sync',
          body: {'vehicleId': vehicleId, 'codes': remainingCodes},
        );

        double? healthScore;
        String? healthStatus;
        final remainingModels = <DtcModel>[];
        if (syncResponse is Map<String, dynamic>) {
          healthScore = (syncResponse['healthScore'] as num?)?.toDouble();
          healthStatus = syncResponse['healthStatus']?.toString();
          _lastHealthScore = healthScore;
          _lastHealthStatus = healthStatus;
          if (healthScore != null && healthStatus != null) {
            onHealthUpdated?.call(healthScore, healthStatus);
          }

          final rawActive =
              syncResponse['activeDtcs'] as List<dynamic>? ?? const [];
          for (final item in rawActive.whereType<Map<String, dynamic>>()) {
            final record = DtcLogRecord.fromJson(item);
            if (remainingCodes.contains(record.code)) {
              remainingModels.add(record.toDtcModel());
            }
          }
        }

        final now = DateTime.now();
        _dtcHistory = _dtcHistory
            .map((item) {
              if (!item.isResolved && !remainingCodes.contains(item.code)) {
                return item.copyWith(isResolved: true, resolvedAt: now);
              }
              return item;
            })
            .toList(growable: false);

        _lastScannedDtcs = remainingModels;
        _hasCompletedScan = true;
        _syncedToBackend = true;
        _lastScannedAt = now;

        if (healthScore == null || healthStatus == null) {
          await onVehicleHealthChanged?.call(vehicleId);
        }

        return ClearDtcResult(
          ecuCleared: true,
          syncedToBackend: true,
          resolvedCount: resolvedCount,
          remainingDtcs: lastScannedDtcs,
          healthScore: healthScore,
          healthStatus: healthStatus,
          message: remainingModels.isEmpty
              ? 'Kode DTC ECU berhasil dihapus & ditandai RESOLVED'
              : 'Mode 04 selesai, ${remainingModels.length} kode permanen masih aktif',
        );
      } on ApiException catch (e) {
        _lastScannedDtcs = remainingCodes
            .map(
              (code) => DtcModel(
                code: code,
                title: 'Kode Error ECU $code',
                description:
                    'Terdeteksi pada ECU (sinkronisasi server tertunda)',
                status: 'Terkonfirmasi',
              ),
            )
            .toList(growable: false);
        _hasCompletedScan = true;
        _syncedToBackend = false;
        _lastScannedAt = DateTime.now();
        _scanErrorMessage = e.isNetworkError
            ? 'DTC ECU berhasil dihapus (Mode 04), namun sinkronisasi RESOLVED ke server tertunda karena offline.'
            : 'DTC ECU terhapus, namun sinkronisasi server gagal: ${e.message}';
        return ClearDtcResult(
          ecuCleared: true,
          syncedToBackend: false,
          resolvedCount: 0,
          remainingDtcs: lastScannedDtcs,
          message: _scanErrorMessage!,
        );
      }
    } finally {
      _isClearingDtcs = false;
      _notify();
    }
  }

  Future<List<DtcModel>> scanAndSyncDtcs({
    required String vehicleId,
    required Future<List<String>> Function() readEcuDtcs,
    void Function(double healthScore, String healthStatus)? onHealthUpdated,
  }) async {
    _isScanning = true;
    _scanErrorMessage = null;
    _notify();

    try {
      final rawCodes = await readEcuDtcs();
      final codes = rawCodes
          .map((e) => e.trim().toUpperCase())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList(growable: false);

      try {
        final response = await _apiClient.post(
          '/api/v1/diagnostics/dtc/sync',
          body: {'vehicleId': vehicleId, 'codes': codes},
        );

        if (response is Map<String, dynamic>) {
          final healthScore = (response['healthScore'] as num?)?.toDouble();
          final healthStatus = response['healthStatus']?.toString();
          _lastHealthScore = healthScore;
          _lastHealthStatus = healthStatus;
          if (healthScore != null && healthStatus != null) {
            onHealthUpdated?.call(healthScore, healthStatus);
          }

          final rawActive =
              response['activeDtcs'] as List<dynamic>? ?? const [];
          final byCode = <String, DtcLogRecord>{};
          for (final item in rawActive.whereType<Map<String, dynamic>>()) {
            final record = DtcLogRecord.fromJson(item);
            byCode[record.code] = record;
          }

          _lastScannedDtcs = codes
              .map((code) {
                final matched = byCode[code];
                if (matched != null) {
                  return matched.toDtcModel();
                }
                return DtcModel(
                  code: code,
                  title: 'Kode Error ECU $code',
                  description:
                      'Terdeteksi pada ECU kendaraan saat pemindaian OBD-II',
                  status: 'Terkonfirmasi',
                );
              })
              .toList(growable: false);

          _syncedToBackend = true;
          _hasCompletedScan = true;
          _lastScannedAt = DateTime.now();
          return lastScannedDtcs;
        }
      } on ApiException catch (e) {
        _syncedToBackend = false;
        _scanErrorMessage = e.isNetworkError
            ? 'Hasil ECU berhasil dibaca (Offline: sinkronisasi backend tertunda)'
            : 'Sinkronisasi server gagal: ${e.message}';
      }

      // Offline / fallback representation preserving real ECU codes read from Mode 03
      _lastScannedDtcs = codes
          .map(
            (code) => DtcModel(
              code: code,
              title: 'Kode Error ECU $code',
              description: 'Terdeteksi langsung dari ECU (belum tersinkronisasi ke server)',
              status: 'Terkonfirmasi',
            ),
          )
          .toList(growable: false);
      _hasCompletedScan = true;
      _lastScannedAt = DateTime.now();
      return lastScannedDtcs;
    } catch (e) {
      _scanErrorMessage = e.toString();
      rethrow;
    } finally {
      _isScanning = false;
      _notify();
    }
  }

  Future<void> fetchVehicleHistory(String vehicleId) async {
    _isLoadingHistory = true;
    _historyErrorMessage = null;
    _notify();

    try {
      final results = await Future.wait<dynamic>([
        _apiClient.get(
          '/api/v1/diagnostics/vehicles/$vehicleId/dtc',
          queryParameters: {'onlyUnresolved': 'false'},
        ),
        _apiClient.get(
          '/api/v1/diagnostics/vehicles/$vehicleId/alerts',
          queryParameters: {'onlyUnacknowledged': 'false', 'limit': '50'},
        ),
      ]);

      final rawDtcs = results[0];
      final rawAlerts = results[1];

      _dtcHistory = rawDtcs is List
          ? rawDtcs
                .whereType<Map<String, dynamic>>()
                .map(DtcLogRecord.fromJson)
                .toList()
          : [];
      _alertHistory = rawAlerts is List
          ? rawAlerts
                .whereType<Map<String, dynamic>>()
                .map(AnomalyAlertRecord.fromJson)
                .toList()
          : [];
    } on ApiException catch (e) {
      _historyErrorMessage = e.message;
    } catch (e) {
      _historyErrorMessage = e.toString();
    } finally {
      _isLoadingHistory = false;
      _notify();
    }
  }

  void clear() {
    _activeVehicleId = null;
    _lastScannedDtcs = [];
    _hasCompletedScan = false;
    _syncedToBackend = true;
    _lastScannedAt = null;
    _lastHealthScore = null;
    _lastHealthStatus = null;
    _scanErrorMessage = null;
    _dtcHistory = [];
    _alertHistory = [];
    _latestRealtimeAlert = null;
    _realtimeAlertSequence = 0;
    _acknowledgingAlertIds.clear();
    _isClearingDtcs = false;
    _historyErrorMessage = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
