import 'dart:async';

import 'package:auto/core/network/api_client.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/spacing.dart';
import 'package:auto/features/auth/screens/login_screen.dart';
import 'package:auto/features/auth/widgets/auth_header.dart';
import 'package:auto/features/auth/widgets/auto_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.email});

  final String email;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _codeLength = 6;
  static const int _resendCooldownSeconds = 60;

  final _codeController = TextEditingController();
  final _focusNode = FocusNode();

  Timer? _resendTimer;
  int _secondsUntilResend = _resendCooldownSeconds;
  bool _isSubmitting = false;
  bool _isResending = false;
  bool _hasCodeError = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    _beginResendCooldown();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _beginResendCooldown() {
    _resendTimer?.cancel();
    _secondsUntilResend = _resendCooldownSeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _secondsUntilResend -= 1;
        if (_secondsUntilResend <= 0) {
          _secondsUntilResend = 0;
          timer.cancel();
        }
      });
    });
  }

  String _formatSeconds(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _onCodeChanged(String value) {
    setState(() {
      _hasCodeError = false;
      _errorMessage = null;
    });
    if (value.length == _codeLength && !_isSubmitting) {
      unawaited(_submit());
    }
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    if (_isSubmitting || code.length != _codeLength) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _hasCodeError = false;
      _errorMessage = null;
    });

    try {
      await context.read<AuthProvider>().verifyEmail(widget.email, code);
      if (!mounted) return;

      unawaited(context.read<VehiclesProvider>().fetchVehicles());
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      _codeController.clear();
      setState(() {
        _isSubmitting = false;
        _hasCodeError = true;
        _errorMessage = e is ApiException ? e.message : e.toString();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  Future<void> _resend() async {
    if (_isResending || _secondsUntilResend > 0) return;

    setState(() {
      _isResending = true;
      _hasCodeError = false;
      _errorMessage = null;
    });

    try {
      await context.read<AuthProvider>().resendOtp(widget.email);
      if (!mounted) return;

      setState(() {
        _isResending = false;
        _beginResendCooldown();
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Kode OTP baru telah dikirim ke email')),
        );
    } catch (e) {
      if (!mounted) return;

      final isCooldown = e is ApiException && e.statusCode == 429;
      setState(() {
        _isResending = false;
        _errorMessage = e is ApiException ? e.message : e.toString();
        if (isCooldown) _beginResendCooldown();
      });
    }
  }

  void _goToLogin() {
    if (_isSubmitting) return;
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        !_isSubmitting && _codeController.text.length == _codeLength;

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
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AutoLogo()),
                      const SizedBox(height: 24),
                      AuthHeader(
                        title: 'Verifikasi Email',
                        subtitle:
                            'Masukkan 6 digit kode yang dikirim ke ${widget.email}',
                        titleColor: AppColors.white,
                        subtitleColor: AppColors.statusGrey,
                      ),
                      const SizedBox(height: 28),
                      if (_errorMessage != null) ...[
                        _buildErrorBanner(_errorMessage!),
                        const SizedBox(height: 16),
                      ],
                      _buildCodeInput(),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: canSubmit ? _submit : null,
                        style: _primaryButtonStyle(),
                        child: _isSubmitting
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
                            : const Text('Verifikasi'),
                      ),
                      const SizedBox(height: 8),
                      _buildResendButton(),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        onPressed: _isSubmitting ? null : _goToLogin,
                        style: _textButtonStyle(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Kembali ke Login'),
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

  Widget _buildCodeInput() {
    final code = _codeController.text;
    final activeIndex = _focusNode.hasFocus
        ? (code.length < _codeLength ? code.length : _codeLength - 1)
        : -1;

    return Stack(
      children: [
        Row(
          children: [
            for (var i = 0; i < _codeLength; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _buildCodeCell(
                digit: i < code.length ? code[i] : '',
                isActive: i == activeIndex,
              ),
            ],
          ],
        ),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: _codeController,
              focusNode: _focusNode,
              enabled: !_isSubmitting,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(_codeLength),
              ],
              maxLength: _codeLength,
              showCursor: false,
              enableInteractiveSelection: false,
              onChanged: _onCodeChanged,
              onSubmitted: (_) => _submit(),
              style: const TextStyle(color: AppColors.transparent),
              decoration: const InputDecoration(
                counterText: '',
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCodeCell({required String digit, required bool isActive}) {
    final borderColor = _hasCodeError
        ? AppColors.anomali
        : isActive
        ? AppColors.blue
        : AppColors.border;
    final borderWidth = isActive || _hasCodeError ? 1.6 : 1.0;

    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: Text(
          digit,
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: AppColors.black87,
          ),
        ),
      ),
    );
  }

  Widget _buildResendButton() {
    final canResend =
        _secondsUntilResend == 0 && !_isResending && !_isSubmitting;

    return TextButton(
      onPressed: canResend ? _resend : null,
      style: _textButtonStyle(),
      child: Text.rich(
        TextSpan(
          text: 'Tidak menerima kode? ',
          children: [
            if (_isResending)
              const TextSpan(text: 'Mengirim ulang...')
            else if (_secondsUntilResend > 0)
              TextSpan(
                text:
                    'Kirim ulang dalam ${_formatSeconds(_secondsUntilResend)}',
              )
            else
              const TextSpan(
                text: 'Kirim ulang',
                style: TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        textAlign: TextAlign.center,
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
      disabledBackgroundColor: AppColors.blue.withValues(alpha: 0.35),
      disabledForegroundColor: AppColors.white.withValues(alpha: 0.7),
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
      disabledForegroundColor: AppColors.statusGrey,
      textStyle: const TextStyle(
        fontFamily: 'Manrope',
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
