import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/maintenance_model.dart';
import '../network/api_client.dart';

class ReminderProvider extends ChangeNotifier {
  ReminderProvider({
    ApiClient? apiClient,
    this.onMaintenanceCompleted,
  }) : _apiClient = apiClient ?? ApiClient();

  static const String _recordsPrefsPrefix = 'maintenance_records_';
  static const String _lastOilPrefsPrefix = 'reminder_last_oil_date_';
  static const String _activePrefsPrefix = 'reminder_active_';

  final ApiClient _apiClient;
  Future<void> Function(String vehicleId)? onMaintenanceCompleted;

  bool _isReminderActive = true;
  DateTime _lastServiceDate = DateTime.now();
  String? _activeVehicleId;
  List<MaintenanceRecordModel> _records = [];
  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _isOfflineFallback = false;
  String? _errorMessage;
  bool _disposed = false;

  bool get isReminderActive => _isReminderActive;
  DateTime get lastServiceDate => _lastServiceDate;
  String? get activeVehicleId => _activeVehicleId;
  List<MaintenanceRecordModel> get records => List.unmodifiable(_records);
  bool get isLoading => _isLoading;
  bool get isSubmitting => _isSubmitting;
  bool get isOfflineFallback => _isOfflineFallback;
  String? get errorMessage => _errorMessage;

  List<MaintenanceRecordModel> get activeRecords {
    final now = DateTime.now();
    final list = _records.where((r) => r.isActive).toList(growable: false);
    list.sort((a, b) {
      final aOverdue = a.isOverdueAt(now) ? 0 : 1;
      final bOverdue = b.isOverdueAt(now) ? 0 : 1;
      if (aOverdue != bOverdue) return aOverdue.compareTo(bOverdue);

      final aAuto = a.isAutoTriggered ? 0 : 1;
      final bAuto = b.isAutoTriggered ? 0 : 1;
      if (aAuto != bAuto) return aAuto.compareTo(bAuto);

      if (a.dueDate != null && b.dueDate != null) {
        return a.dueDate!.compareTo(b.dueDate!);
      }
      if (a.dueDate != null) return -1;
      if (b.dueDate != null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  List<MaintenanceRecordModel> get completedRecords =>
      _records.where((r) => r.isCompleted).toList(growable: false);

  int get activeCount => activeRecords.length;

  MaintenanceRecordModel? get nextUpcomingRecord {
    final active = activeRecords;
    return active.isNotEmpty ? active.first : null;
  }

  bool get hasUrgentMaintenance {
    final now = DateTime.now();
    for (final record in activeRecords) {
      if (record.isOverdueAt(now) || record.isAutoTriggered) {
        return true;
      }
      final days = record.daysUntilDue(now);
      if (days != null && days <= 7) {
        return true;
      }
    }
    return false;
  }

  DateTime get estimatedNextOilChangeDate => addMonths(_lastServiceDate, 3);

  void attachMaintenanceCompletedCallback(
    Future<void> Function(String vehicleId)? callback,
  ) {
    onMaintenanceCompleted = callback;
  }

  static DateTime addMonths(DateTime date, int months) {
    var year = date.year;
    var month = date.month + months;
    while (month > 12) {
      month -= 12;
      year++;
    }
    var day = date.day;
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    if (day > daysInMonth) day = daysInMonth;
    return DateTime(year, month, day);
  }

  Future<void> toggleReminder(bool value) async {
    _isReminderActive = value;
    _notify();
    await _saveLocalSettings(_activeVehicleId);
  }

  Future<void> setLastServiceDate(DateTime date, {String? vehicleId}) async {
    _lastServiceDate = date;
    _notify();
    await _saveLocalSettings(vehicleId ?? _activeVehicleId);
  }

  Future<void> onActiveVehicleChanged(
    String vehicleId, {
    bool fetchRemote = true,
  }) async {
    final trimmed = vehicleId.trim();
    if (trimmed.isEmpty) return;

    _activeVehicleId = trimmed;
    _errorMessage = null;
    await _loadLocalState(trimmed);
    _notify();

    if (fetchRemote && (_apiClient.accessToken?.isNotEmpty ?? false)) {
      await fetchMaintenanceForVehicle(trimmed);
    }
  }

  Future<List<MaintenanceRecordModel>> fetchMaintenanceForVehicle(
    String vehicleId,
  ) async {
    final trimmed = vehicleId.trim();
    if (trimmed.isEmpty) return const [];

    _activeVehicleId = trimmed;
    _isLoading = true;
    _errorMessage = null;
    _notify();

    try {
      final response = await _apiClient.get(
        '/api/v1/maintenance/vehicles/$trimmed',
      );
      final parsed = response is List
          ? response
              .whereType<Map<String, dynamic>>()
              .map(MaintenanceRecordModel.fromJson)
              .toList(growable: false)
          : <MaintenanceRecordModel>[];

      _records = parsed;
      _isOfflineFallback = false;
      await _cacheRecords(trimmed, parsed);
      return records;
    } on ApiException catch (e) {
      if (e.isNetworkError) {
        final cached = await _loadCachedRecords(trimmed);
        _records = cached;
        _isOfflineFallback = true;
        _errorMessage = cached.isEmpty ? e.message : null;
      } else {
        _errorMessage = e.isForbidden
            ? 'Anda tidak memiliki akses ke data perawatan kendaraan ini.'
            : e.message;
      }
      return records;
    } catch (e) {
      _errorMessage = e.toString();
      return records;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<MaintenanceRecordModel> createMaintenanceSchedule({
    required String vehicleId,
    required MaintenanceType type,
    required String title,
    MaintenanceStatus status = MaintenanceStatus.scheduled,
    DateTime? dueDate,
    double? targetOdometerKm,
    String? notes,
    double? costEstimate,
    DateTime? lastOilDate,
  }) async {
    _isSubmitting = true;
    _errorMessage = null;
    _notify();

    if (lastOilDate != null) {
      _lastServiceDate = lastOilDate;
      await _saveLocalSettings(vehicleId);
    }

    try {
      final body = <String, dynamic>{
        'vehicleId': vehicleId,
        'type': type.wireValue,
        'status': status.wireValue,
        'title': title.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        'targetOdometerKm': ?targetOdometerKm,
        if (dueDate != null) 'dueDate': dueDate.toUtc().toIso8601String(),
        'costEstimate': ?costEstimate,
      };

      final response = await _apiClient.post('/api/v1/maintenance', body: body);
      if (response is! Map<String, dynamic>) {
        throw const ApiException(message: 'Respons jadwal servis tidak valid');
      }

      final created = MaintenanceRecordModel.fromJson(response);
      _records = [created, ..._records];
      _isOfflineFallback = false;
      await _cacheRecords(vehicleId, _records);
      _notify();
      return created;
    } on ApiException catch (e) {
      final msg = e.isForbidden
          ? 'Aksi ini hanya tersedia untuk Admin atau pemilik kendaraan.'
          : e.message;
      _errorMessage = msg;
      _notify();
      throw ApiException(
        message: msg,
        statusCode: e.statusCode,
        isNetworkError: e.isNetworkError,
      );
    } finally {
      _isSubmitting = false;
      _notify();
    }
  }

  Future<MaintenanceRecordModel> markMaintenanceCompleted(
    String id, {
    String? notes,
    double? costEstimate,
  }) async {
    _isSubmitting = true;
    _errorMessage = null;
    _notify();

    try {
      final body = <String, dynamic>{
        'status': MaintenanceStatus.completed.wireValue,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        'costEstimate': ?costEstimate,
      };

      final response = await _apiClient.patch(
        '/api/v1/maintenance/$id/status',
        body: body,
      );
      if (response is! Map<String, dynamic>) {
        throw const ApiException(
          message: 'Respons penyelesaian servis tidak valid',
        );
      }

      final updated = MaintenanceRecordModel.fromJson(response);
      _records = _records
          .map((item) => item.id == id ? updated : item)
          .toList(growable: false);
      _isOfflineFallback = false;

      final vehicleId = updated.vehicleId.isNotEmpty
          ? updated.vehicleId
          : (_activeVehicleId ?? '');
      if (vehicleId.isNotEmpty) {
        await _cacheRecords(vehicleId, _records);
        if (updated.type == MaintenanceType.oilChange) {
          _lastServiceDate = updated.completedAt ?? DateTime.now();
          await _saveLocalSettings(vehicleId);
        }
        await onMaintenanceCompleted?.call(vehicleId);
      }

      _notify();
      return updated;
    } on ApiException catch (e) {
      final msg = e.isForbidden
          ? 'Aksi ini hanya tersedia untuk Admin atau pemilik kendaraan.'
          : e.message;
      _errorMessage = msg;
      _notify();
      throw ApiException(
        message: msg,
        statusCode: e.statusCode,
        isNetworkError: e.isNetworkError,
      );
    } finally {
      _isSubmitting = false;
      _notify();
    }
  }

  String formatDate(DateTime date) {
    final local = date.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Ags',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  void clear() {
    _activeVehicleId = null;
    _records = [];
    _isLoading = false;
    _isSubmitting = false;
    _isOfflineFallback = false;
    _errorMessage = null;
    _lastServiceDate = DateTime.now();
    _isReminderActive = true;
    _notify();
  }

  Future<void> _loadLocalState(String vehicleId) async {
    final cached = await _loadCachedRecords(vehicleId);
    _records = cached;

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawDate = prefs.getString('$_lastOilPrefsPrefix$vehicleId');
      final parsedDate = rawDate != null ? DateTime.tryParse(rawDate) : null;
      _lastServiceDate = parsedDate ?? DateTime.now();
      _isReminderActive = prefs.getBool('$_activePrefsPrefix$vehicleId') ?? true;
    } catch (_) {
      // Ignore prefs read issues during widget tests
    }
  }

  Future<void> _saveLocalSettings(String? vehicleId) async {
    final keySuffix = (vehicleId != null && vehicleId.isNotEmpty)
        ? vehicleId
        : 'default';
    try {
      final prefs = await SharedPreferences.getInstance();
      await Future.wait([
        prefs.setString(
          '$_lastOilPrefsPrefix$keySuffix',
          _lastServiceDate.toIso8601String(),
        ),
        prefs.setBool('$_activePrefsPrefix$keySuffix', _isReminderActive),
      ]);
    } catch (_) {
      // Ignore prefs write issues during tests
    }
  }

  Future<void> _cacheRecords(
    String vehicleId,
    List<MaintenanceRecordModel> items,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
      await prefs.setString('$_recordsPrefsPrefix$vehicleId', encoded);
    } catch (_) {
      // Ignore prefs write issues during tests
    }
  }

  Future<List<MaintenanceRecordModel>> _loadCachedRecords(
    String vehicleId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_recordsPrefsPrefix$vehicleId');
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MaintenanceRecordModel.fromJson)
          .toList(growable: false);
    } catch (_) {
      return [];
    }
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
