import 'package:auto/features/auth/widgets/auto_logo.dart';
import 'package:auto/features/auth/widgets/register_form.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/widgets/auth_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final availableHeight = constraints.maxHeight > 64
                  ? constraints.maxHeight - 64
                  : 0.0;
              final minHeight = availableHeight * 0.9;

              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AutoLogo()),
                      const SizedBox(height: 24),
                      const AuthHeader(
                        title: 'Daftar',
                        subtitle: 'Buat akun baru',
                        titleColor: AppColors.white,
                        subtitleColor: AppColors.statusGrey,
                      ),
                      const SizedBox(height: 28),
                      const RegisterForm(),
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
