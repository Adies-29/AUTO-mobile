import 'dart:ui';

import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/screens/login_screen.dart';
import 'package:auto/features/home/widgets/home_app_bar.dart';
import 'package:auto/features/shared/widgets/dialog_baca_lebih_lanjut.dart';
import 'package:auto/features/shared/widgets/loading_overlay.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';
import 'package:auto/features/shared/widgets/pilihan_koneksi.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'home_connected.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onReadMoreTap});

  final VoidCallback? onReadMoreTap;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<void> _connectWithConfig({
    String? obdIp,
    int? obdPort,
    String? protocol,
  }) async {
    if (!context.read<AuthProvider>().isLoggedIn) {
      final loggedIn = await openLoginScreen(context);
      if (!loggedIn || !mounted) return;
    }

    final obd = context.read<ObdConnectionProvider>();
    final carStatus = context.read<CarStatusProvider>();

    await obd.connect(obdIp: obdIp, obdPort: obdPort, protocol: protocol);

    if (!mounted) return;
    final activeVehicle = context.read<VehiclesProvider>().activeVehicle;
    carStatus.updateCarStatus(
      hasError: obd.hasCoolantWarning,
      dtcList: const [],
      isConnected: obd.isConnected,
      healthScore: activeVehicle?.healthScore,
      healthStatus: activeVehicle?.healthStatus,
    );
  }

  Future<void> _showConnectionModal() async {
    await context.read<ObdConnectionProvider>().ensureSettingsLoaded();
    if (!mounted) return;

    final result = await showModalBottomSheet<PilihanKoneksiResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.5),
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(),
                ),
              ),
            ),
            const Align(
              alignment: Alignment.bottomCenter,
              child: PilihanKoneksiSheet(),
            ),
          ],
        );
      },
    );

    if (result != null && result.isWifi && mounted) {
      await _connectWithConfig(
        obdIp: result.ip,
        obdPort: result.port,
        protocol: result.protocol,
      );
    }
  }

  void _openReadMore() {
    if (widget.onReadMoreTap != null) {
      widget.onReadMoreTap!();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const DialogBacaLebihLanjut(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final obd = context.watch<ObdConnectionProvider>();

    Widget content;
    switch (obd.state) {
      case ObdConnectionState.connected:
        content = Scaffold(
          backgroundColor: AppColors.background,
          body: const SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              child: HomeConnectedScreen(),
            ),
          ),
        );
      case ObdConnectionState.error:
        content = Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              child: _ConnectionErrorBody(
                errorMessage:
                    obd.errorMessage ?? 'Gagal terhubung ke adapter OBD-II.',
                onRetry: () => _connectWithConfig(),
                onOpenConfig: () => ObdConfigSheet.show(context),
                onOpenRawLog: () => ObdConfigSheet.showRawLogModal(context),
                onChooseConnection: _showConnectionModal,
              ),
            ),
          ),
        );
      case ObdConnectionState.disconnected:
      case ObdConnectionState.connecting:
        content = Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  const DashboardTopBar(),
                  Expanded(
                    child: _DashboardCenter(onConnectTap: _showConnectionModal),
                  ),
                  ReadMoreButton(onPressed: _openReadMore),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        );
    }

    return LoadingOverlay(isLoading: obd.isConnecting, child: content);
  }
}

class _ConnectionErrorBody extends StatelessWidget {
  const _ConnectionErrorBody({
    required this.errorMessage,
    required this.onRetry,
    required this.onOpenConfig,
    required this.onOpenRawLog,
    required this.onChooseConnection,
  });

  final String errorMessage;
  final VoidCallback onRetry;
  final VoidCallback onOpenConfig;
  final VoidCallback onOpenRawLog;
  final VoidCallback onChooseConnection;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<ObdConnectionProvider>().settings;
    final friendlyErrorMessage = _toFriendlyErrorMessage(errorMessage);

    return SingleChildScrollView(
      clipBehavior: Clip.none,
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DashboardTopBar(),
          const SizedBox(height: 16),
          const _ErrorStatusLabel(),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.anomali.withValues(alpha: 0.22),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.anomali.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.wifi_off_rounded,
                    size: 38,
                    color: AppColors.anomali,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Koneksi OBD-II Gagal',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  friendlyErrorMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.subtitleGrey,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F7F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Alamat: ${settings.obdIp}:${settings.obdPort}\n'
                    'Jaringan ganda: ${settings.bindWifiSocket ? 'Aktif' : 'Nonaktif'}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.secondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: AppSpacing.buttonHeight,
            child: ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Text('Coba Hubungkan Ulang'),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenConfig,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.black,
                    side: BorderSide(color: Colors.grey[300]!),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text('Konfigurasi'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenRawLog,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.black,
                    side: BorderSide(color: Colors.grey[300]!),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text('Raw Log'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: onChooseConnection,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.black,
                    side: BorderSide(color: Colors.grey[300]!),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text('Ganti IP'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorStatusLabel extends StatelessWidget {
  const _ErrorStatusLabel();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Icon(Icons.error_outline_rounded, size: 18, color: AppColors.anomali),
        SizedBox(width: 8),
        Text(
          'Koneksi Gagal',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
      ],
    );
  }
}

String _toFriendlyErrorMessage(String message) {
  final trimmed = message.trim();
  if (trimmed.isEmpty) return 'Periksa koneksi OBD-II dan coba lagi.';

  return trimmed
      .replaceAll(RegExp(r'\bcritical\b', caseSensitive: false), 'kritis')
      .replaceAll(
        RegExp(r'\bconnection failed\b', caseSensitive: false),
        'koneksi gagal',
      )
      .replaceAll(RegExp(r'\bfailed\b', caseSensitive: false), 'gagal');
}

class _DashboardCenter extends StatelessWidget {
  const _DashboardCenter({this.onConnectTap});

  final VoidCallback? onConnectTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 16),
        const Align(alignment: Alignment.centerLeft, child: ConnectionStatus()),
        const Spacer(),
        const CarImage(),
        const SizedBox(height: 24),
        const WelcomeText(),
        const SizedBox(height: 24),
        ConnectButton(onPressed: onConnectTap),
        const Spacer(flex: 2),
      ],
    );
  }
}

class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 4),
      child: Text(
        '• Not Connected',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: AppColors.statusGrey,
        ),
      ),
    );
  }
}

class CarImage extends StatelessWidget {
  const CarImage({super.key, this.height = AppSpacing.carHeight});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height),
        child: Image.asset(
          'assets/images/car.png',
          height: 160,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

class WelcomeText extends StatelessWidget {
  const WelcomeText({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Text(
          'Selamat datang di AUTO',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Pemindai mobil berbasis OBD 2',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.normal,
            color: AppColors.subtitleGrey,
          ),
        ),
      ],
    );
  }
}

class ConnectButton extends StatelessWidget {
  const ConnectButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: 0.75,
      child: SizedBox(
        height: AppSpacing.buttonHeight,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            foregroundColor: AppColors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(50),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          child: const Text('Hubungkan mobil anda'),
        ),
      ),
    );
  }
}

class ReadMoreButton extends StatelessWidget {
  const ReadMoreButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(foregroundColor: AppColors.black),
      child: const Text(
        'BACA LEBIH LANJUT →',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: AppColors.black,
        ),
      ),
    );
  }
}
