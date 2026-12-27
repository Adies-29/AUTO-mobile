import 'package:auto/core/obd/obd_tcp_transport.dart';
import 'package:auto/core/obd/obd_wifi_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeElm327Transport implements ObdTcpTransport {
  final List<String> sentCommands = [];
  bool _connected = false;
  bool partialMode = false;
  bool vinUnsupported = false;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    _connected = true;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  @override
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(milliseconds: 2000),
  }) async {
    final cmd = command.trim().toUpperCase();
    sentCommands.add(cmd);

    if (cmd == 'ATZ') return 'ELM327 v1.5\r\r>';
    if (cmd == 'ATE0' || cmd == 'ATL0' || cmd == 'ATS0' || cmd == 'ATSP0') {
      return 'OK\r\r>';
    }
    if (cmd == 'ATRV') return '13.8V\r\r>';
    if (partialMode && (cmd == '0142' || cmd == '0146' || cmd == '010F' || cmd == '0110' || cmd == '0111')) {
      return 'NO DATA\r\r>';
    }

    switch (cmd) {
      case '010C':
        return '410C1AF8\r\r>';
      case '010D':
        return '410D32\r\r>';
      case '0104':
        return '410464\r\r>';
      case '0105':
        return '410580\r\r>';
      case '0142':
        return '41423714\r\r>';
      case '03':
        return '430203000562\r\r>';
      case '04':
        return '44\r\r>';
      case '0902':
        if (vinUnsupported) return 'NO DATA\r\r>';
        return '014\r0: 49 02 01 4D 48 4B\r1: 41 34 44 41 32 4A 30\r2: 30 30 30 30 30 30 31\r\r>';
      default:
        return 'NO DATA\r\r>';
    }
  }
}

void main() {
  test('ObdWifiService runs AT init sequence, falls back to ATRV, and skips unsupported PIDs after 3 misses', () async {
    final transport = _FakeElm327Transport()..partialMode = true;
    final service = ObdWifiService(
      transportFactory: (_) => transport,
      pollInterval: const Duration(milliseconds: 60),
    );

    final emissions = [];
    final sub = service.telemetryStream.listen(emissions.add);

    await service.connectAndStartPolling(
      host: '192.168.0.10',
      port: 35000,
      bindToWifi: false,
    );

    // Wait for at least 5 cycles (~300ms with 60ms pollInterval)
    await Future<void>.delayed(const Duration(milliseconds: 350));

    expect(transport.sentCommands.take(5).toList(), ['ATZ', 'ATE0', 'ATL0', 'ATS0', 'ATSP0']);
    expect(emissions.length, greaterThanOrEqualTo(4));
    expect(emissions.first.engineRpm, equals(1726.0));
    expect(emissions.first.controlModuleVoltageV, closeTo(13.8, 0.01));

    // Optional PIDs (e.g. 010F, 0146) and 0142 should only be queried 3 times, then skipped
    expect(transport.sentCommands.where((c) => c == '0146').length, equals(3));
    expect(transport.sentCommands.where((c) => c == '010F').length, equals(3));
    expect(transport.sentCommands.where((c) => c == '0142').length, equals(3));

    await sub.cancel();
    await service.dispose();
  });

  test('ObdWifiService caps rawLogs at 50 entries', () async {
    final transport = _FakeElm327Transport();
    final service = ObdWifiService(transportFactory: (_) => transport);

    await service.connectAndStartPolling(
      host: '192.168.0.10',
      port: 35000,
      bindToWifi: false,
    );

    for (var i = 0; i < 60; i++) {
      await service.sendRawCommand('010C');
    }

    expect(service.rawLogs.length, equals(ObdWifiService.maxRawLogLines));
    await service.dispose();
  });

  test('ObdWifiService.scanDtcs pauses polling cleanly and parses Mode 03 + clearDtcs Mode 04', () async {
    final transport = _FakeElm327Transport();
    final service = ObdWifiService(
      transportFactory: (_) => transport,
      pollInterval: const Duration(milliseconds: 50),
    );

    await service.connectAndStartPolling(
      host: '192.168.0.10',
      port: 35000,
      bindToWifi: false,
    );

    final dtcs = await service.scanDtcs();
    final cleared = await service.clearDtcs();

    expect(dtcs, equals(['P0300', 'P0562']));
    expect(cleared, isTrue);
    expect(transport.sentCommands, containsAll(['03', '04']));

    await service.dispose();
  });

  test('ObdWifiService.readVin pauses polling cleanly, decodes Mode 09 02, and resumes polling even on NO DATA', () async {
    final transport = _FakeElm327Transport();
    final service = ObdWifiService(
      transportFactory: (_) => transport,
      pollInterval: const Duration(milliseconds: 50),
    );

    expect(await service.readVin(), isNull); // Disconnected returns null safely

    await service.connectAndStartPolling(
      host: '192.168.0.10',
      port: 35000,
      bindToWifi: false,
    );

    final vin = await service.readVin();
    expect(vin, equals('MHKA4DA2J00000001'));
    expect(transport.sentCommands, contains('0902'));

    // NO DATA still preserves connection and returns null
    transport.vinUnsupported = true;
    final missingVin = await service.readVin();
    expect(missingVin, isNull);
    expect(transport.isConnected, isTrue);

    await service.dispose();
  });
}
