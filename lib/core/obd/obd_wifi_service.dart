import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'obd_dtc_parser.dart';
import 'obd_pid_parser.dart';
import 'obd_tcp_transport.dart';
import 'obd_telemetry_model.dart';
import 'obd_vin_parser.dart';

/// Service managing ELM327 Wi-Fi TCP connection, AT initialization, sequential command queue,
/// and 2-second PID polling loop.
class ObdWifiService {
  ObdWifiService({
    ObdTcpTransport Function(bool bindToWifi)? transportFactory,
    this.pollInterval = defaultPollInterval,
  }) : _transportFactory = transportFactory ?? _defaultTransportFactory;

  static const int maxRawLogLines = 50;
  static const Duration defaultPollInterval = Duration(milliseconds: 2000);
  static const Duration commandTimeout = Duration(milliseconds: 2000);

  final Duration pollInterval;

  static ObdTcpTransport _defaultTransportFactory(bool bindToWifi) {
    return (bindToWifi && Platform.isAndroid)
        ? AndroidWifiBoundTransport()
        : DartSocketTransport();
  }

  final ObdTcpTransport Function(bool bindToWifi) _transportFactory;

  final StreamController<ObdTelemetryData> _telemetryController =
      StreamController<ObdTelemetryData>.broadcast();
  final StreamController<List<ObdRawLogEntry>> _rawLogsController =
      StreamController<List<ObdRawLogEntry>>.broadcast();
  final StreamController<Object> _errorController = StreamController<Object>.broadcast();

  final ListQueue<ObdRawLogEntry> _rawLogs = ListQueue<ObdRawLogEntry>(maxRawLogLines);
  final Map<String, int> _consecutiveMisses = {};
  final Set<String> _unsupportedPids = {};

  ObdTcpTransport? _transport;
  Future<void> _commandLock = Future<void>.value();
  bool _isPolling = false;
  bool _isScanPaused = false;
  bool _disposed = false;

  Stream<ObdTelemetryData> get telemetryStream => _telemetryController.stream;
  Stream<List<ObdRawLogEntry>> get rawLogsStream => _rawLogsController.stream;
  Stream<Object> get errorStream => _errorController.stream;
  List<ObdRawLogEntry> get rawLogs => List.unmodifiable(_rawLogs);
  bool get isConnected => _transport?.isConnected ?? false;

  /// Connects to the ELM327 Wi-Fi adapter, executes AT initialization, and begins 2s polling.
  Future<void> connectAndStartPolling({
    required String host,
    required int port,
    required bool bindToWifi,
    String protocolCommand = 'ATSP0',
  }) async {
    await disconnect();

    _consecutiveMisses.clear();
    _unsupportedPids.clear();

    final transport = _transportFactory(bindToWifi);
    _transport = transport;

    try {
      await transport.connect(host, port, timeout: const Duration(seconds: 5));
      await _initializeElm327(protocolCommand: protocolCommand);
      _startPollingLoop();
    } catch (e) {
      await disconnect();
      rethrow;
    }
  }

  Future<void> _initializeElm327({required String protocolCommand}) async {
    final atzResponse = await sendRawCommand('ATZ');
    if (atzResponse.trim().isEmpty) {
      throw ObdTransportException('Adapter ELM327 tidak merespons ATZ', code: 'INIT_FAILED');
    }

    await Future<void>.delayed(const Duration(milliseconds: 800));
    await sendRawCommand('ATE0');
    await sendRawCommand('ATL0');
    await sendRawCommand('ATS0');
    await sendRawCommand(protocolCommand);
  }

  /// Sends a single command guarded by a sequential lock (half-duplex ELM327 protocol).
  Future<String> sendRawCommand(
    String command, {
    Duration timeout = commandTimeout,
  }) {
    final completer = Completer<String>();

    _commandLock = _commandLock.then((_) async {
      final transport = _transport;
      if (transport == null || !transport.isConnected) {
        completer.completeError(
          ObdTransportException('Adapter OBD-II belum terhubung', code: 'NOT_CONNECTED'),
        );
        return;
      }

      try {
        final response = await transport.sendCommand(command, timeout: timeout);
        _appendRawLog(command, response);
        completer.complete(response);
      } catch (e) {
        _appendRawLog(command, 'ERR: $e');
        completer.completeError(e);
      }
    });

    return completer.future;
  }

  /// Pauses PID polling cleanly, queries OBD-II Mode `03` DTCs via the sequential
  /// command lock, and resumes polling automatically afterwards.
  Future<List<String>> scanDtcs() async {
    final transport = _transport;
    if (transport == null || !transport.isConnected) {
      throw ObdTransportException('Adapter OBD-II belum terhubung', code: 'NOT_CONNECTED');
    }

    _isScanPaused = true;
    try {
      final raw = await sendRawCommand('03', timeout: const Duration(seconds: 4));
      final upper = raw.toUpperCase();
      if (!upper.contains('NO DATA') &&
          (upper.contains('UNABLE TO CONNECT') ||
              upper.contains('ERROR') ||
              upper.contains('?'))) {
        throw ObdTransportException(
          'ECU gagal membalas perintah Mode 03: ${raw.trim()}',
          code: 'DTC_READ_FAILED',
        );
      }
      return ObdDtcParser.parseMode03Response(raw);
    } finally {
      _isScanPaused = false;
    }
  }

  /// Pauses PID polling briefly and issues OBD-II Mode `04` (Clear DTCs).
  Future<bool> clearDtcs() async {
    final transport = _transport;
    if (transport == null || !transport.isConnected) {
      throw ObdTransportException('Adapter OBD-II belum terhubung', code: 'NOT_CONNECTED');
    }

    _isScanPaused = true;
    try {
      final raw = await sendRawCommand('04', timeout: const Duration(seconds: 4));
      final cleaned = ObdPidParser.cleanHexResponse(raw);
      return cleaned.contains('44') || cleaned.contains('OK');
    } finally {
      _isScanPaused = false;
    }
  }

  /// Pauses PID polling briefly and reads the vehicle VIN via OBD-II Mode `09 02`.
  /// Returns `null` safely if disconnected, unsupported (`NO DATA`), or unparseable,
  /// without interrupting active polling or dropping the connection.
  Future<String?> readVin() async {
    final transport = _transport;
    if (transport == null || !transport.isConnected) {
      return null;
    }

    _isScanPaused = true;
    try {
      final raw = await sendRawCommand('0902', timeout: const Duration(seconds: 4));
      return ObdVinParser.parseMode0902Response(raw);
    } catch (_) {
      return null;
    } finally {
      _isScanPaused = false;
    }
  }

  void _startPollingLoop() {
    if (_isPolling || _disposed) return;
    _isPolling = true;
    unawaited(_pollForever());
  }

  Future<void> _pollForever() async {
    while (_isPolling && !_disposed && (_transport?.isConnected ?? false)) {
      if (_isScanPaused) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        continue;
      }

      final startedAt = DateTime.now();

      try {
        final data = await _pollSingleCycle();
        if (data != null && !_disposed && !_telemetryController.isClosed) {
          _telemetryController.add(data);
        }
      } catch (e) {
        if (!_isPolling || _disposed) break;
        if (!_errorController.isClosed) {
          _errorController.add(e);
        }
        // Stop polling immediately if the TCP connection dropped
        if (e is ObdTransportException &&
            (e.code == 'DISCONNECTED' || e.code == 'NOT_CONNECTED' || e.code == 'IO_ERROR')) {
          break;
        }
      }

      if (!_isPolling || _disposed) break;

      final elapsed = DateTime.now().difference(startedAt);
      final remaining = pollInterval - elapsed;
      if (remaining > const Duration(milliseconds: 50)) {
        await Future<void>.delayed(remaining);
      }
    }
    _isPolling = false;
  }

  Future<ObdTelemetryData?> _pollSingleCycle() async {
    if (_isScanPaused) return null;

    // Core 5 PIDs
    final rpm = ObdPidParser.parseEngineRpm(await _queryPidSafe('010C'));
    if (_isScanPaused) return null;
    final speed = ObdPidParser.parseVehicleSpeedKmh(await _queryPidSafe('010D'));
    if (_isScanPaused) return null;
    final load = ObdPidParser.parseEngineLoadPct(await _queryPidSafe('0104'));
    final coolant = ObdPidParser.parseCoolantTempC(await _queryPidSafe('0105'));

    double? voltage;
    if (!_unsupportedPids.contains('0142')) {
      voltage = ObdPidParser.parseControlModuleVoltageV(await _queryPidSafe('0142'));
      _trackSupport('0142', voltage != null);
    }
    voltage ??= ObdPidParser.parseAtrvVoltageV(await _queryPidSafe('ATRV'));

    if (_isScanPaused) {
      return ObdTelemetryData(
        recordedAt: DateTime.now().toUtc(),
        engineRpm: rpm,
        vehicleSpeedKmh: speed,
        engineLoadPct: load,
        coolantTempC: coolant,
        controlModuleVoltageV: voltage,
      );
    }

    // Optional PIDs (auto-disabled after 3 consecutive NO DATA responses)
    final intake = await _queryOptionalPid('010F', ObdPidParser.parseIntakeAirTempC);
    final maf = await _queryOptionalPid('0110', ObdPidParser.parseMassAirFlowGps);
    final throttle = await _queryOptionalPid('0111', ObdPidParser.parseThrottlePositionPct);
    final ambient = await _queryOptionalPid('0146', ObdPidParser.parseAmbientAirTempC);

    return ObdTelemetryData(
      recordedAt: DateTime.now().toUtc(),
      engineRpm: rpm,
      vehicleSpeedKmh: speed,
      engineLoadPct: load,
      coolantTempC: coolant,
      controlModuleVoltageV: voltage,
      intakeAirTempC: intake,
      massAirFlowGps: maf,
      throttlePositionPct: throttle,
      ambientAirTempC: ambient,
    );
  }

  Future<String> _queryPidSafe(String command) async {
    try {
      return await sendRawCommand(command);
    } on ObdTransportException catch (e) {
      if (e.code == 'TIMEOUT') {
        return '';
      }
      rethrow;
    }
  }

  Future<double?> _queryOptionalPid(
    String pid,
    double? Function(String raw) parser,
  ) async {
    if (_unsupportedPids.contains(pid)) {
      return null;
    }

    final raw = await _queryPidSafe(pid);
    final parsed = parser(raw);
    _trackSupport(pid, parsed != null);
    return parsed;
  }

  void _trackSupport(String pid, bool succeeded) {
    if (succeeded) {
      _consecutiveMisses[pid] = 0;
      return;
    }
    final misses = (_consecutiveMisses[pid] ?? 0) + 1;
    _consecutiveMisses[pid] = misses;
    if (misses >= 3) {
      _unsupportedPids.add(pid);
    }
  }

  void _appendRawLog(String command, String response) {
    if (_rawLogs.length >= maxRawLogLines) {
      _rawLogs.removeFirst();
    }
    _rawLogs.addLast(
      ObdRawLogEntry(
        timestamp: DateTime.now(),
        command: command,
        response: response,
      ),
    );

    if (!_disposed && !_rawLogsController.isClosed) {
      _rawLogsController.add(rawLogs);
    }
  }

  Future<void> disconnect() async {
    _isPolling = false;
    final transport = _transport;
    _transport = null;
    if (transport != null) {
      await transport.disconnect();
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _telemetryController.close();
    await _rawLogsController.close();
    await _errorController.close();
  }
}
