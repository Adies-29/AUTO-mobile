import 'dart:async';

import 'package:flutter/foundation.dart';

import '../obd/obd_connection_settings.dart';
import '../obd/obd_tcp_transport.dart';
import '../obd/obd_telemetry_model.dart';
import '../obd/obd_wifi_service.dart';
import '../obd/telemetry_sync_service.dart';

enum ObdConnectionState {
  disconnected,
  connecting,
  connected,
  error,
}

/// Root ChangeNotifier coordinating ELM327 Wi-Fi polling, Android dual-network config,
/// live sensor readings, and backend telemetry synchronization.
class ObdConnectionProvider extends ChangeNotifier {
  ObdConnectionProvider({
    ObdWifiService? obdWifiService,
    TelemetrySyncService? telemetrySyncService,
    String? Function()? tokenProvider,
    String? Function()? userRoleProvider,
    Future<bool> Function()? tokenRefreshHandler,
    Future<void> Function()? onAuthExpired,
    void Function(Map<String, dynamic> alert)? onAnomalyAlert,
  })  : _obdWifiService = obdWifiService ?? ObdWifiService(),
        _onAnomalyAlertHandler = onAnomalyAlert {
    _syncService = telemetrySyncService ??
        TelemetrySyncService(
          tokenProvider: tokenProvider,
          userRoleProvider: userRoleProvider,
          tokenRefreshHandler: tokenRefreshHandler,
          onAuthExpired: onAuthExpired,
          onStatusChanged: _handleSyncStatusChanged,
          onAnomalyAlert: _handleAnomalyAlertFromSync,
        );
    if (telemetrySyncService != null) {
      _syncService.attachAnomalyAlertHandler(_handleAnomalyAlertFromSync);
    }

    _telemetrySub = _obdWifiService.telemetryStream.listen(_handleTelemetryData);
    _rawLogsSub = _obdWifiService.rawLogsStream.listen(_handleRawLogsUpdated);
    _errorSub = _obdWifiService.errorStream.listen(_handleObdStreamError);
  }

  final ObdWifiService _obdWifiService;
  late final TelemetrySyncService _syncService;
  void Function(Map<String, dynamic> alert)? _onAnomalyAlertHandler;

  StreamSubscription<ObdTelemetryData>? _telemetrySub;
  StreamSubscription<List<ObdRawLogEntry>>? _rawLogsSub;
  StreamSubscription<Object>? _errorSub;

  ObdConnectionSettings _settings = ObdConnectionSettings.defaults();
  ObdConnectionState _state = ObdConnectionState.disconnected;
  ObdTelemetryData? _latestTelemetry;
  List<ObdRawLogEntry> _rawLogs = const [];
  String? _errorMessage;
  bool _disposed = false;
  bool _settingsLoaded = false;

  ObdConnectionSettings get settings => _settings;
  ObdConnectionState get state => _state;
  bool get isDisconnected => _state == ObdConnectionState.disconnected;
  bool get isConnecting => _state == ObdConnectionState.connecting;
  bool get isConnected => _state == ObdConnectionState.connected;
  bool get isError => _state == ObdConnectionState.error;

  ObdTelemetryData? get latestTelemetry => _latestTelemetry;
  List<ObdRawLogEntry> get rawLogs => _rawLogs;
  String? get errorMessage => _errorMessage;

  BackendSyncStatus get syncStatus => _syncService.status;
  int get bufferedCount => _syncService.bufferedCount;
  String? get activeTripId => _syncService.activeTripId;
  String? get syncErrorMessage => _syncService.lastError;

  bool get hasCoolantWarning {
    final coolant = _latestTelemetry?.coolantTempC;
    return coolant != null && coolant >= 105.0;
  }

  void attachTokenProvider(String? Function() provider) {
    _syncService.attachTokenProvider(provider);
  }

  void attachUserRoleProvider(String? Function() provider) {
    _syncService.attachUserRoleProvider(provider);
  }

  void attachTokenRefreshHandler(Future<bool> Function()? handler) {
    _syncService.attachTokenRefreshHandler(handler);
  }

  void attachAuthExpiredHandler(Future<void> Function()? handler) {
    _syncService.attachAuthExpiredHandler(handler);
  }

  void attachAnomalyAlertHandler(void Function(Map<String, dynamic> alert)? handler) {
    _onAnomalyAlertHandler = handler;
  }

  void _handleAnomalyAlertFromSync(Map<String, dynamic> alert) {
    if (_disposed) return;
    _onAnomalyAlertHandler?.call(alert);
  }

  Future<void> setActiveVehicleId(String vehicleId) async {
    await ensureSettingsLoaded();
    final trimmed = vehicleId.trim();
    if (trimmed.isEmpty || _settings.vehicleId == trimmed) {
      return;
    }
    await updateSettings(_settings.copyWith(vehicleId: trimmed));
  }

  Future<List<String>> scanDtcs() => _obdWifiService.scanDtcs();

  Future<bool> clearDtcs() => _obdWifiService.clearDtcs();

  Future<String?> readVin() async {
    if (!isConnected) return null;
    return _obdWifiService.readVin();
  }

  Future<void> ensureSettingsLoaded() async {
    if (_settingsLoaded) return;
    _settings = await ObdConnectionSettings.load();
    _settingsLoaded = true;
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> updateSettings(ObdConnectionSettings nextSettings) async {
    _settings = nextSettings;
    _settingsLoaded = true;
    await nextSettings.save();
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Connects to the ELM327 adapter, initializes AT commands, and starts backend sync.
  Future<void> connect({
    String? obdIp,
    int? obdPort,
    String? protocol,
    bool? bindWifiSocket,
  }) async {
    await ensureSettingsLoaded();

    if (obdIp != null || obdPort != null || protocol != null || bindWifiSocket != null) {
      await updateSettings(
        _settings.copyWith(
          obdIp: obdIp,
          obdPort: obdPort,
          protocol: protocol,
          bindWifiSocket: bindWifiSocket,
        ),
      );
    }

    _state = ObdConnectionState.connecting;
    _errorMessage = null;
    _notify();

    try {
      await _obdWifiService.connectAndStartPolling(
        host: _settings.obdIp,
        port: _settings.obdPort,
        bindToWifi: _settings.bindWifiSocket,
        protocolCommand: _settings.protocolCommand,
      );
    } catch (e) {
      _state = ObdConnectionState.error;
      _errorMessage = e is ObdTransportException ? e.message : e.toString();
      _notify();
      return;
    }

    _state = ObdConnectionState.connected;
    _errorMessage = null;
    _notify();

    // Start backend trip & Socket.IO sync (falls back gracefully to offline buffer if unreachable)
    await _syncService.startSync(
      backendBaseUrl: _settings.normalizedBackendUrl,
      vehicleId: _settings.vehicleId,
    );
    _notify();
  }

  Future<void> disconnect() async {
    await _obdWifiService.disconnect();
    await _syncService.stopSync();
    _state = ObdConnectionState.disconnected;
    _errorMessage = null;
    _notify();
  }

  void _handleTelemetryData(ObdTelemetryData data) {
    _latestTelemetry = data;
    _syncService.sendTelemetry(data);
    _notify();
  }

  void _handleRawLogsUpdated(List<ObdRawLogEntry> logs) {
    _rawLogs = logs;
    _notify();
  }

  void _handleObdStreamError(Object error) {
    if (error is ObdTransportException &&
        (error.code == 'DISCONNECTED' || error.code == 'NOT_CONNECTED' || error.code == 'IO_ERROR')) {
      _state = ObdConnectionState.error;
      _errorMessage = error.message;
      unawaited(_syncService.stopSync());
      _notify();
    }
  }

  void _handleSyncStatusChanged() {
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
    _telemetrySub?.cancel();
    _rawLogsSub?.cancel();
    _errorSub?.cancel();
    unawaited(_obdWifiService.dispose());
    _syncService.dispose();
    super.dispose();
  }
}
