import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/providers/car_status_provider.dart';
import 'auri_controller.dart';

enum KondisiMobil { belumTerhubung, sehat, medium, kritis }

/// Menyimpan kondisi mobil dan membuat AURI bereaksi SEKALI saat berubah.
/// Buat satu saja, berdampingan dengan AuriController.
class AuriKondisi extends ChangeNotifier {
  AuriKondisi(this.auri);

  final AuriController auri;
  CarStatusProvider? _carStatus;
  KondisiMobil _nilai = KondisiMobil.belumTerhubung;
  Timer? _lanjutan;

  KondisiMobil get nilai => _nilai;

  void attach(CarStatusProvider carStatus) {
    if (_carStatus != null) {
      throw StateError('AURI condition is already attached to car status.');
    }
    _carStatus = carStatus;
    carStatus.addListener(_onCarStatusChanged);
    _onCarStatusChanged();
  }

  void _onCarStatusChanged() {
    final carStatus = _carStatus;
    if (carStatus != null) perbarui(kondisiDari(carStatus));
  }

  void perbarui(KondisiMobil baru) {
    if (baru == _nilai) return; // tidak diulang untuk kondisi yang sama
    _nilai = baru;
    _lanjutan?.cancel();

    switch (baru) {
      case KondisiMobil.sehat:
        auri.show(AuriState.happy, const Duration(seconds: 3));
      case KondisiMobil.medium:
        auri.show(AuriState.confused, const Duration(seconds: 3));
      case KondisiMobil.kritis:
        // mata merah dulu, lalu melambai memanggil
        auri.show(AuriState.error, const Duration(seconds: 3));
        _lanjutan = Timer(const Duration(seconds: 3), () {
          auri.show(AuriState.reacting, const Duration(seconds: 3));
        });
      case KondisiMobil.belumTerhubung:
        break;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _carStatus?.removeListener(_onCarStatusChanged);
    _lanjutan?.cancel();
    super.dispose();
  }
}

KondisiMobil kondisiDari(CarStatusProvider s) {
  if (!s.isConnected) return KondisiMobil.belumTerhubung;

  final status = s.healthStatus?.trim().toUpperCase();
  final severity = s.alertSeverity?.trim().toUpperCase();
  if (status == 'CRITICAL' || severity == 'HIGH' || severity == 'CRITICAL') {
    return KondisiMobil.kritis;
  }
  if (status == 'WARNING' || severity == 'MEDIUM') {
    return KondisiMobil.medium;
  }

  return switch (status) {
    'NORMAL' => KondisiMobil.sehat,
    _ => KondisiMobil.belumTerhubung,
  };
}
