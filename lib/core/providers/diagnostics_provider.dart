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
      detectedAt: DateTime.tryParse(json['detectedAt']?.toString() ?? '') ?? DateTime.now(),
      resolvedAt: DateTime.tryParse(json['resolvedAt']?.toString() ?? ''),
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
  });

  final String id;
  final String vehicleId;
  final String source;
  final String severity;
  final String title;
  final String description;
  final bool isAcknowledged;
  final DateTime createdAt;

  factory AnomalyAlertRecord.fromJson(Map<String, dynamic> json) {
    return AnomalyAlertRecord(
      id: json['id']?.toString() ?? '',
      vehicleId: json['vehicleId']?.toString() ?? '',
      source: json['source']?.toString() ?? 'OBD_DTC',
      severity: json['severity']?.toString() ?? 'HIGH',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      isAcknowledged: json['isAcknowledged'] == true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

(String, String) _splitTitleAndDescription(String code, String? rawDescription) {
  final cleaned = rawDescription?.trim() ?? '';
  if (cleaned.isEmpty) {
    return ('Kode Error ECU $code', 'Diperlukan pemeriksaan sistem kendaraan via scanner OBD-II');
  }
  final separatorIdx = cleaned.indexOf(' — ');
  if (separatorIdx > 0) {
    final title = cleaned.substring(0, separatorIdx).trim();
    final desc = cleaned.substring(separatorIdx + 3).trim();
    return (title.isNotEmpty ? title : 'Kode Error ECU $code', desc.isNotEmpty ? desc : cleaned);
  }
  return ('Kode Error ECU $code', cleaned);
}

class DiagnosticsProvider extends ChangeNotifier {
  DiagnosticsProvider({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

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
  bool _disposed = false;

  List<DtcModel> get lastScannedDtcs => List.unmodifiable(_lastScannedDtcs);
  bool get hasCompletedScan => _hasCompletedScan;
  bool get isScanning => _isScanning;
  bool get syncedToBackend => _syncedToBackend;
  DateTime? get lastScannedAt => _lastScannedAt;
  double? get lastHealthScore => _lastHealthScore;
  String? get lastHealthStatus => _lastHealthStatus;
  String? get scanErrorMessage => _scanErrorMessage;

  List<DtcLogRecord> get dtcHistory => List.unmodifiable(_dtcHistory);
  List<AnomalyAlertRecord> get alertHistory => List.unmodifiable(_alertHistory);
  bool get isLoadingHistory => _isLoadingHistory;
  String? get historyErrorMessage => _historyErrorMessage;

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
          body: {
            'vehicleId': vehicleId,
            'codes': codes,
          },
        );

        if (response is Map<String, dynamic>) {
          final healthScore = (response['healthScore'] as num?)?.toDouble();
          final healthStatus = response['healthStatus']?.toString();
          _lastHealthScore = healthScore;
          _lastHealthStatus = healthStatus;
          if (healthScore != null && healthStatus != null) {
            onHealthUpdated?.call(healthScore, healthStatus);
          }

          final rawActive = response['activeDtcs'] as List<dynamic>? ?? const [];
          final byCode = <String, DtcLogRecord>{};
          for (final item in rawActive.whereType<Map<String, dynamic>>()) {
            final record = DtcLogRecord.fromJson(item);
            byCode[record.code] = record;
          }

          _lastScannedDtcs = codes.map((code) {
            final matched = byCode[code];
            if (matched != null) {
              return matched.toDtcModel();
            }
            return DtcModel(
              code: code,
              title: 'Kode Error ECU $code',
              description: 'Terdeteksi pada ECU kendaraan saat pemindaian OBD-II',
              status: 'Terkonfirmasi',
            );
          }).toList(growable: false);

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
          ? rawDtcs.whereType<Map<String, dynamic>>().map(DtcLogRecord.fromJson).toList()
          : [];
      _alertHistory = rawAlerts is List
          ? rawAlerts.whereType<Map<String, dynamic>>().map(AnomalyAlertRecord.fromJson).toList()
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
    _lastScannedDtcs = [];
    _hasCompletedScan = false;
    _syncedToBackend = true;
    _lastScannedAt = null;
    _lastHealthScore = null;
    _lastHealthStatus = null;
    _scanErrorMessage = null;
    _dtcHistory = [];
    _alertHistory = [];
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
