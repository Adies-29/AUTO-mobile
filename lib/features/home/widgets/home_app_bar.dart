import 'dart:ui';

import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/screens/login_screen.dart';
import 'package:auto/features/auth/screens/register_screen.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';
import 'package:auto/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DashboardTopBar extends StatelessWidget {
  const DashboardTopBar({super.key, VoidCallback? onProfileTap});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Container(
      height: AppSpacing.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSpacing.topBarRadius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 6,
            spreadRadius: 1,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'AUTO',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Konfigurasi OBD & Backend',
                icon: const Icon(
                  Icons.tune_rounded,
                  size: 24,
                  color: AppColors.black,
                ),
                onPressed: () => ObdConfigSheet.show(context),
              ),
              GestureDetector(
                onTap: () => _showAuthMenu(context, auth),
                child: const Icon(
                  Icons.account_circle,
                  size: 33,
                  color: AppColors.black,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndPerformLogout({
    required BuildContext context,
    required BuildContext sheetContext,
    required AuthService authService,
    required String dialogTitle,
    required String dialogContent,
    required String confirmLabel,
    required Future<String> Function() action,
    required String errorPrefix,
  }) async {
    Navigator.pop(sheetContext);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogTitle),
        content: Text(dialogContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      final successMessage = await action();
      await authService.signOut();
      if (!context.mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$errorPrefix: $error')));
    }
  }

  Future<void> _showAuthMenu(BuildContext context, AuthProvider auth) async {
    final authService = context.read<AuthService>();
    final firebaseUser = authService.currentUser;
    if (auth.isLoggedIn || firebaseUser != null) {
      final user = auth.user;
      final activeVehicle = context.read<VehiclesProvider>().activeVehicle;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: AppColors.black.withValues(alpha: 0.5),
        builder: (sheetContext) => SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.blue.withValues(alpha: 0.14),
                      child: const Icon(Icons.person, color: AppColors.blue),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            firebaseUser?.displayName ??
                                user?.name ??
                                'Pengguna AUTO',
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.black,
                            ),
                          ),
                          Text(
                            firebaseUser?.email ?? user?.email ?? '-',
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: auth.isOfflineSession
                            ? Colors.orange.withValues(alpha: 0.15)
                            : AppColors.blue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        auth.isOfflineSession
                            ? 'OFFLINE'
                            : (user?.role ?? 'GOOGLE'),
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: auth.isOfflineSession
                              ? Colors.orange[800]
                              : AppColors.blue,
                        ),
                      ),
                    ),
                  ],
                ),
                if (activeVehicle != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Mobil Aktif: ${activeVehicle.displayName} (${activeVehicle.licensePlate})',
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.black,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: () => _confirmAndPerformLogout(
                      context: context,
                      sheetContext: sheetContext,
                      authService: authService,
                      dialogTitle: 'Keluar Akun?',
                      dialogContent:
                          'Koneksi OBD aktif dan sesi login saat ini akan dihentikan.',
                      confirmLabel: 'Keluar',
                      action: () async {
                        await auth.logout();
                        return 'Kamu sudah keluar';
                      },
                      errorPrefix: 'Gagal keluar dari akun',
                    ),
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('Keluar Akun'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.anomali,
                      foregroundColor: AppColors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                ),
                if (auth.isLoggedIn) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmAndPerformLogout(
                        context: context,
                        sheetContext: sheetContext,
                        authService: authService,
                        dialogTitle: 'Keluar dari Semua Perangkat?',
                        dialogContent:
                            'Seluruh sesi login Anda di semua perangkat akan dihentikan dan koneksi OBD aktif akan diputus.',
                        confirmLabel: 'Keluar Semua',
                        action: () async {
                          final revokedCount = await auth.logoutAllDevices();
                          return revokedCount != null
                              ? 'Berhasil keluar dari semua perangkat ($revokedCount sesi dihentikan)'
                              : 'Sesi lokal dihentikan. Perangkat lain mungkin tetap aktif hingga terhubung kembali.';
                        },
                        errorPrefix: 'Gagal keluar dari semua perangkat',
                      ),
                      icon: const Icon(Icons.devices_other_rounded, size: 18),
                      label: const Text('Keluar dari Semua Perangkat'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.anomali,
                        side: const BorderSide(color: AppColors.anomali),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.5),
      builder: (sheetContext) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(sheetContext),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(),
              ),
            ),
          ),
          SafeArea(
            child: Container(
              margin: const EdgeInsets.only(top: 24),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Material(
                color: Colors.transparent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: const Icon(Icons.login),
                      title: const Text('Masuk'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.person_add_alt),
                      title: const Text('Daftar'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const RegisterScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
