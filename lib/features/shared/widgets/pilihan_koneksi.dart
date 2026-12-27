import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/auth/screens/login_screen.dart';
import 'package:auto/features/shared/widgets/obd_config_sheet.dart';

import '../../home/widgets/dialog_cara_menghubungkan.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'protokol.dart';

import 'package:auto/features/settings/widgets/dialog_tambah_mobil.dart';

class PilihanKoneksiResult {
  const PilihanKoneksiResult({
    required this.ip,
    required this.port,
    required this.protocol,
  });

  final String ip;
  final int port;
  final String protocol;
}

class PilihanKoneksiSheet extends StatefulWidget {
  const PilihanKoneksiSheet({super.key});

  @override
  State<PilihanKoneksiSheet> createState() => _PilihanKoneksiSheetState();
}

class _PilihanKoneksiSheetState extends State<PilihanKoneksiSheet> {
  String? _selectedProtocol = 'Auto';

  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late final FocusNode _ipFocusNode;
  late final FocusNode _portFocusNode;
  // key di TextField supaya bisa pindah ke kartu tanpa kehilangan fokus
  final GlobalKey _ipFieldKey = GlobalKey();
  final GlobalKey _portFieldKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final settings = context.read<ObdConnectionProvider>().settings;
    _ipController = TextEditingController(text: settings.obdIp);
    _portController = TextEditingController(text: settings.obdPort.toString());
    _ipFocusNode = FocusNode();
    _portFocusNode = FocusNode();
    _ipFocusNode.addListener(_onFocusChanged);
    _portFocusNode.addListener(_onFocusChanged);
    _selectedProtocol = settings.protocol;
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ipFocusNode.removeListener(_onFocusChanged);
    _portFocusNode.removeListener(_onFocusChanged);
    _ipController.dispose();
    _portController.dispose();
    _ipFocusNode.dispose();
    _portFocusNode.dispose();
    super.dispose();
  }

  Future<void> _openProtocolSheet() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ProtokolSheet(currentProtocol: _selectedProtocol),
    );

    if (result != null) {
      setState(() {
        _selectedProtocol = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = context.watch<AuthProvider>().isLoggedIn;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    final keyboardOpen = keyboardInset > 0;
    final floatIp = keyboardOpen && _ipFocusNode.hasFocus;
    final floatPort = keyboardOpen && _portFocusNode.hasFocus;
    final isFloating = floatIp || floatPort;
    // ikut membesar kalau ukuran teks HP diperbesar
    final textFactor = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardHeight = 76.0 * (textFactor < 1 ? 1 : textFactor);

    return Container(
      padding: const EdgeInsets.only(top: 12, left: 24, right: 24, bottom: 24),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: keyboardOpen ? keyboardInset + 24 : 0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Indicator Bar
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),

                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back,
                        color: AppColors.black,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Text(
                      'Koneksi',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Manrope',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.info_outline,
                        color: AppColors.black,
                      ),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => DialogCaraMenghubungkan(),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                const Icon(Icons.wifi, size: 32, color: AppColors.black),
                const SizedBox(height: 24),

                // 👇 TAMBAHAN BARU: Teks dan Tombol Tambah Mobil 👇
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Tambahkan Mobil anda terlebih dahulu',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.black87,
                      fontWeight: FontWeight.w500,
                      fontFamily: 'Manrope',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    // Navigasi ke halaman DialogTambahMobil
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const DialogTambahMobil(),
                      ),
                    );
                  },
                  child: Container(
                    height: 48,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7), // Warna abu-abu terang
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Tambahkan Mobil Anda +',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                        fontFamily: 'Manrope',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Pengaturan Wi-Fi',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Manrope',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // selagi naik, tempatnya diisi salinan tak terlihat agar tidak bergeser
                if (floatIp)
                  _buildPlaceholder('Alamat IP adaptor')
                else
                  _buildCustomTextField(
                    fieldKey: _ipFieldKey,
                    label: 'Alamat IP adaptor',
                    controller: _ipController,
                    focusNode: _ipFocusNode,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _portFocusNode.requestFocus(),
                  ),
                const SizedBox(height: 12),
                if (floatPort)
                  _buildPlaceholder('Port IP Adaptor')
                else
                  _buildCustomTextField(
                    fieldKey: _portFieldKey,
                    label: 'Port IP Adaptor',
                    controller: _portController,
                    focusNode: _portFocusNode,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _portFocusNode.unfocus(),
                  ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Default ELM327 Wi-Fi: 192.168.0.10 : 35000\nGunakan pengaturan lanjut untuk URL Backend & Dual-Network.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF6B6B6B),
                          height: 1.5,
                          fontFamily: 'Manrope',
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => ObdConfigSheet.show(context),
                      child: const Text(
                        'Backend & Log',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'Manrope',
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // TOMBOL HUBUNGKAN
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () async {
                      if (!isLoggedIn) {
                        await openLoginScreen(context);
                        return;
                      }

                      final ip = _ipController.text.trim();
                      final port =
                          int.tryParse(_portController.text.trim()) ?? 35000;
                      Navigator.pop(
                        context,
                        PilihanKoneksiResult(
                          ip: ip.isEmpty ? '192.168.0.10' : ip,
                          port: port,
                          protocol: _selectedProtocol ?? 'Auto',
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      disabledBackgroundColor: Colors.grey[300],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      isLoggedIn
                          ? 'Hubungkan'
                          : 'Login terlebih dahulu sebelum menghubungkan',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Manrope',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          if (isFloating) ...[
            // latar memudar, ketuk untuk menutup keyboard
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => FocusScope.of(context).unfocus(),
                child: ColoredBox(color: AppColors.white.withOpacity(0.88)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: keyboardInset + 12,
              child: floatIp
                  ? _buildIpCard(cardHeight)
                  : _buildPortCard(cardHeight),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildIpCard(double height) {
    return _buildInputCard(
      fieldKey: _ipFieldKey,
      height: height,
      label: 'Alamat IP adaptor',
      controller: _ipController,
      focusNode: _ipFocusNode,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      onSubmitted: (_) => _portFocusNode.requestFocus(),
    );
  }

  Widget _buildPortCard(double height) {
    return _buildInputCard(
      fieldKey: _portFieldKey,
      height: height,
      label: 'Port IP Adaptor',
      controller: _portController,
      focusNode: _portFocusNode,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _portFocusNode.unfocus(),
    );
  }

  Widget _buildInputCard({
    required Key fieldKey,
    required double height,
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    required TextInputType keyboardType,
    required TextInputAction textInputAction,
    required ValueChanged<String> onSubmitted,
  }) {
    final focused = focusNode.hasFocus;
    return GestureDetector(
      // seluruh kartu bisa diketuk, bukan hanya teksnya
      onTap: focusNode.requestFocus,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: focused ? Colors.black : const Color(0xFFE6E6EC),
            width: focused ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.14),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF6B6B6B),
                      fontFamily: 'Manrope',
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    key: fieldKey,
                    controller: controller,
                    focusNode: focusNode,
                    keyboardType: keyboardType,
                    textInputAction: textInputAction,
                    onSubmitted: onSubmitted,
                    cursorColor: Colors.black,
                    style: const TextStyle(
                      fontSize: 16,
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration.collapsed(hintText: ''),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomTextField({
    Key? fieldKey,
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      style: const TextStyle(
        fontSize: 14,
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w600,
      ),
      decoration: _fieldDecoration(label),
    );
  }

  InputDecoration _fieldDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12, color: Colors.grey),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.black, width: 1.5),
      ),
    );
  }

  Widget _buildPlaceholder(String label) {
    return Visibility(
      visible: false,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: ExcludeFocus(
        child: TextField(
          style: const TextStyle(
            fontSize: 14,
            fontFamily: 'Manrope',
            fontWeight: FontWeight.w600,
          ),
          decoration: _fieldDecoration(label),
        ),
      ),
    );
  }
}
