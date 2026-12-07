import 'package:auto/core/obd/obd_pid_parser.dart';
import 'package:auto/core/obd/obd_telemetry_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ObdPidParser', () {
    test('parses standard Mode 01 PID hex responses accurately', () {
      // 010C: ((0x1A * 256) + 0xF8) / 4 = 6904 / 4 = 1726.0 RPM
      expect(ObdPidParser.parseEngineRpm('410C1AF8\r\r>'), equals(1726.0));

      // 010D: 0x46 = 70 km/h
      expect(ObdPidParser.parseVehicleSpeedKmh('410D46\r\r>'), equals(70.0));

      // 0104: (0x7F * 100) / 255 = 49.8039...%
      expect(
        ObdPidParser.parseEngineLoadPct('41047F\r\r>'),
        closeTo(49.80, 0.01),
      );

      // 0105: 0x82 (130) - 40 = 90 °C
      expect(ObdPidParser.parseCoolantTempC('410582\r\r>'), equals(90.0));

      // 0142: ((0x37 * 256) + 0x14) / 1000 = 14100 / 1000 = 14.1 V
      expect(
        ObdPidParser.parseControlModuleVoltageV('41423714\r\r>'),
        closeTo(14.1, 0.001),
      );

      // 010F: 0x4E (78) - 40 = 38 °C
      expect(ObdPidParser.parseIntakeAirTempC('410F4E\r\r>'), equals(38.0));

      // 0110: ((0x05 * 256) + 0xC8) / 100 = 1480 / 100 = 14.8 g/s
      expect(
        ObdPidParser.parseMassAirFlowGps('411005C8\r\r>'),
        closeTo(14.8, 0.01),
      );

      // 0111: (0x40 * 100) / 255 = 25.098...%
      expect(
        ObdPidParser.parseThrottlePositionPct('411140\r\r>'),
        closeTo(25.10, 0.01),
      );

      // 0146: 0x47 (71) - 40 = 31 °C
      expect(ObdPidParser.parseAmbientAirTempC('414647\r\r>'), equals(31.0));
    });

    test('handles spaces, newlines, prompts, and SEARCHING... transient text', () {
      expect(
        ObdPidParser.parseEngineRpm('SEARCHING...\r\n41 0C 0F A0 \r\n>'),
        equals(1000.0),
      );
      expect(
        ObdPidParser.parseVehicleSpeedKmh('searching...\r41 0D 3C\r\r>'),
        equals(60.0),
      );
      expect(
        ObdPidParser.parseCoolantTempC('BUS INIT: OK\r\n41 05 7D\r>'),
        equals(85.0),
      );
    });

    test('returns null safely without throwing on error or incomplete responses', () {
      const errorPayloads = [
        'NO DATA\r\r>',
        'UNABLE TO CONNECT\r\r>',
        'ERROR\r\r>',
        'STOPPED\r\r>',
        '?\r\r>',
        '',
        '410C1A', // truncated bytes
        '410CZZXX', // invalid hex
      ];

      for (final raw in errorPayloads) {
        expect(ObdPidParser.parseEngineRpm(raw), isNull);
        expect(ObdPidParser.parseVehicleSpeedKmh(raw), isNull);
        expect(ObdPidParser.parseEngineLoadPct(raw), isNull);
        expect(ObdPidParser.parseCoolantTempC(raw), isNull);
        expect(ObdPidParser.parseControlModuleVoltageV(raw), isNull);
        expect(ObdPidParser.parseIntakeAirTempC(raw), isNull);
        expect(ObdPidParser.parseMassAirFlowGps(raw), isNull);
        expect(ObdPidParser.parseThrottlePositionPct(raw), isNull);
        expect(ObdPidParser.parseAmbientAirTempC(raw), isNull);
      }
    });

    test('parses ATRV fallback voltage strings properly', () {
      expect(ObdPidParser.parseAtrvVoltageV('13.9V\r\r>'), closeTo(13.9, 0.001));
      expect(ObdPidParser.parseAtrvVoltageV(' 14.2 V \r\n>'), closeTo(14.2, 0.001));
      expect(ObdPidParser.parseAtrvVoltageV('NO DATA\r\r>'), isNull);
      expect(ObdPidParser.parseAtrvVoltageV('?\r\r>'), isNull);
    });
  });

  group('ObdTelemetryPayload JSON contract', () {
    test('serializes matching NestJS ObdPayloadDto fields and omits null fields', () {
      final recordedAt = DateTime.utc(2026, 12, 4, 6, 30, 0);
      final data = ObdTelemetryData(
        recordedAt: recordedAt,
        engineRpm: 2450,
        vehicleSpeedKmh: 65,
        engineLoadPct: 42.3529,
        coolantTempC: 89.5,
        controlModuleVoltageV: 14.1,
        intakeAirTempC: null,
        massAirFlowGps: null,
        ambientAirTempC: null,
        throttlePositionPct: 24.5,
      );

      final payload = data.toPayload(
        vehicleId: '22222222-2222-4222-8222-222222222222',
        tripId: '7b5c1a40-2d1a-4c32-9e77-1234567890ab',
      );
      final json = payload.toJson();

      expect(json, {
        'vehicleId': '22222222-2222-4222-8222-222222222222',
        'tripId': '7b5c1a40-2d1a-4c32-9e77-1234567890ab',
        'recordedAt': '2026-12-04T06:30:00.000Z',
        'engineRpm': 2450.0,
        'vehicleSpeedKmh': 65.0,
        'engineLoadPct': 42.35,
        'coolantTempC': 89.5,
        'controlModuleVoltageV': 14.1,
        'throttlePositionPct': 24.5,
      });

      expect(json.containsKey('intakeAirTempC'), isFalse);
      expect(json.containsKey('massAirFlowGps'), isFalse);
      expect(json.containsKey('ambientAirTempC'), isFalse);
    });

    test('omits tripId when null or empty', () {
      final data = ObdTelemetryData(
        recordedAt: DateTime.utc(2026, 12, 4, 6, 30, 0),
        engineRpm: 800,
      );

      final json = data
          .toPayload(vehicleId: '22222222-2222-4222-8222-222222222222')
          .toJson();

      expect(json.containsKey('tripId'), isFalse);
      expect(json['vehicleId'], equals('22222222-2222-4222-8222-222222222222'));
      expect(json['engineRpm'], equals(800.0));
    });
  });
}
