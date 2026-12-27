import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/screens/login_screen.dart';
import 'package:auto/features/auth/screens/otp_screen.dart';
import 'package:auto/features/auth/widgets/auth_header.dart';
import 'package:auto/features/shared/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class RegisterForm extends StatefulWidget {
  const RegisterForm({super.key});

  @override
  State<RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends State<RegisterForm> {
  static const int _totalSteps = 2;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _stepOneFormKey = GlobalKey<FormState>();
  final _stepTwoFormKey = GlobalKey<FormState>();

  int _currentStep = 0;
  bool _isForward = true;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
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

  void _goToStepTwo() {
    if (!_stepOneFormKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isForward = true;
      _errorBanner = null;
      _currentStep = 1;
    });
  }

  void _goToStepOne() {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isForward = false;
      _errorBanner = null;
      _currentStep = 0;
    });
  }

  void _goToLogin() {
    if (_isLoading) return;
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_stepTwoFormKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _errorBanner = null;
    });

    try {
      await context.read<AuthProvider>().register(
        _nameController.text.trim(),
        _emailController.text.trim(),
        _passwordController.text,
      );

      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => OtpScreen(email: _emailController.text.trim()),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorBanner = e.toString();
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Registrasi gagal: $e')));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isFirstStep = _currentStep == 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: AuthHeader(
            key: ValueKey<int>(_currentStep),
            title: isFirstStep ? 'Daftar' : 'Buat Password',
            subtitle: isFirstStep ? 'Buat akun baru' : 'Amankan akun AUTO Anda',
            titleColor: AppColors.white,
            subtitleColor: AppColors.statusGrey,
          ),
        ),
        const SizedBox(height: 20),
        _StepProgressIndicator(
          currentStep: _currentStep + 1,
          totalSteps: _totalSteps,
        ),
        const SizedBox(height: 24),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final slide = Tween<Offset>(
              begin: Offset(_isForward ? 0.08 : -0.08, 0),
              end: Offset.zero,
            ).animate(animation);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(position: slide, child: child),
            );
          },
          child: isFirstStep ? _buildStepOne() : _buildStepTwo(),
        ),
      ],
    );
  }

  Widget _buildStepOne() {
    return Form(
      key: _stepOneFormKey,
      child: Column(
        key: const ValueKey<String>('register_step_one'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_errorBanner != null) ...[
            _buildErrorBanner(_errorBanner!),
            const SizedBox(height: 14),
          ],
          AppTextField(
            controller: _nameController,
            label: 'Nama Lengkap',
            showLabel: false,
            hintText: 'Masukkan nama lengkap',
            prefixIcon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.next,
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Nama wajib diisi' : null,
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _emailController,
            label: 'Email',
            showLabel: false,
            hintText: 'Masukkan email',
            prefixIcon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _goToStepTwo(),
            validator: _validateEmail,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isLoading ? null : _goToStepTwo,
            style: _primaryButtonStyle(),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [Text('Selanjutnya'), SizedBox(width: 8)],
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isLoading ? null : _goToLogin,
            style: _textButtonStyle(),
            child: Text.rich(
              TextSpan(
                text: 'Sudah punya akun? ',
                children: const [
                  TextSpan(
                    text: 'Login',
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

  Widget _buildStepTwo() {
    return Form(
      key: _stepTwoFormKey,
      child: Column(
        key: const ValueKey<String>('register_step_two'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_errorBanner != null) ...[
            _buildErrorBanner(_errorBanner!),
            const SizedBox(height: 14),
          ],
          AppTextField(
            controller: _passwordController,
            label: 'Password',
            showLabel: false,
            hintText: 'Masukkan password',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            suffixIcon: _buildVisibilityToggle(
              isObscured: _obscurePassword,
              onPressed: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
            ),
            validator: (v) {
              if (v == null || v.isEmpty) {
                return 'Password wajib diisi';
              }
              if (v.length < 6) {
                return 'Password minimal 6 karakter';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _confirmPasswordController,
            label: 'Konfirmasi Password',
            showLabel: false,
            hintText: 'Masukkan ulang password',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscureConfirmPassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            suffixIcon: _buildVisibilityToggle(
              isObscured: _obscureConfirmPassword,
              onPressed: () {
                setState(() {
                  _obscureConfirmPassword = !_obscureConfirmPassword;
                });
              },
            ),
            validator: (v) {
              if (v == null || v.isEmpty) {
                return 'Konfirmasi password wajib diisi';
              }
              if (v != _passwordController.text) {
                return 'Password tidak cocok';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isLoading ? null : _submit,
            style: _primaryButtonStyle(),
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
                : const Text('Buat Akun'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _isLoading ? null : _goToStepOne,
            style: _textButtonStyle(),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Kembali'),
          ),
        ],
      ),
    );
  }

  Widget _buildVisibilityToggle({
    required bool isObscured,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: isObscured ? 'Tampilkan password' : 'Sembunyikan password',
      onPressed: _isLoading ? null : onPressed,
      icon: Icon(
        isObscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 20,
        color: AppColors.statusGrey,
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.anomali.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.anomali.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: AppColors.anomali),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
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
    );
  }

  ButtonStyle _primaryButtonStyle() {
    return FilledButton.styleFrom(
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
    );
  }

  ButtonStyle _textButtonStyle() {
    return TextButton.styleFrom(
      foregroundColor: AppColors.statusGrey,
      textStyle: const TextStyle(
        fontFamily: 'Manrope',
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _StepProgressIndicator extends StatelessWidget {
  const _StepProgressIndicator({
    required this.currentStep,
    required this.totalSteps,
  });

  final int currentStep;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    final target = totalSteps == 0 ? 0.0 : currentStep / totalSteps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Step $currentStep of $totalSteps',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.statusGrey,
              ),
            ),
            const Spacer(),
            Text(
              '${(target * 100).round()}%',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.blue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: target),
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              return LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: AppColors.white.withValues(alpha: 0.12),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.blue),
              );
            },
          ),
        ),
      ],
    );
  }
}
