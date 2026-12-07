/// Pure Dart parser for ELM327 AT and OBD-II Mode 01 responses.
class ObdPidParser {
  const ObdPidParser._();

  static final RegExp _transientTokens = RegExp(
    r'SEARCHING\.{0,3}|BUS\s*INIT:?(\s*OK)?|\s+|[\r\n>]',
    caseSensitive: false,
  );

  static bool isErrorResponse(String raw) {
    final upper = raw.toUpperCase();
    return upper.contains('NO DATA') ||
        upper.contains('UNABLE TO CONNECT') ||
        upper.contains('ERROR') ||
        upper.contains('STOPPED') ||
        upper.contains('?');
  }

  /// Cleans ELM327 formatting artifacts (`\r`, `\n`, `>`, spaces, `SEARCHING...`).
  static String cleanHexResponse(String raw) {
    return raw.replaceAll(_transientTokens, '').toUpperCase();
  }

  /// Extracts [expectedBytes] bytes following a `41{PID}` Mode 01 response header.
  static List<int>? extractMode01Bytes(
    String raw,
    String commandPid, {
    required int expectedBytes,
  }) {
    if (raw.trim().isEmpty || isErrorResponse(raw)) {
      return null;
    }

    final cleaned = cleanHexResponse(raw);
    final pidSuffix = commandPid.trim().toUpperCase().replaceFirst('01', '');
    final expectedHeader = '41$pidSuffix';
    final headerIndex = cleaned.indexOf(expectedHeader);
    if (headerIndex == -1) {
      return null;
    }

    final dataStart = headerIndex + expectedHeader.length;
    final requiredChars = expectedBytes * 2;
    if (cleaned.length < dataStart + requiredChars) {
      return null;
    }

    final bytes = <int>[];
    for (var i = 0; i < expectedBytes; i++) {
      final start = dataStart + (i * 2);
      final hexByte = cleaned.substring(start, start + 2);
      final parsed = int.tryParse(hexByte, radix: 16);
      if (parsed == null) {
        return null;
      }
      bytes.add(parsed);
    }

    return bytes;
  }

  /// PID 010C: Engine RPM = ((A * 256) + B) / 4.0
  static double? parseEngineRpm(String raw) {
    final bytes = extractMode01Bytes(raw, '010C', expectedBytes: 2);
    if (bytes == null) return null;
    return ((bytes[0] * 256) + bytes[1]) / 4.0;
  }

  /// PID 010D: Vehicle Speed (km/h) = A
  static double? parseVehicleSpeedKmh(String raw) {
    final bytes = extractMode01Bytes(raw, '010D', expectedBytes: 1);
    if (bytes == null) return null;
    return bytes[0].toDouble();
  }

  /// PID 0104: Calculated Engine Load (%) = (A * 100.0) / 255.0
  static double? parseEngineLoadPct(String raw) {
    final bytes = extractMode01Bytes(raw, '0104', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] * 100.0) / 255.0;
  }

  /// PID 0105: Engine Coolant Temperature (°C) = A - 40
  static double? parseCoolantTempC(String raw) {
    final bytes = extractMode01Bytes(raw, '0105', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] - 40).toDouble();
  }

  /// PID 0142: Control Module Voltage (V) = ((A * 256) + B) / 1000.0
  static double? parseControlModuleVoltageV(String raw) {
    final bytes = extractMode01Bytes(raw, '0142', expectedBytes: 2);
    if (bytes == null) return null;
    return ((bytes[0] * 256) + bytes[1]) / 1000.0;
  }

  /// Fallback AT command `ATRV`: parses voltage float from strings like `13.9V\r\r>`.
  static double? parseAtrvVoltageV(String raw) {
    if (raw.trim().isEmpty || isErrorResponse(raw)) {
      return null;
    }

    final cleaned = raw
        .replaceAll(RegExp(r'SEARCHING\.{0,3}', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\r\n>]'), ' ')
        .trim();

    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(cleaned);
    if (match == null) return null;
    return double.tryParse(match.group(1)!);
  }

  /// PID 010F: Intake Air Temperature (°C) = A - 40
  static double? parseIntakeAirTempC(String raw) {
    final bytes = extractMode01Bytes(raw, '010F', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] - 40).toDouble();
  }

  /// PID 0110: Mass Air Flow Rate (g/s) = ((A * 256) + B) / 100.0
  static double? parseMassAirFlowGps(String raw) {
    final bytes = extractMode01Bytes(raw, '0110', expectedBytes: 2);
    if (bytes == null) return null;
    return ((bytes[0] * 256) + bytes[1]) / 100.0;
  }

  /// PID 0111: Throttle Position (%) = (A * 100.0) / 255.0
  static double? parseThrottlePositionPct(String raw) {
    final bytes = extractMode01Bytes(raw, '0111', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] * 100.0) / 255.0;
  }

  /// PID 0146: Ambient Air Temperature (°C) = A - 40
  static double? parseAmbientAirTempC(String raw) {
    final bytes = extractMode01Bytes(raw, '0146', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] - 40).toDouble();
  }
}
