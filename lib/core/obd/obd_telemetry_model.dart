/// Snapshot of live sensor readings parsed from the ELM327 adapter.
class ObdTelemetryData {
  const ObdTelemetryData({
    required this.recordedAt,
    this.engineRpm,
    this.vehicleSpeedKmh,
    this.engineLoadPct,
    this.coolantTempC,
    this.controlModuleVoltageV,
    this.intakeAirTempC,
    this.massAirFlowGps,
    this.ambientAirTempC,
    this.throttlePositionPct,
  });

  final DateTime recordedAt;
  final double? engineRpm;
  final double? vehicleSpeedKmh;
  final double? engineLoadPct;
  final double? coolantTempC;
  final double? controlModuleVoltageV;
  final double? intakeAirTempC;
  final double? massAirFlowGps;
  final double? ambientAirTempC;
  final double? throttlePositionPct;

  bool get hasAnySensorValue =>
      engineRpm != null ||
      vehicleSpeedKmh != null ||
      engineLoadPct != null ||
      coolantTempC != null ||
      controlModuleVoltageV != null ||
      intakeAirTempC != null ||
      massAirFlowGps != null ||
      ambientAirTempC != null ||
      throttlePositionPct != null;

  ObdTelemetryPayload toPayload({
    required String vehicleId,
    String? tripId,
  }) {
    return ObdTelemetryPayload(
      vehicleId: vehicleId,
      tripId: tripId,
      recordedAt: recordedAt.toUtc().toIso8601String(),
      engineRpm: engineRpm,
      vehicleSpeedKmh: vehicleSpeedKmh,
      engineLoadPct: engineLoadPct,
      coolantTempC: coolantTempC,
      controlModuleVoltageV: controlModuleVoltageV,
      intakeAirTempC: intakeAirTempC,
      massAirFlowGps: massAirFlowGps,
      ambientAirTempC: ambientAirTempC,
      throttlePositionPct: throttlePositionPct,
    );
  }
}

/// JSON payload matching NestJS backend `ObdPayloadDto` contract.
class ObdTelemetryPayload {
  const ObdTelemetryPayload({
    required this.vehicleId,
    this.tripId,
    required this.recordedAt,
    this.engineRpm,
    this.vehicleSpeedKmh,
    this.engineLoadPct,
    this.coolantTempC,
    this.controlModuleVoltageV,
    this.intakeAirTempC,
    this.massAirFlowGps,
    this.ambientAirTempC,
    this.throttlePositionPct,
  });

  final String vehicleId;
  final String? tripId;
  final String recordedAt;
  final double? engineRpm;
  final double? vehicleSpeedKmh;
  final double? engineLoadPct;
  final double? coolantTempC;
  final double? controlModuleVoltageV;
  final double? intakeAirTempC;
  final double? massAirFlowGps;
  final double? ambientAirTempC;
  final double? throttlePositionPct;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'vehicleId': vehicleId,
      'recordedAt': recordedAt,
    };

    if (tripId != null && tripId!.isNotEmpty) {
      map['tripId'] = tripId;
    }
    if (engineRpm != null) map['engineRpm'] = _round(engineRpm!);
    if (vehicleSpeedKmh != null) map['vehicleSpeedKmh'] = _round(vehicleSpeedKmh!);
    if (engineLoadPct != null) map['engineLoadPct'] = _round(engineLoadPct!);
    if (coolantTempC != null) map['coolantTempC'] = _round(coolantTempC!);
    if (controlModuleVoltageV != null) {
      map['controlModuleVoltageV'] = _round(controlModuleVoltageV!);
    }
    if (intakeAirTempC != null) map['intakeAirTempC'] = _round(intakeAirTempC!);
    if (massAirFlowGps != null) map['massAirFlowGps'] = _round(massAirFlowGps!);
    if (ambientAirTempC != null) map['ambientAirTempC'] = _round(ambientAirTempC!);
    if (throttlePositionPct != null) {
      map['throttlePositionPct'] = _round(throttlePositionPct!);
    }

    return map;
  }

  static double _round(double value) => (value * 100).roundToDouble() / 100;
}

class ObdRawLogEntry {
  const ObdRawLogEntry({
    required this.timestamp,
    required this.command,
    required this.response,
  });

  final DateTime timestamp;
  final String command;
  final String response;

  String get formatted {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    final cleanResp = response
        .replaceAll('\r', r'\r')
        .replaceAll('\n', r'\n')
        .trim();
    return '[$hh:$mm:$ss] > $command  |  $cleanResp';
  }
}
