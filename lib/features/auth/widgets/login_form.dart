import 'dart:async';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/services/auth_service.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/screens/otp_screen.dart';
import 'package:auto/features/auth/screens/register_screen.dart';
import 'package:auto/features/auth/widgets/google_sign_in_button.dart';
import 'package:auto/features/shared/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class LoginForm extends StatefulWidget {
  const LoginForm({super.key, this.isRootGate = false});

  final bool isRootGate;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorBanner;

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Email wajib diisi';

    final emailPattern = RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$');
    if (!emailPattern.hasMatch(email)) {
      return 'Format email tidak valid';
    }

    return null;
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorBanner = null;
    });

    try {
      await context.read<AuthProvider>().login(
        _emailController.text.trim(),
        _passwordController.text,
      );

      if (!mounted) return;

      unawaited(context.read<VehiclesProvider>().fetchVehicles());

      if (!widget.isRootGate && Navigator.canPop(context)) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;

      if (e is ApiException && e.statusCode == 403) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => OtpScreen(email: _emailController.text.trim()),
          ),
        );
        return;
      }

      setState(() {
        _isLoading = false;
        _errorBanner = e.toString();
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Login gagal: $e')));
    }
  }

  void _showForgotPasswordInfo() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Hubungi Admin armada AUTO untuk reset password.'),
        ),
      );
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorBanner = null;
    });

    try {
      final credential = await context.read<AuthService>().signInWithGoogle();
      if (!mounted || credential == null) return;
      final idToken = await credential.user?.getIdToken();
      if (!mounted) return;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Firebase tidak mengembalikan ID token');
      }

      await context.read<AuthProvider>().loginWithGoogle(idToken);
      if (!mounted) return;

      unawaited(context.read<VehiclesProvider>().fetchVehicles());

      if (Navigator.canPop(context)) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (!mounted) return;
      final message = 'Login Google gagal: $error';
      setState(() => _errorBanner = message);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goToRegister() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authError = context.watch<AuthProvider>().errorMessage;
    final visibleError = _errorBanner ?? authError;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (visibleError != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.anomali.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.anomali.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 18,
                    color: AppColors.anomali,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      visibleError,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          GoogleSignInButton(onPressed: _isLoading ? null : _signInWithGoogle),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Divider(
                  color: AppColors.border,
                  height: 1,
                  thickness: 1,
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'or continue with email',
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.statusGrey,
                      ),
                    ),
                  ),
                ),
              ),
              const Expanded(
                child: Divider(
                  color: AppColors.border,
                  height: 1,
                  thickness: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          AppTextField(
            controller: _emailController,
            label: 'Email',
            showLabel: false,
            hintText: 'Masukkan email Anda',
            prefixIcon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: _validateEmail,
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _passwordController,
            label: 'Password',
            showLabel: false,
            hintText: 'Masukkan password',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            suffixIcon: IconButton(
              tooltip: _obscurePassword
                  ? 'Tampilkan password'
                  : 'Sembunyikan password',
              onPressed: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: AppColors.statusGrey,
              ),
            ),
            validator: (v) =>
                v == null || v.isEmpty ? 'Password wajib diisi' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _showForgotPasswordInfo,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.blue,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Lupa Password?'),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _isLoading ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.white,
              disabledBackgroundColor: AppColors.blue.withValues(alpha: 0.6),
              disabledForegroundColor: AppColors.white,
              minimumSize: const Size.fromHeight(AppSpacing.buttonHeight),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.white,
                      ),
                    ),
                  )
                : const Text('Masuk'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isLoading ? null : _goToRegister,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.statusGrey,
              textStyle: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text.rich(
              TextSpan(
                text: 'Belum punya akun? ',
                children: const [
                  TextSpan(
                    text: 'Daftar',
                    style: TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
