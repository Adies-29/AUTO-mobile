import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ObdConnectionSettings {
  const ObdConnectionSettings({
    this.obdIp = defaultObdIp,
    this.obdPort = defaultObdPort,
    this.backendBaseUrl = defaultBackendBaseUrl,
    this.vehicleId = defaultVehicleId,
    this.bindWifiSocket = true,
    this.protocol = defaultProtocol,
  });

  factory ObdConnectionSettings.defaults() {
    return ObdConnectionSettings(backendBaseUrl: platformDefaultBackendBaseUrl);
  }

  static const String defaultObdIp = '192.168.0.10';
  static const int defaultObdPort = 35000;
  static const String defaultBackendBaseUrl = 'http://10.0.2.2:3000';
  static const String defaultVehicleId = '22222222-2222-4222-8222-222222222222';
  static const String defaultProtocol = 'Auto';

  static String get platformDefaultBackendBaseUrl {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return defaultBackendBaseUrl;
    }
    return 'http://localhost:3000';
  }

  static const String _keyObdIp = 'obd_wifi_ip';
  static const String _keyObdPort = 'obd_wifi_port';
  static const String _keyBackendUrl = 'obd_backend_base_url';
  static const String _keyVehicleId = 'obd_vehicle_id';
  static const String _keyBindWifi = 'obd_bind_wifi_socket';
  static const String _keyProtocol = 'obd_protocol';

  final String obdIp;
  final int obdPort;
  final String backendBaseUrl;
  final String vehicleId;
  final bool bindWifiSocket;
  final String protocol;

  String get normalizedBackendUrl => backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  String get protocolCommand {
    switch (protocol) {
      case 'SAE - 34665TRWE K52':
        return 'ATSP1';
      case 'SAE - 34665TRWE T7':
        return 'ATSP2';
      case 'SAE - 34665TRWE PKA':
        return 'ATSP3';
      case 'ISO - BGCR 03CZK 55':
        return 'ATSP4';
      case 'ISO - BGCR 000765 BZZW':
        return 'ATSP5';
      default:
        return 'ATSP0';
    }
  }

  ObdConnectionSettings copyWith({
    String? obdIp,
    int? obdPort,
    String? backendBaseUrl,
    String? vehicleId,
    bool? bindWifiSocket,
    String? protocol,
  }) {
    return ObdConnectionSettings(
      obdIp: obdIp ?? this.obdIp,
      obdPort: obdPort ?? this.obdPort,
      backendBaseUrl: backendBaseUrl ?? this.backendBaseUrl,
      vehicleId: vehicleId ?? this.vehicleId,
      bindWifiSocket: bindWifiSocket ?? this.bindWifiSocket,
      protocol: protocol ?? this.protocol,
    );
  }

  static Future<ObdConnectionSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return ObdConnectionSettings(
        obdIp: prefs.getString(_keyObdIp) ?? defaultObdIp,
        obdPort: prefs.getInt(_keyObdPort) ?? defaultObdPort,
        backendBaseUrl: prefs.getString(_keyBackendUrl) ?? platformDefaultBackendBaseUrl,
        vehicleId: prefs.getString(_keyVehicleId) ?? defaultVehicleId,
        bindWifiSocket: prefs.getBool(_keyBindWifi) ?? true,
        protocol: prefs.getString(_keyProtocol) ?? defaultProtocol,
      );
    } catch (_) {
      return ObdConnectionSettings.defaults();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_keyObdIp, obdIp.trim()),
      prefs.setInt(_keyObdPort, obdPort),
      prefs.setString(_keyBackendUrl, normalizedBackendUrl),
      prefs.setString(_keyVehicleId, vehicleId.trim()),
      prefs.setBool(_keyBindWifi, bindWifiSocket),
      prefs.setString(_keyProtocol, protocol),
    ]);
  }
}
