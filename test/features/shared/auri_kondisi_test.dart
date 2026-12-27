import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/features/shared/widgets/ai%20companion/auri_controller.dart';
import 'package:auto/features/shared/widgets/ai%20companion/auri_kondisi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test(
    'maps backend health and realtime severity without recalculating score',
    () {
      final auri = AuriController(sleepAfter: null);
      final carStatus = CarStatusProvider();
      final condition = AuriKondisi(auri)..attach(carStatus);
      var conditionChanges = 0;
      condition.addListener(() => conditionChanges++);

      expect(kondisiDari(carStatus), KondisiMobil.belumTerhubung);

      carStatus.updateCarStatus(
        hasError: false,
        dtcList: const [],
        isConnected: true,
        healthScore: 65,
        healthStatus: 'NORMAL',
      );
      expect(condition.nilai, KondisiMobil.sehat);
      expect(auri.state, AuriState.happy);

      carStatus.updateCarStatus(
        hasError: false,
        dtcList: const [],
        isConnected: true,
        healthScore: 95,
        healthStatus: 'WARNING',
      );
      expect(condition.nilai, KondisiMobil.medium);
      expect(auri.state, AuriState.confused);

      carStatus.updateCarStatus(
        hasError: false,
        dtcList: const [],
        isConnected: true,
        healthScore: 95,
        healthStatus: 'CRITICAL',
      );
      expect(condition.nilai, KondisiMobil.kritis);
      expect(auri.state, AuriState.error);
      expect(conditionChanges, 3);

      carStatus.updateCarStatus(
        hasError: false,
        dtcList: const [],
        isConnected: true,
        healthScore: 95,
        healthStatus: 'CRITICAL',
      );
      expect(auri.state, AuriState.error);
      expect(conditionChanges, 3);

      carStatus.updateCarStatus(
        hasError: false,
        dtcList: const [],
        isConnected: true,
        healthScore: 65,
        healthStatus: 'NORMAL',
      );
      expect(condition.nilai, KondisiMobil.sehat);

      carStatus.updateAnomalySeverity('MEDIUM');
      expect(carStatus.healthStatus, 'NORMAL');
      expect(condition.nilai, KondisiMobil.medium);
      expect(auri.state, AuriState.confused);
      expect(conditionChanges, 5);

      carStatus.updateAnomalySeverity('HIGH');
      expect(condition.nilai, KondisiMobil.kritis);
      expect(auri.state, AuriState.error);
      expect(conditionChanges, 6);

      carStatus.updateAnomalySeverity('HIGH');
      expect(conditionChanges, 6);

      carStatus.updateVehicleHealth(healthScore: 65, healthStatus: 'NORMAL');
      expect(carStatus.alertSeverity, isNull);
      expect(condition.nilai, KondisiMobil.sehat);
      expect(auri.state, AuriState.happy);
      expect(conditionChanges, 7);

      carStatus.updateCarStatus(
        hasError: false,
        dtcList: const [],
        isConnected: false,
      );
      expect(condition.nilai, KondisiMobil.belumTerhubung);
      expect(conditionChanges, 8);

      condition.dispose();
      carStatus.dispose();
      auri.dispose();
    },
  );

  testWidgets('keeps condition reactions active without a visible badge', (
    tester,
  ) async {
    final auri = AuriController(sleepAfter: null);
    final carStatus = CarStatusProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuriController>.value(value: auri),
          ChangeNotifierProvider<CarStatusProvider>.value(value: carStatus),
          ChangeNotifierProvider<AuriKondisi>(
            lazy: false,
            create: (context) {
              final condition = AuriKondisi(context.read<AuriController>());
              condition.attach(context.read<CarStatusProvider>());
              return condition;
            },
          ),
        ],
        child: const MaterialApp(home: SizedBox.shrink()),
      ),
    );

    carStatus.updateCarStatus(
      hasError: false,
      dtcList: const [],
      isConnected: true,
      healthStatus: 'WARNING',
    );
    expect(auri.state, AuriState.confused);

    await tester.pumpWidget(const SizedBox.shrink());
    carStatus.dispose();
    auri.dispose();
  });
}
