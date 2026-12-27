// Mesin rekomendasi jadwal servis. Dart murni (tanpa Flutter), jadi mudah
// diuji dengan unit test.
//
// Prinsip:
//   interval servis = batas maksimum x faktor gaya berkendara
//   - Gaya kalem   -> faktor mendekati 1.0 (interval panjang, tapi TIDAK
//     pernah melewati batas maksimum).
//   - Gaya agresif -> faktor turun sampai `minFactor` (interval dipersingkat).
//   Servis jatuh tempo pada salah satu yang tiba lebih dulu: waktu atau jarak.
//
// Masukan `DrivingProfile` HARUS datang dari model/ agregasi perjalananmu.
// File ini tidak membuat skor agresi sendiri; ia hanya memakainya.

import 'dart:math' as math;

// ---------------------------------------------------------------------------
// Konfigurasi
// ---------------------------------------------------------------------------

class ServiceIntervalConfig {
  const ServiceIntervalConfig({
    required this.maxKm,
    required this.maxMonths,
    this.minFactor = 0.5,
  });

  /// Batas jarak maksimum: servis wajib saat tercapai (mis. 5000 km).
  final int maxKm;

  /// Batas waktu maksimum: servis wajib saat tercapai (mis. 2 bulan).
  final int maxMonths;

  /// Faktor terendah. 0.5 = pengendara paling agresif tetap dapat setengah
  /// dari batas maksimum, tidak lebih pendek lagi.
  final double minFactor;
}

// ---------------------------------------------------------------------------
// Profil berkendara
// ---------------------------------------------------------------------------

enum DrivingStyle { calm, normal, aggressive }

extension DrivingStyleLabel on DrivingStyle {
  String get label => switch (this) {
    DrivingStyle.calm => 'Kalem',
    DrivingStyle.normal => 'Normal',
    DrivingStyle.aggressive => 'Agresif',
  };
}

class DrivingProfile {
  const DrivingProfile({
    required this.aggression,
    required this.analyzedKm,
    required this.tripCount,
    this.hardEventsPer100Km,
    this.shortTripRatio,
    this.avgDailyKm,
  });

  /// 0.0 (sangat kalem) sampai 1.0 (sangat agresif), dari model ML.
  final double aggression;

  /// Total jarak yang sudah dianalisis.
  final double analyzedKm;
  final int tripCount;

  /// Pengereman / akselerasi mendadak per 100 km (opsional).
  final double? hardEventsPer100Km;

  /// Porsi perjalanan pendek, 0.0 - 1.0 (opsional).
  final double? shortTripRatio;

  /// Rata-rata jarak harian, dipakai memproyeksikan kapan batas jarak tercapai.
  final double? avgDailyKm;

  static const double minKmForAnalysis = 100;
  static const int minTrips = 5;

  /// Data dianggap cukup bila jarak dan jumlah perjalanan memadai.
  bool get isReliable =>
      analyzedKm >= minKmForAnalysis && tripCount >= minTrips;

  /// 0.0 - 1.0, seberapa dekat menuju data yang cukup.
  double get analysisProgress => math
      .min(analyzedKm / minKmForAnalysis, tripCount / minTrips)
      .clamp(0.0, 1.0)
      .toDouble();

  DrivingStyle get style => aggression < 0.33
      ? DrivingStyle.calm
      : aggression < 0.66
      ? DrivingStyle.normal
      : DrivingStyle.aggressive;
}

// ---------------------------------------------------------------------------
// Hasil
// ---------------------------------------------------------------------------

enum ServiceUrgency { onTrack, soon, overdue }

enum DueTrigger { time, distance }

class ServiceRecommendation {
  const ServiceRecommendation({
    required this.factor,
    required this.intervalKm,
    required this.intervalDays,
    required this.dueDate,
    required this.dueOdometerKm,
    required this.daysLeft,
    required this.kmLeft,
    required this.elapsedDays,
    required this.kmUsed,
    required this.timeProgress,
    required this.kmProgress,
    required this.progress,
    required this.urgency,
    required this.trigger,
    required this.reasons,
    required this.usedProfile,
    required this.style,
  });

  final double factor;
  final int intervalKm;
  final int intervalDays;
  final DateTime dueDate;
  final double? dueOdometerKm;
  final int daysLeft;
  final double? kmLeft;
  final int elapsedDays;
  final double? kmUsed;
  final double timeProgress;
  final double? kmProgress;

  /// Yang terbesar antara progres waktu dan jarak.
  final double progress;
  final ServiceUrgency urgency;
  final DueTrigger trigger;
  final List<String> reasons;

  /// true bila gaya berkendara dipakai (data cukup).
  final bool usedProfile;
  final DrivingStyle? style;
}

// ---------------------------------------------------------------------------
// Pembuat rekomendasi
// ---------------------------------------------------------------------------

class ServiceRecommender {
  const ServiceRecommender._();

  static ServiceRecommendation recommend({
    required ServiceIntervalConfig config,
    required DateTime baselineDate,
    double? baselineOdometerKm,
    double? currentOdometerKm,
    DrivingProfile? profile,
    DateTime? now,
  }) {
    final today = _day(now ?? DateTime.now());
    final base = _day(baselineDate);
    final reliable = profile?.isReliable ?? false;

    // Faktor gaya berkendara. Tanpa data cukup, pakai interval standar
    // (= batas maksimum) dan sampaikan itu apa adanya di UI.
    var factor = 1.0;
    if (reliable) {
      final aggr = profile!.aggression.clamp(0.0, 1.0).toDouble();
      final shortRatio = (profile.shortTripRatio ?? 0).clamp(0.0, 1.0);
      factor = (1.0 - 0.45 * aggr - 0.15 * shortRatio)
          .clamp(config.minFactor, 1.0)
          .toDouble();
    }

    final intervalKm = math.max(
      500,
      ((config.maxKm * factor) / 100).round() * 100,
    );
    final intervalDays = math.max(
      14,
      (config.maxMonths * 30.4 * factor).round(),
    );

    // Waktu.
    final dueByDate = base.add(Duration(days: intervalDays));
    final elapsedDays = math.max(0, today.difference(base).inDays);
    final timeProgress = elapsedDays / intervalDays;

    // Jarak (hanya bila odometer tersedia).
    double? kmUsed, kmLeft, kmProgress, dueOdo;
    if (baselineOdometerKm != null && currentOdometerKm != null) {
      kmUsed = math.max(0, currentOdometerKm - baselineOdometerKm);
      kmLeft = intervalKm - kmUsed;
      kmProgress = kmUsed / intervalKm;
      dueOdo = baselineOdometerKm + intervalKm;
    }

    // Jatuh tempo = yang tiba lebih dulu.
    var dueDate = dueByDate;
    var trigger = DueTrigger.time;
    if (kmLeft != null) {
      if (kmLeft <= 0) {
        if (today.isBefore(dueByDate)) dueDate = today;
        trigger = DueTrigger.distance;
      } else {
        final perDay = profile?.avgDailyKm;
        if (perDay != null && perDay > 0) {
          final dueByKm = today.add(Duration(days: (kmLeft / perDay).ceil()));
          if (dueByKm.isBefore(dueByDate)) {
            dueDate = dueByKm;
            trigger = DueTrigger.distance;
          }
        }
      }
    }

    final daysLeft = dueDate.difference(today).inDays;
    final progress = math.max(timeProgress, kmProgress ?? 0);
    final urgency = (progress >= 1 || daysLeft <= 0)
        ? ServiceUrgency.overdue
        : (progress >= 0.85 || daysLeft <= 7)
        ? ServiceUrgency.soon
        : ServiceUrgency.onTrack;

    return ServiceRecommendation(
      factor: factor,
      intervalKm: intervalKm,
      intervalDays: intervalDays,
      dueDate: dueDate,
      dueOdometerKm: dueOdo,
      daysLeft: daysLeft,
      kmLeft: kmLeft,
      elapsedDays: elapsedDays,
      kmUsed: kmUsed,
      timeProgress: timeProgress,
      kmProgress: kmProgress,
      progress: progress,
      urgency: urgency,
      trigger: trigger,
      reasons: _reasons(config, profile, reliable, factor),
      usedProfile: reliable,
      style: reliable ? profile!.style : null,
    );
  }

  static List<String> _reasons(
    ServiceIntervalConfig config,
    DrivingProfile? profile,
    bool reliable,
    double factor,
  ) {
    final out = <String>[];

    if (!reliable) {
      out.add(
        'Data perjalanan belum cukup untuk membaca gaya berkendara, '
        'jadi dipakai interval standar.',
      );
    } else {
      final cut = ((1 - factor) * 100).round();
      switch (profile!.style) {
        case DrivingStyle.calm:
          out.add(
            'Gaya berkendara kalem: interval dipertahankan mendekati batas '
            'maksimum.',
          );
        case DrivingStyle.normal:
          out.add(
            'Gaya berkendara normal: interval dipersingkat sekitar $cut% '
            'dari batas maksimum.',
          );
        case DrivingStyle.aggressive:
          out.add(
            'Gaya berkendara agresif: interval dipersingkat sekitar $cut% '
            'dari batas maksimum.',
          );
      }

      final hard = profile.hardEventsPer100Km;
      if (hard != null && hard >= 3) {
        out.add(
          'Terdeteksi sekitar ${hard.round()} pengereman atau akselerasi '
          'mendadak per 100 km.',
        );
      }
      final shortRatio = profile.shortTripRatio;
      if (shortRatio != null && shortRatio >= 0.4) {
        out.add(
          '${(shortRatio * 100).round()}% perjalanan berdurasi pendek, '
          'mesin jarang mencapai suhu kerja penuh.',
        );
      }
    }

    out.add(
      'Batas maksimum: ${formatThousands(config.maxKm)} km atau '
      '${config.maxMonths} bulan, mana yang tiba lebih dulu.',
    );
    return out;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// 5000 -> "5.000"
String formatThousands(num v) {
  final s = math.max(0, v).round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    b.write(s[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) b.write('.');
  }
  return b.toString();
}
