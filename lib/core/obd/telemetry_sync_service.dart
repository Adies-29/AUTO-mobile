import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as sio;

import '../network/api_client.dart';
import 'obd_telemetry_model.dart';

enum BackendSyncStatus {
  idle,
  syncedLive,
  offlineBuffered,
  backendOffline,
}

enum _RefreshOutcome {
  refreshed,
  rejected,
  networkError,
}

typedef SocketFactory = sio.Socket Function(String url, {String? accessToken});

/// Synchronizes live OBD-II telemetry to the NestJS backend via Socket.IO (/telemetry)
/// with local buffering (up to 500 records), HTTP batch fallback (/api/v1/telemetry/ingest),
/// and single-flight JWT refresh support on 401 responses.
class TelemetrySyncService {
  TelemetrySyncService({
    http.Client? httpClient,
    SocketFactory? socketFactory,
    this.tokenProvider,
    this.userRoleProvider,
    this.tokenRefreshHandler,
    this.onAuthExpired,
    this.onStatusChanged,
    this.onAnomalyAlert,
  })  : _httpClient = httpClient ?? http.Client(),
        _socketFactory = socketFactory ?? _defaultSocketFactory;

  static const int maxBufferCapacity = 500;
  static const int maxBatchSize = 50;
  static const Duration httpTimeout = Duration(seconds: 4);

  static sio.Socket _defaultSocketFactory(String url, {String? accessToken}) {
    final builder = sio.OptionBuilder()
        .setTransports(['websocket'])
        .enableForceNew()
        .disableAutoConnect()
        .enableReconnection();
    if (accessToken != null && accessToken.trim().isNotEmpty) {
      builder.setAuth(<String, dynamic>{'token': accessToken.trim()});
    }
    return sio.io(url, builder.build());
  }

  final http.Client _httpClient;
  final SocketFactory _socketFactory;
  String? Function()? tokenProvider;
  String? Function()? userRoleProvider;
  Future<bool> Function()? tokenRefreshHandler;
  Future<void> Function()? onAuthExpired;
  final VoidCallback? onStatusChanged;
  void Function(Map<String, dynamic> alert)? onAnomalyAlert;

  final ListQueue<ObdTelemetryPayload> _offlineBuffer =
      ListQueue<ObdTelemetryPayload>(maxBufferCapacity);

  sio.Socket? _socket;
  String? _backendBaseUrl;
  String? _vehicleId;
  String? _explicitAccessToken;
  String? _tripId;
  BackendSyncStatus _status = BackendSyncStatus.idle;
  String? _lastError;
  bool _isActive = false;
  bool _isFlushing = false;
  bool _isStartingTrip = false;
  bool _hasAttemptedSocketRefresh = false;
  bool _isHandlingSocketAuthError = false;

  BackendSyncStatus get status => _status;
  int get bufferedCount => _offlineBuffer.length;
  String? get activeTripId => _tripId;
  String? get lastError => _lastError;

  void attachTokenProvider(String? Function() provider) {
    tokenProvider = provider;
  }

  void attachUserRoleProvider(String? Function() provider) {
    userRoleProvider = provider;
  }

  void attachTokenRefreshHandler(Future<bool> Function()? handler) {
    tokenRefreshHandler = handler;
  }

  void attachAuthExpiredHandler(Future<void> Function()? handler) {
    onAuthExpired = handler;
  }

  void attachAnomalyAlertHandler(void Function(Map<String, dynamic> alert)? handler) {
    onAnomalyAlert = handler;
  }

  String? get _resolvedAccessToken {
    final fromProvider = tokenProvider?.call()?.trim();
    if (fromProvider != null && fromProvider.isNotEmpty) {
      return fromProvider;
    }
    final explicit = _explicitAccessToken?.trim();
    return (explicit != null && explicit.isNotEmpty) ? explicit : null;
  }

  Map<String, String> _buildJsonHeaders() {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = _resolvedAccessToken;
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<void> startSync({
    required String backendBaseUrl,
    required String vehicleId,
    String? accessToken,
  }) async {
    await stopSync();

    _backendBaseUrl = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    _vehicleId = vehicleId.trim();
    _explicitAccessToken = accessToken;
    _tripId = null;
    _lastError = null;
    _hasAttemptedSocketRefresh = false;
    _isHandlingSocketAuthError = false;
    _isActive = true;

    await _tryStartTrip();
    if (!_isActive) return;
    _connectSocket();
  }

  Future<_RefreshOutcome> _attemptTokenRefresh() async {
    final handler = tokenRefreshHandler;
    if (handler == null) {
      return _RefreshOutcome.rejected;
    }

    try {
      final refreshed = await handler();
      return refreshed ? _RefreshOutcome.refreshed : _RefreshOutcome.rejected;
    } on ApiException catch (e) {
      if (e.isNetworkError) {
        return _RefreshOutcome.networkError;
      }
      return e.isUnauthorized ? _RefreshOutcome.rejected : _RefreshOutcome.networkError;
    } catch (_) {
      return _RefreshOutcome.networkError;
    }
  }

  Future<http.Response> _postStartTrip(String baseUrl, String vehicleId) {
    return _httpClient
        .post(
          Uri.parse('$baseUrl/api/v1/telemetry/trips/start'),
          headers: _buildJsonHeaders(),
          body: jsonEncode({'vehicleId': vehicleId}),
        )
        .timeout(httpTimeout);
  }

  Future<void> _tryStartTrip() async {
    final baseUrl = _backendBaseUrl;
    final vehicleId = _vehicleId;
    if (baseUrl == null || vehicleId == null || _isStartingTrip || _tripId != null) {
      return;
    }

    _isStartingTrip = true;
    try {
      var response = await _postStartTrip(baseUrl, vehicleId);

      if (response.statusCode == 401) {
        final outcome = await _attemptTokenRefresh();
        if (outcome == _RefreshOutcome.refreshed) {
          response = await _postStartTrip(baseUrl, vehicleId);
        } else if (outcome == _RefreshOutcome.networkError) {
          _lastError = 'Refresh sesi tertunda karena jaringan, data disinkronkan via buffer lokal.';
          _setStatus(BackendSyncStatus.offlineBuffered);
          return;
        } else {
          _lastError = 'Autentikasi JWT gagal/kadaluarsa (401 Unauthorized). Silakan login ulang.';
          _setStatus(BackendSyncStatus.offlineBuffered);
          if (tokenRefreshHandler != null) {
            unawaited(onAuthExpired?.call());
          }
          return;
        }
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        _tripId = decoded['id'] as String?;
        _lastError = null;
      } else if (response.statusCode == 401) {
        _lastError = 'Autentikasi JWT gagal/kadaluarsa (401 Unauthorized). Silakan login ulang.';
        _setStatus(BackendSyncStatus.offlineBuffered);
        if (tokenRefreshHandler != null) {
          unawaited(onAuthExpired?.call());
        }
      } else {
        _lastError = 'Start trip gagal (${response.statusCode})';
        _setStatus(BackendSyncStatus.offlineBuffered);
      }
    } catch (e) {
      _lastError = 'Backend tidak terjangkau: $e';
      _setStatus(BackendSyncStatus.offlineBuffered);
    } finally {
      _isStartingTrip = false;
    }
  }

  void _connectSocket() {
    final baseUrl = _backendBaseUrl;
    final vehicleId = _vehicleId;
    if (baseUrl == null || vehicleId == null || !_isActive) return;

    final socket = _socketFactory(
      '$baseUrl/telemetry',
      accessToken: _resolvedAccessToken,
    );
    _socket = socket;

    socket.onConnect((_) {
      if (!_isActive) return;
      _hasAttemptedSocketRefresh = false;
      socket.emit('obd:connect', {'vehicleId': vehicleId});
      if (userRoleProvider?.call()?.trim().toUpperCase() == 'ADMIN') {
        socket.emit('admin:subscribe_vehicle', {'vehicleId': vehicleId});
      }
      _lastError = null;
      _setStatus(
        _offlineBuffer.isEmpty ? BackendSyncStatus.syncedLive : BackendSyncStatus.offlineBuffered,
      );
      unawaited(_recoverTripAndFlush());
    });

    socket.on('obd:connected', (_) {
      if (!_isActive) return;
      _setStatus(
        _offlineBuffer.isEmpty ? BackendSyncStatus.syncedLive : BackendSyncStatus.offlineBuffered,
      );
    });

    socket.on('anomaly:alert', handleAnomalyAlertPayload);

    socket.on('exception', handleSocketExceptionPayload);

    socket.onConnectError(handleSocketConnectErrorPayload);

    socket.onDisconnect((_) {
      if (!_isActive) return;
      _setStatus(
        _offlineBuffer.isNotEmpty
            ? BackendSyncStatus.offlineBuffered
            : BackendSyncStatus.backendOffline,
      );
    });

    socket.connect();
  }

  @visibleForTesting
  void handleSocketExceptionPayload(dynamic data) {
    if (!_isActive) return;
    if (_isSocketUnauthorized(data)) {
      unawaited(_handleSocketUnauthorized(data));
      return;
    }
    _lastError = 'Validasi server: $data';
    onStatusChanged?.call();
  }

  @visibleForTesting
  void handleSocketConnectErrorPayload(dynamic error) {
    if (!_isActive) return;
    if (_isSocketUnauthorized(error)) {
      unawaited(_handleSocketUnauthorized(error));
      return;
    }
    _lastError = 'WebSocket gagal terhubung: $error';
    _setStatus(
      _offlineBuffer.isNotEmpty
          ? BackendSyncStatus.offlineBuffered
          : BackendSyncStatus.backendOffline,
    );
  }

  bool _isSocketUnauthorized(dynamic data) {
    if (data == null) return false;
    if (data is Map) {
      final statusCode = data['statusCode'] ?? data['status'];
      if (statusCode == 401 || statusCode?.toString() == '401') {
        return true;
      }
      final message = data['message']?.toString().toLowerCase() ?? '';
      final error = data['error']?.toString().toLowerCase() ?? '';
      return message.contains('401') ||
          message.contains('unauthorized') ||
          error.contains('unauthorized');
    }
    final text = data.toString().toLowerCase();
    return text.contains('401') || text.contains('unauthorized');
  }

  Future<void> _handleSocketUnauthorized(dynamic rawError) async {
    if (!_isActive || _isHandlingSocketAuthError) return;

    if (_hasAttemptedSocketRefresh || tokenRefreshHandler == null) {
      _haltSocketAfterAuthFailure();
      unawaited(onAuthExpired?.call());
      return;
    }

    _hasAttemptedSocketRefresh = true;
    _isHandlingSocketAuthError = true;

    // Tear down stale socket immediately so Socket.IO doesn't retry with the dead token
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;

    try {
      final outcome = await _attemptTokenRefresh();
      if (!_isActive) return;

      if (outcome == _RefreshOutcome.refreshed) {
        _connectSocket();
      } else if (outcome == _RefreshOutcome.networkError) {
        _lastError = 'WebSocket gagal menyegarkan sesi: $rawError';
        _setStatus(
          _offlineBuffer.isNotEmpty
              ? BackendSyncStatus.offlineBuffered
              : BackendSyncStatus.backendOffline,
        );
      } else {
        _haltSocketAfterAuthFailure();
        unawaited(onAuthExpired?.call());
      }
    } finally {
      _isHandlingSocketAuthError = false;
    }
  }

  void _haltSocketAfterAuthFailure() {
    _isActive = false;
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _lastError = 'Autentikasi WebSocket gagal (401 Unauthorized). Silakan login ulang.';
    _setStatus(
      _offlineBuffer.isNotEmpty
          ? BackendSyncStatus.offlineBuffered
          : BackendSyncStatus.backendOffline,
    );
  }

  @visibleForTesting
  void handleAnomalyAlertPayload(dynamic data) {
    if (!_isActive || data == null) return;
    Map<String, dynamic>? parsed;
    if (data is Map<String, dynamic>) {
      parsed = data;
    } else if (data is Map) {
      parsed = Map<String, dynamic>.from(data);
    } else if (data is String && data.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) {
          parsed = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        parsed = null;
      }
    }
    if (parsed != null) {
      onAnomalyAlert?.call(parsed);
    }
  }

  Future<void> _recoverTripAndFlush() async {
    if (_tripId == null) {
      await _tryStartTrip();
    }
    await flushOfflineBuffer();
  }

  /// Sends telemetry over WebSocket if connected, or stores in the local 500-item buffer.
  void sendTelemetry(ObdTelemetryData data) {
    final vehicleId = _vehicleId;
    if (vehicleId == null || !_isActive) return;

    final payload = data.toPayload(vehicleId: vehicleId, tripId: _tripId);
    final socket = _socket;

    if (socket != null && socket.connected) {
      if (_offlineBuffer.isNotEmpty && !_isFlushing) {
        unawaited(flushOfflineBuffer());
      }
      socket.emit('obd:telemetry', payload.toJson());
      _setStatus(
        _offlineBuffer.isEmpty ? BackendSyncStatus.syncedLive : BackendSyncStatus.offlineBuffered,
      );
    } else {
      _enqueueOffline(payload);
      _setStatus(BackendSyncStatus.offlineBuffered);
    }
  }

  void _enqueueOffline(ObdTelemetryPayload payload) {
    if (_offlineBuffer.length >= maxBufferCapacity) {
      _offlineBuffer.removeFirst();
    }
    _offlineBuffer.addLast(payload);
  }

  Future<http.Response> _postIngestBatch(
    String baseUrl,
    List<Map<String, dynamic>> serialized,
  ) {
    return _httpClient
        .post(
          Uri.parse('$baseUrl/api/v1/telemetry/ingest'),
          headers: _buildJsonHeaders(),
          body: jsonEncode({'logs': serialized}),
        )
        .timeout(httpTimeout);
  }

  /// Flushes buffered payloads in batches of up to 50 items to `/api/v1/telemetry/ingest`.
  Future<void> flushOfflineBuffer() async {
    final baseUrl = _backendBaseUrl;
    if (_isFlushing || _offlineBuffer.isEmpty || baseUrl == null) {
      return;
    }

    _isFlushing = true;
    try {
      while (_offlineBuffer.isNotEmpty) {
        final batch = _offlineBuffer.take(maxBatchSize).toList(growable: false);
        final serialized = batch
            .map((item) {
              final resolved = (item.tripId == null && _tripId != null)
                  ? ObdTelemetryPayload(
                      vehicleId: item.vehicleId,
                      tripId: _tripId,
                      recordedAt: item.recordedAt,
                      engineRpm: item.engineRpm,
                      vehicleSpeedKmh: item.vehicleSpeedKmh,
                      engineLoadPct: item.engineLoadPct,
                      coolantTempC: item.coolantTempC,
                      controlModuleVoltageV: item.controlModuleVoltageV,
                      intakeAirTempC: item.intakeAirTempC,
                      massAirFlowGps: item.massAirFlowGps,
                      ambientAirTempC: item.ambientAirTempC,
                      throttlePositionPct: item.throttlePositionPct,
                    )
                  : item;
              return resolved.toJson();
            })
            .toList(growable: false);

        var response = await _postIngestBatch(baseUrl, serialized);

        if (response.statusCode == 401) {
          final outcome = await _attemptTokenRefresh();
          if (outcome == _RefreshOutcome.refreshed) {
            response = await _postIngestBatch(baseUrl, serialized);
          } else if (outcome == _RefreshOutcome.networkError) {
            _lastError = 'Sync batch tertunda saat menyegarkan sesi';
            _setStatus(BackendSyncStatus.offlineBuffered);
            break;
          } else {
            _lastError =
                'Sesi login tidak valid (401 Unauthorized). Log disimpan di buffer lokal, silakan login ulang.';
            _setStatus(BackendSyncStatus.offlineBuffered);
            if (tokenRefreshHandler != null) {
              unawaited(onAuthExpired?.call());
            }
            break;
          }
        }

        if (response.statusCode >= 200 && response.statusCode < 300) {
          for (var i = 0; i < batch.length; i++) {
            if (_offlineBuffer.isNotEmpty) {
              _offlineBuffer.removeFirst();
            }
          }
          _lastError = null;
          onStatusChanged?.call();
        } else if (response.statusCode == 401) {
          _lastError =
              'Sesi login tidak valid (401 Unauthorized). Log disimpan di buffer lokal, silakan login ulang.';
          _setStatus(BackendSyncStatus.offlineBuffered);
          if (tokenRefreshHandler != null) {
            unawaited(onAuthExpired?.call());
          }
          break;
        } else {
          _lastError = 'Batch ingest gagal (${response.statusCode})';
          break;
        }
      }

      if (_isActive && _offlineBuffer.isEmpty && (_socket?.connected ?? false)) {
        _setStatus(BackendSyncStatus.syncedLive);
      }
    } catch (e) {
      _lastError = 'Sync batch tertunda: $e';
      if (_isActive) {
        _setStatus(BackendSyncStatus.offlineBuffered);
      }
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> stopSync() async {
    _isActive = false;
    final baseUrl = _backendBaseUrl;
    final tripId = _tripId;

    if (_offlineBuffer.isNotEmpty && baseUrl != null) {
      await flushOfflineBuffer();
    }

    if (tripId != null && baseUrl != null) {
      try {
        await _httpClient
            .patch(
              Uri.parse('$baseUrl/api/v1/telemetry/trips/$tripId/end'),
              headers: _buildJsonHeaders(),
            )
            .timeout(httpTimeout);
      } catch (_) {
        // Ignore end-trip failure when disconnecting without internet
      }
    }

    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _tripId = null;
    _hasAttemptedSocketRefresh = false;
    _isHandlingSocketAuthError = false;
    _setStatus(BackendSyncStatus.idle);
  }

  void _setStatus(BackendSyncStatus next) {
    if (_status != next) {
      _status = next;
    }
    onStatusChanged?.call();
  }

  void dispose() {
    _isActive = false;
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _httpClient.close();
  }
}
