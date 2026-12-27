import 'package:auto/core/obd/obd_telemetry_model.dart';
import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/liveData/screens/live_sensor_detail_screen.dart';
import 'package:auto/features/shared/widgets/app_search_bar.dart';
import 'package:auto/features/shared/widgets/my_app_bar.dart';
import 'package:auto/features/shared/widgets/not_connected_state.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';
import 'package:auto/features/shared/widgets/obd_sync_status_badge.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class LiveDataScreen extends StatefulWidget {
  const LiveDataScreen({super.key});

  @override
  State<LiveDataScreen> createState() => LiveDataScreenState();
}

class LiveDataScreenState extends State<LiveDataScreen> {
  final searchController = TextEditingController();
  String query = '';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  List<Map<String, String>> _buildLiveSensors(ObdTelemetryData? data) {
    String fmt(double? val, String unit, {int decimals = 1}) {
      if (val == null) return '--';
      return '${val.toStringAsFixed(decimals)}$unit';
    }

    return [
      {
        'pid': '010C (RPM)',
        'name': 'Engine Speed (RPM)',
        'value': fmt(data?.engineRpm, ' rpm', decimals: 0),
      },
      {
        'pid': '010D (VSS)',
        'name': 'Vehicle Speed Sensor',
        'value': fmt(data?.vehicleSpeedKmh, ' km/j', decimals: 0),
      },
      {
        'pid': '0104 (LOAD)',
        'name': 'Calculated Engine Load',
        'value': fmt(data?.engineLoadPct, '%'),
      },
      {
        'pid': '0105 (ECT)',
        'name': 'Engine Coolant Temperature',
        'value': fmt(data?.coolantTempC, ' °C'),
      },
      {
        'pid': '0142 (VPWR)',
        'name': 'Control Module Voltage',
        'value': fmt(data?.controlModuleVoltageV, ' V', decimals: 2),
      },
      {
        'pid': '010F (IAT)',
        'name': 'Intake Air Temperature',
        'value': fmt(data?.intakeAirTempC, ' °C'),
      },
      {
        'pid': '0110 (MAF)',
        'name': 'Mass Air Flow Rate',
        'value': fmt(data?.massAirFlowGps, ' g/s', decimals: 2),
      },
      {
        'pid': '0111 (TP)',
        'name': 'Throttle Position',
        'value': fmt(data?.throttlePositionPct, '%'),
      },
      {
        'pid': '0146 (AAT)',
        'name': 'Ambient Air Temperature',
        'value': fmt(data?.ambientAirTempC, ' °C'),
      },
    ];
  }

  void _openDetail(Map<String, String> sensor) {
    final pid = sensor['pid']!;
    final spec = SensorSpec.byPid[pid.substring(0, 4)];
    if (spec == null) return;
    FocusScope.of(context).unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LiveSensorDetailScreen(pid: pid, name: sensor['name']!, spec: spec),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final obd = context.watch<ObdConnectionProvider>();
    final carStatus = context.watch<CarStatusProvider>();
    final isConnected = obd.isConnected || carStatus.isConnected;

    final appBar = MyAppBar(
      title: 'Live Data',
      actions: [
        IconButton(
          tooltip: 'Lihat Raw ELM327 Log',
          icon: const Icon(Icons.terminal, color: AppColors.black),
          onPressed: () => ObdConfigSheet.showRawLogModal(context),
        ),
        IconButton(
          tooltip: 'Konfigurasi OBD & Backend',
          icon: const Icon(Icons.tune_rounded, color: AppColors.black),
          onPressed: () => ObdConfigSheet.show(context),
        ),
      ],
    );

    if (!isConnected) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: appBar,
        body: const NotConnectedState(
          icon: Icons.monitor_heart_outlined,
          message: 'Hubungkan mobil anda terlebih dahulu untuk melihat data sensor secara real-time.',
        ),
      );
    }

    final sensors = _buildLiveSensors(obd.latestTelemetry);
    final q = query.toLowerCase();
    final rows = sensors
        .where(
          (s) =>
              s['pid']!.toLowerCase().contains(q) ||
              s['name']!.toLowerCase().contains(q),
        )
        .toList();

    return Scaffold(
      appBar: appBar,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  obd.isConnected
                      ? 'OBD: ${obd.settings.obdIp}:${obd.settings.obdPort}'
                      : 'OBD belum terhubung',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: obd.isConnected
                        ? AppColors.success
                        : AppColors.secondary,
                  ),
                ),
                const ObdSyncStatusBadge(),
              ],
            ),
          ),
          AppSearchBar(
            controller: searchController,
            onChanged: (v) => setState(() => query = v),
          ),
          const HeaderRow(),
          Expanded(
            child: rows.isEmpty
                ? const Center(
                    child: Text(
                      'Sensor tidak ditemukan',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 13,
                        color: AppColors.secondary,
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) => InkWell(
                      onTap: () => _openDetail(rows[i]),
                      child: SensorsRow(sensor: rows[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class HeaderRow extends StatelessWidget {
  const HeaderRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: const Row(
        children: [
          Expanded(flex: 3, child: HeaderText('PID')),
          Expanded(flex: 5, child: HeaderText('Keterangan')),
          Expanded(flex: 3, child: HeaderText('Nilai', align: TextAlign.end)),
        ],
      ),
    );
  }
}

class HeaderText extends StatelessWidget {
  final String text;
  final TextAlign align;

  const HeaderText(this.text, {this.align = TextAlign.start, super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: align,
      style: const TextStyle(
        fontFamily: 'Manrope',
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: AppColors.secondary,
      ),
    );
  }
}

class SensorsRow extends StatelessWidget {
  final Map<String, String> sensor;

  const SensorsRow({required this.sensor, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              sensor['pid']!,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.blueAccent,
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Text(
              sensor['name']!,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.primary,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              sensor['value']!,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
