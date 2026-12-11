import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/screens/register_screen.dart';
import 'package:auto/features/auth/widgets/auth_header.dart';
import 'package:auto/features/auth/widgets/auto_logo.dart';
import 'package:auto/features/auth/widgets/login_form.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<bool> openLoginScreen(BuildContext context) async {
  final result = await Navigator.push<bool>(
    context,
    MaterialPageRoute(builder: (_) => const LoginScreen()),
  );
  return result == true;
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, this.isRootGate = false});

  final bool isRootGate;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minHeight = constraints.maxHeight > 64
                  ? constraints.maxHeight - 64
                  : 0.0;

              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () => ObdConfigSheet.show(context),
                          icon: const Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: AppColors.statusGrey,
                          ),
                          label: const Text(
                            'Server URL',
                            style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.statusGrey,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Center(child: AutoLogo()),
                      const SizedBox(height: 24),
                      const AuthHeader(
                        title: 'Masuk',
                        subtitle: 'Selamat datang kembali di AUTO',
                        titleColor: AppColors.white,
                        subtitleColor: AppColors.statusGrey,
                      ),
                      const SizedBox(height: 28),
                      LoginForm(isRootGate: isRootGate),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Belum punya akun? ',
                            style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 13,
                              color: AppColors.statusGrey,
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const RegisterScreen(),
                                ),
                              );
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.blue,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                            ),
                            child: const Text(
                              'Daftar Sekarang',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
