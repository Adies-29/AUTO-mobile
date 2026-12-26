import 'package:auto/core/providers/ai_companion_provider.dart';
import 'package:auto/core/providers/car_status_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/shared/widgets/my_app_bar.dart';

import '../widgets/garasi.dart';

import 'package:auto/features/shared/widgets/pilihan_koneksi.dart';
import 'package:auto/features/liveData/screens/live_data_screen.dart';
import 'package:auto/features/home/widgets/dialog_cara_menghubungkan.dart';
import 'package:auto/features/shared/widgets/tanya_ai.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:auto/features/settings/widgets/reminder_settings_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _showPilihanKoneksi(BuildContext context) async {
    await context.read<ObdConnectionProvider>().ensureSettingsLoaded();
    if (!context.mounted) return;

    final result = await showModalBottomSheet<PilihanKoneksiResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent, // Agar ujung melengkungnya terlihat
      barrierColor: Colors.black.withValues(
        alpha: 0.5,
      ), // Layar belakang jadi gelap
      builder: (context) {
        return const PilihanKoneksiSheet();
      },
    );

    if (result != null && result.isWifi && context.mounted) {
      final obd = context.read<ObdConnectionProvider>();
      final carStatus = context.read<CarStatusProvider>();
      await obd.connect(
        obdIp: result.ip,
        obdPort: result.port,
        protocol: result.protocol,
      );
      if (context.mounted) {
        final activeVehicle = context.read<VehiclesProvider>().activeVehicle;
        carStatus.updateCarStatus(
          hasError: obd.hasCoolantWarning,
          dtcList: const [],
          isConnected: obd.isConnected,
          healthScore: activeVehicle?.healthScore,
          healthStatus: activeVehicle?.healthStatus,
        );
      }
    }
  }

  Future<void> _openWhatsApp() async {
    const String phoneNumber = '6281217627226';
    const String message =
        'Halo Admin AUTO, saya butuh bantuan terkait aplikasi.';

    final Uri url = Uri.parse(
      'https://wa.me/$phoneNumber?text=${Uri.encodeComponent(message)}',
    );

    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Tidak bisa membuka WhatsApp');
      }
    } catch (e) {
      debugPrint('Error launching WhatsApp: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: MyAppBar(title: 'Settings'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          children: [
            _SettingsGroup(
              children: [
                _SettingsItem(
                  icon: Icons.directions_car_outlined,
                  title: 'Garasi saya',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const Garasi()),
                    );
                  },
                ),
                // Fungsi untuk memunculkan modal Koneksi dari bawah

                _buildDivider(),
                _SettingsItem(
                  icon: Icons.cable_outlined,
                  title: 'Adaptor',
                  onTap: () {
                    _showPilihanKoneksi(context);
                  },
                ),
                _buildDivider(),
                _SettingsItem(
                  icon: Icons.calendar_month_outlined,
                  title: 'Atur Jadwal Servis',
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (context) => const ReminderSettingsSheet(),
                    );
                  },
                ),
                _buildDivider(),
                _SettingsItem(
                  icon: Icons.sensors_outlined,
                  title: 'Sensor',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => LiveDataScreen()),
                    );
                  },
                ),
                _buildDivider(),
                _SettingsItem(
                  icon: Icons.menu_book_outlined,
                  title: 'Petunjuk',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => DialogCaraMenghubungkan(),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            _SettingsGroup(
              children: [
                _SettingsItem(
                  icon: Icons.auto_awesome_outlined,
                  title: 'Tanya Ai',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const TanyaAiScreen(),
                      ),
                    );
                  },
                ),
                _buildDivider(),
                const _AiCompanionToggle(),
              ],
            ),
            const SizedBox(height: 24),
            _SettingsGroup(
              children: [
                _SettingsItem(
                  icon: Icons.support_agent_outlined,
                  title: 'Support',
                  onTap: () => _openWhatsApp(),
                ),
                _buildDivider(),
                _SettingsItem(
                  icon: Icons.star_border_rounded,
                  title: 'Ulasan Aplikasi',
                  onTap: () {},
                ),
                _buildDivider(),
                _SettingsItem(
                  icon: Icons.share_outlined,
                  title: 'Bagikan Aplikasi',
                  onTap: () {},
                ),
              ],
            ),
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 1,
      color: Color(0xFFF0F0F0),
      indent: 56,
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }
}

class _AiCompanionToggle extends StatelessWidget {
  const _AiCompanionToggle();

  @override
  Widget build(BuildContext context) {
    final companion = context.watch<AiCompanionProvider>();

    return Material(
      color: Colors.transparent,
      child: SwitchListTile.adaptive(
        title: const Text(
          'AI Companion',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppColors.primary,
          ),
        ),
        subtitle: const Text('Tampilkan tombol AI melayang'),
        value: companion.isEnabled,
        onChanged: companion.isLoaded
            ? (enabled) async {
                try {
                  await companion.setEnabled(enabled);
                } on Exception catch (error) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Gagal menyimpan pengaturan: $error'),
                    ),
                  );
                }
              }
            : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        activeThumbColor: AppColors.primary,
      ),
    );
  }
}

class _SettingsItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _SettingsItem({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 24, color: AppColors.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 24,
              color: AppColors.secondary,
            ),
          ],
        ),
      ),
    );
  }
}
