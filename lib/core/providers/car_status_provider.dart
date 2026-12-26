import 'package:flutter/material.dart';
import 'package:auto/features/diagnostic/screens/models/dtc_model.dart';

class CarStatusProvider extends ChangeNotifier {
  bool _hasError = false;
  bool _isConnected = false;
  List<DtcModel> _dtcList = [];
  double? _healthScore;
  String? _healthStatus;
  String? _alertSeverity;

  bool get hasError => _hasError;
  bool get isConnected => _isConnected;
  List<DtcModel> get dtcList => _dtcList;
  double? get healthScore => _healthScore;
  String? get healthStatus => _healthStatus;
  String? get alertSeverity => _alertSeverity;

  void updateCarStatus({
    required bool hasError,
    required List<DtcModel> dtcList,
    bool isConnected = true,
    double? healthScore,
    String? healthStatus,
  }) {
    _hasError = hasError;
    _dtcList = dtcList;
    _isConnected = isConnected;
    _healthScore = healthScore;
    _healthStatus = healthStatus;
    if (healthStatus?.trim().toUpperCase() == 'NORMAL') {
      _alertSeverity = null;
    }
    notifyListeners();
  }

  void updateVehicleHealth({
    required double? healthScore,
    required String? healthStatus,
  }) {
    final nextAlertSeverity = healthStatus?.trim().toUpperCase() == 'NORMAL'
        ? null
        : _alertSeverity;
    if (_healthScore == healthScore &&
        _healthStatus == healthStatus &&
        _alertSeverity == nextAlertSeverity) {
      return;
    }
    _healthScore = healthScore;
    _healthStatus = healthStatus;
    _alertSeverity = nextAlertSeverity;
    notifyListeners();
  }

  void updateAnomalySeverity(String? severity) {
    if (_alertSeverity == severity) return;
    _alertSeverity = severity;
    notifyListeners();
  }

  void reset() {
    _hasError = false;
    _isConnected = false;
    _dtcList = [];
    _healthScore = null;
    _healthStatus = null;
    _alertSeverity = null;
    notifyListeners();
  }
}
