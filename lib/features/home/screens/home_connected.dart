import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/home/utils/telemetry_data.dart';
import 'package:auto/features/home/widgets/home_app_bar.dart';
import 'package:auto/features/settings/widgets/detail_mobil.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';
import 'package:auto/features/shared/widgets/obd_sync_status_badge.dart';
import 'package:auto/features/shared/widgets/service_reminder.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class HomeConnectedScreen extends StatelessWidget {
  final String carName;
  final bool isConnected;
  final VoidCallback? onProfileTap;
  final VoidCallback? onCarDetailTap;
  final VoidCallback? onDisconnectTap;

  const HomeConnectedScreen({
    super.key,
    this.carName = 'Toyota Avanza',
    this.isConnected = true,
    this.onProfileTap,
    this.onCarDetailTap,
    this.onDisconnectTap,
  });

  Future<void> _handleDisconnect(BuildContext context) async {
    final obd = context.read<ObdConnectionProvider>();
    final carStatus = context.read<CarStatusProvider>();
    await obd.disconnect();
    carStatus.updateCarStatus(
      hasError: false,
      dtcList: const [],
      isConnected: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final obd = context.watch<ObdConnectionProvider>();
    final activeVehicle = context.watch<VehiclesProvider>().activeVehicle;
    final resolvedCarName = activeVehicle?.displayName ?? carName;
    final telemetry = obd.latestTelemetry;
    final hasWarning = obd.hasCoolantWarning;

    final speedStr = telemetry?.vehicleSpeedKmh != null
        ? telemetry!.vehicleSpeedKmh!.toStringAsFixed(0)
        : '--';
    final rpmStr = telemetry?.engineRpm != null
        ? telemetry!.engineRpm!.toStringAsFixed(0)
        : '--';
    final coolantStr = telemetry?.coolantTempC != null
        ? telemetry!.coolantTempC!.toStringAsFixed(0)
        : '--';
    final voltageStr = telemetry?.controlModuleVoltageV != null
        ? '${telemetry!.controlModuleVoltageV!.toStringAsFixed(1)} v'
        : '--';
    final loadStr = telemetry?.engineLoadPct != null
        ? telemetry!.engineLoadPct!.toStringAsFixed(0)
        : '--';
    final throttleStr = telemetry?.throttlePositionPct != null
        ? telemetry!.throttlePositionPct!.toStringAsFixed(0)
        : '--';
    final mafStr = telemetry?.massAirFlowGps != null
        ? telemetry!.massAirFlowGps!.toStringAsFixed(1)
        : '--';

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 16, bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DashboardTopBar(onProfileTap: onProfileTap),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ConnectionStatusLabel(connected: isConnected),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ObdSyncStatusBadge(),
                  SizedBox(width: 8),
                  ServiceReminderBell(),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const _CarShowcase(),
          const SizedBox(height: 10),
          CarInfoCard(
            carName: resolvedCarName,
            hasWarning: hasWarning,
            onDetailTap: onCarDetailTap ??
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => DetailMobilScreen(vehicle: activeVehicle),
                    ),
                  );
                },
          ),
          const SizedBox(height: 16),
          _TelemetryRowOne(
            left: [
              TelemetryItem(value: speedStr, label: 'SPEED KM/J'),
              TelemetryItem(value: rpmStr, label: 'RPM'),
            ],
            right: [
              TelemetryItem(value: coolantStr, label: 'SUHU', isTemperature: true),
              TelemetryItem(value: voltageStr, label: 'VOLTASE'),
            ],
          ),
          const SizedBox(height: 11),
          _TelemetryWideCard(
            items: [
              TelemetryItem(value: loadStr, unit: '%', label: 'ENGINE LOAD'),
              TelemetryItem(value: throttleStr, unit: '%', label: 'THROTTLE'),
              TelemetryItem(value: mafStr, unit: 'g/s', label: 'MAF'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: () => ObdConfigSheet.showRawLogModal(context),
                    icon: const Icon(Icons.terminal, size: 18),
                    label: const Text('Raw Log'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.black,
                      side: BorderSide(color: Colors.grey[300]!),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: onDisconnectTap ?? () => _handleDisconnect(context),
                    icon: const Icon(Icons.link_off, size: 18),
                    label: const Text('Putuskan Koneksi'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.anomali,
                      foregroundColor: AppColors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConnectionStatusLabel extends StatelessWidget {
  const _ConnectionStatusLabel({required this.connected});
  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '• ',
              style: TextStyle(color: connected ? AppColors.success : AppColors.statusGrey),
            ),
            TextSpan(text: connected ? 'Connected' : 'Not Connected'),
          ],
        ),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: AppColors.black,
        ),
      ),
    );
  }
}

class _CarShowcase extends StatelessWidget {
  const _CarShowcase();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 185,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 16,
            child: Image.asset(
              'assets/images/avanza.png',
              height: 160,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) =>
                  const Icon(Icons.directions_car, size: 100, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}

class CarInfoCard extends StatelessWidget {
  const CarInfoCard({
    required this.carName,
    this.hasWarning = false,
    this.onDetailTap,
    super.key,
  });

  final String carName;
  final bool hasWarning;
  final VoidCallback? onDetailTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 98,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 5, spreadRadius: 1, offset: Offset(0, 2)),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(23, 10, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  carName,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 2),
                _StatusRow(hasWarning: hasWarning),
              ],
            ),
          ),
          Positioned(
            right: 28,
            top: 44,
            child: GestureDetector(
              onTap: onDetailTap ??
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const DetailMobilScreen(),
                      ),
                    );
                  },
              behavior: HitTestBehavior.opaque,
              child: const Text(
                'Lihat detail mobil →',
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  color: Color(0x80000000),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.hasWarning});
  final bool hasWarning;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          hasWarning ? Icons.warning_amber_rounded : Icons.check_circle,
          size: 25,
          color: hasWarning ? AppColors.anomali : AppColors.success,
        ),
        const SizedBox(width: 5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasWarning ? 'Suhu Mesin Tinggi' : 'Status normal',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: hasWarning ? AppColors.anomali : AppColors.black,
              ),
            ),
            Text(
              hasWarning
                  ? 'Periksa sistem pendingin segera'
                  : 'Telemetri OBD-II aktif membaca sensor',
              style: const TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.bold,
                color: Color(0x80000000),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TelemetryRowOne extends StatelessWidget {
  const _TelemetryRowOne({required this.left, required this.right});
  final List<TelemetryItem> left;
  final List<TelemetryItem> right;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _TelemetryGroupCard(items: left)),
        const SizedBox(width: 6),
        Expanded(child: _TelemetryGroupCard(items: right)),
      ],
    );
  }
}

class _TelemetryGroupCard extends StatelessWidget {
  const _TelemetryGroupCard({required this.items});
  final List<TelemetryItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 6, 5, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 5, spreadRadius: 1, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _TelemetryTile(item: items[i], boxHeight: 72)),
          ],
        ],
      ),
    );
  }
}

class _TelemetryWideCard extends StatelessWidget {
  const _TelemetryWideCard({required this.items});
  final List<TelemetryItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 5, spreadRadius: 1, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _TelemetryTile(item: items[i], boxHeight: 52)),
          ],
        ],
      ),
    );
  }
}

class _TelemetryTile extends StatelessWidget {
  const _TelemetryTile({required this.item, required this.boxHeight});
  final TelemetryItem item;
  final double boxHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: boxHeight,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(13.5),
            boxShadow: const [
              BoxShadow(color: Color(0x26000000), blurRadius: 5, spreadRadius: 1, offset: Offset(0, 2)),
            ],
          ),
          child: FittedBox(fit: BoxFit.scaleDown, child: _TelemetryValue(item)),
        ),
        const SizedBox(height: 6),
        Text(
          item.label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
      ],
    );
  }
}

class _TelemetryValue extends StatelessWidget {
  const _TelemetryValue(this.item);
  final TelemetryItem item;

  static const _big = TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.bold,
    color: AppColors.black,
    height: 1.1,
  );
  static const _small = TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.bold,
    color: AppColors.black,
  );

  @override
  Widget build(BuildContext context) {
    final parsedTemp = item.isTemperature ? double.tryParse(item.value) : null;
    final isHot = parsedTemp != null && parsedTemp >= 105;
    final color = isHot ? AppColors.anomali : AppColors.black;

    if (item.isTemperature) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: item.value, style: _big.copyWith(color: color)),
            WidgetSpan(
              alignment: PlaceholderAlignment.top,
              child: Padding(
                padding: const EdgeInsets.only(left: 2, top: 3),
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 0.8),
                  ),
                ),
              ),
            ),
            TextSpan(
              text: ' C',
              style: _big.copyWith(fontWeight: FontWeight.w200, color: color),
            ),
          ],
        ),
      );
    }

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: item.value, style: _big),
          if (item.unit != null) TextSpan(text: item.unit, style: _small),
        ],
      ),
    );
  }
}
