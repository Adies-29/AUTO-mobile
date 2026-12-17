import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vehicle_identification_model.dart';
import '../models/vehicle_model.dart';
import '../network/api_client.dart';

class VehiclesProvider extends ChangeNotifier {
  VehiclesProvider({
    ApiClient? apiClient,
    this.onActiveVehicleChanged,
  }) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;
  Future<void> Function(String vehicleId)? onActiveVehicleChanged;

  List<VehicleModel> _vehicles = [];
  String? _selectedVehicleId;
  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _isIdentifying = false;
  String? _errorMessage;
  bool _disposed = false;

  List<VehicleModel> get vehicles => List.unmodifiable(_vehicles);
  String? get selectedVehicleId => _selectedVehicleId;
  bool get isLoading => _isLoading;
  bool get isSubmitting => _isSubmitting;
  bool get isIdentifying => _isIdentifying;
  String? get errorMessage => _errorMessage;

  VehicleModel? get activeVehicle {
    if (_vehicles.isEmpty) return null;
    if (_selectedVehicleId != null) {
      for (final vehicle in _vehicles) {
        if (vehicle.id == _selectedVehicleId) {
          return vehicle;
        }
      }
    }
    return _vehicles.first;
  }

  void attachActiveVehicleCallback(Future<void> Function(String vehicleId) callback) {
    onActiveVehicleChanged = callback;
  }

  Future<void> loadSelectedVehicleId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(ApiClient.selectedVehiclePrefsKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _selectedVehicleId = saved.trim();
        _notify();
      }
    } catch (_) {
      // Ignore prefs errors in tests
    }
  }

  Future<List<VehicleModel>> fetchVehicles() async {
    _isLoading = true;
    _errorMessage = null;
    _notify();

    try {
      await loadSelectedVehicleId();
      final response = await _apiClient.get('/api/v1/vehicles');
      final list = response is List
          ? response
              .whereType<Map<String, dynamic>>()
              .map(VehicleModel.fromJson)
              .toList(growable: true)
          : <VehicleModel>[];

      _vehicles = list;
      await _reconcileActiveVehicle();
      return vehicles;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      return vehicles;
    } catch (e) {
      _errorMessage = e.toString();
      return vehicles;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<VehicleModel?> refreshVehicle(String vehicleId) async {
    try {
      final response = await _apiClient.get('/api/v1/vehicles/$vehicleId');
      if (response is! Map<String, dynamic>) {
        return null;
      }

      final updated = VehicleModel.fromJson(response);
      final exists = _vehicles.any((v) => v.id == updated.id);
      if (exists) {
        _vehicles = _vehicles.map((v) => v.id == updated.id ? updated : v).toList(growable: true);
      } else {
        _vehicles = [updated, ..._vehicles];
      }
      _notify();
      return updated;
    } catch (_) {
      return null;
    }
  }

  Future<VehicleIdentificationResult> identifyVehicleFromPhoto({
    required Uint8List bytes,
    required String filename,
    String? mimeType,
  }) async {
    if (bytes.isEmpty) {
      throw const ApiException(
        message: 'File foto kosong. Silakan pilih atau ambil foto ulang.',
        statusCode: 400,
      );
    }

    _isIdentifying = true;
    _errorMessage = null;
    _notify();

    try {
      final response = await _apiClient.postMultipart(
        '/api/v1/vehicles/identify',
        fieldName: 'image',
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
      );

      if (response is! Map<String, dynamic>) {
        throw const ApiException(
          message: 'Respons identifikasi kendaraan tidak valid.',
        );
      }

      return VehicleIdentificationResult.fromJson(response);
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _notify();
      rethrow;
    } finally {
      _isIdentifying = false;
      _notify();
    }
  }

  Future<VehicleModel> addVehicle({
    required String licensePlate,
    String? vin,
    required String brand,
    required String model,
    required int year,
    int? engineCapacityCc,
    double? currentOdometerKm,
  }) async {
    _isSubmitting = true;
    _errorMessage = null;
    _notify();

    try {
      final response = await _apiClient.post(
        '/api/v1/vehicles',
        body: {
          'licensePlate': licensePlate.trim().toUpperCase(),
          if (vin != null && vin.trim().isNotEmpty) 'vin': vin.trim().toUpperCase(),
          'brand': brand.trim(),
          'model': model.trim(),
          'year': year,
          'engineCapacityCc': ?engineCapacityCc,
          'currentOdometerKm': ?currentOdometerKm,
        },
      );

      if (response is! Map<String, dynamic>) {
        throw const ApiException(message: 'Respons tambah mobil tidak valid');
      }

      final created = VehicleModel.fromJson(response);
      _vehicles = [created, ..._vehicles];

      if (_selectedVehicleId == null || _vehicles.length == 1) {
        await selectActiveVehicle(created);
      } else {
        _notify();
      }
      return created;
    } on ApiException catch (e) {
      final msg = e.isConflict ? 'Plat nomor atau VIN sudah terdaftar.' : e.message;
      _errorMessage = msg;
      _notify();
      throw ApiException(message: msg, statusCode: e.statusCode);
    } finally {
      _isSubmitting = false;
      _notify();
    }
  }

  Future<VehicleModel> updateVehicle(
    String id, {
    String? licensePlate,
    String? vin,
    String? brand,
    String? model,
    int? year,
    int? engineCapacityCc,
    double? currentOdometerKm,
  }) async {
    _isSubmitting = true;
    _errorMessage = null;
    _notify();

    try {
      final body = <String, dynamic>{
        if (licensePlate != null) 'licensePlate': licensePlate.trim().toUpperCase(),
        if (vin != null) 'vin': vin.trim().toUpperCase(),
        if (brand != null) 'brand': brand.trim(),
        if (model != null) 'model': model.trim(),
        'year': ?year,
        'engineCapacityCc': ?engineCapacityCc,
        'currentOdometerKm': ?currentOdometerKm,
      };

      final response = await _apiClient.patch('/api/v1/vehicles/$id', body: body);
      if (response is! Map<String, dynamic>) {
        throw const ApiException(message: 'Respons pembaruan mobil tidak valid');
      }

      final updated = VehicleModel.fromJson(response);
      _vehicles = _vehicles.map((v) => v.id == id ? updated : v).toList(growable: true);
      _notify();
      return updated;
    } on ApiException catch (e) {
      final msg = e.isConflict ? 'Plat nomor atau VIN sudah digunakan kendaraan lain.' : e.message;
      _errorMessage = msg;
      _notify();
      throw ApiException(message: msg, statusCode: e.statusCode);
    } finally {
      _isSubmitting = false;
      _notify();
    }
  }

  Future<void> deleteVehicle(String id) async {
    _isSubmitting = true;
    _errorMessage = null;
    _notify();

    try {
      await _apiClient.delete('/api/v1/vehicles/$id');
      _vehicles = _vehicles.where((v) => v.id != id).toList(growable: true);
      if (_selectedVehicleId == id) {
        _selectedVehicleId = null;
        await _reconcileActiveVehicle();
      }
      _notify();
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _notify();
      rethrow;
    } finally {
      _isSubmitting = false;
      _notify();
    }
  }

  Future<void> selectActiveVehicle(VehicleModel vehicle) async {
    _selectedVehicleId = vehicle.id;
    await _persistSelectedVehicleId(vehicle.id);
    await onActiveVehicleChanged?.call(vehicle.id);
    _notify();
  }

  Future<void> selectActiveVehicleById(String vehicleId) async {
    for (final vehicle in _vehicles) {
      if (vehicle.id == vehicleId) {
        await selectActiveVehicle(vehicle);
        return;
      }
    }
    _selectedVehicleId = vehicleId;
    await _persistSelectedVehicleId(vehicleId);
    await onActiveVehicleChanged?.call(vehicleId);
    _notify();
  }

  void updateVehicleHealth(
    String vehicleId, {
    required double healthScore,
    required String healthStatus,
  }) {
    var updatedAny = false;
    _vehicles = _vehicles.map((vehicle) {
      if (vehicle.id == vehicleId) {
        updatedAny = true;
        return vehicle.copyWith(
          healthScore: healthScore,
          healthStatus: healthStatus,
        );
      }
      return vehicle;
    }).toList(growable: true);
    if (updatedAny) {
      _notify();
    }
  }

  Future<void> clear() async {
    _vehicles = [];
    _selectedVehicleId = null;
    _errorMessage = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(ApiClient.selectedVehiclePrefsKey);
    } catch (_) {
      // Ignore prefs errors in tests
    }
    _notify();
  }

  Future<void> _reconcileActiveVehicle() async {
    if (_vehicles.isEmpty) {
      _selectedVehicleId = null;
      return;
    }

    final existingMatch = _vehicles.any((v) => v.id == _selectedVehicleId);
    if (!existingMatch) {
      final fallback = _vehicles.first;
      _selectedVehicleId = fallback.id;
      await _persistSelectedVehicleId(fallback.id);
      await onActiveVehicleChanged?.call(fallback.id);
    } else if (_selectedVehicleId != null) {
      await onActiveVehicleChanged?.call(_selectedVehicleId!);
    }
  }

  Future<void> _persistSelectedVehicleId(String vehicleId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(ApiClient.selectedVehiclePrefsKey, vehicleId);
    } catch (_) {
      // Ignore prefs errors in tests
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
