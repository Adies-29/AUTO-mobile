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
    required this.isWifi,
    required this.ip,
    required this.port,
    required this.protocol,
  });

  final bool isWifi;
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
  int _selectedIndex = 1;
  String? _selectedProtocol = 'Auto';

  late final TextEditingController _ipController;
  late final TextEditingController _portController;

  @override
  void initState() {
    super.initState();
    final settings = context.read<ObdConnectionProvider>().settings;
    _ipController = TextEditingController(text: settings.obdIp);
    _portController = TextEditingController(text: settings.obdPort.toString());
    _selectedProtocol = settings.protocol;
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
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

    return Container(
      padding: const EdgeInsets.only(top: 12, left: 24, right: 24, bottom: 24),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SingleChildScrollView(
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
                  icon: const Icon(Icons.arrow_back, color: AppColors.black),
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
                  icon: const Icon(Icons.info_outline, color: AppColors.black),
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

            // Ikon Bluetooth & Wifi
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.bluetooth,
                  size: 32,
                  color: _selectedIndex == 0 ? Colors.black : Colors.grey[400],
                ),
                const SizedBox(width: 16),
                Row(
                  children: List.generate(
                    4,
                    (index) => Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _selectedIndex == 1
                            ? Colors.black
                            : Colors.grey[400],
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Icon(
                  Icons.wifi,
                  size: 32,
                  color: _selectedIndex == 1 ? Colors.black : Colors.grey[400],
                ),
              ],
            ),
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

            // Teks Petunjuk Koneksi (Disesuaikan dengan Figma)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Silahkan pilih jenis Koneksi OBD II',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF6B6B6B),
                  fontFamily: 'Manrope',
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Toggle / Segmented Control
            Container(
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildToggleButton(
                      text: 'Bluetooth',
                      isSelected: _selectedIndex == 0,
                      onTap: () => setState(() => _selectedIndex = 0),
                    ),
                  ),
                  Expanded(
                    child: _buildToggleButton(
                      text: 'Wi-Fi',
                      isSelected: _selectedIndex == 1,
                      onTap: () => setState(() => _selectedIndex = 1),
                    ),
                  ),
                ],
              ),
            ),

            // BAGIAN PROTOKOL
            if (_selectedIndex != -1) ...[
              const SizedBox(height: 20),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Protokol',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B6B6B),
                    fontFamily: 'Manrope',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: _openProtocolSheet,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Jenis Protokol',
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: 'Manrope',
                          color: Colors.black87,
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            _selectedProtocol ?? 'Pilih',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF4599FE),
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Manrope',
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.keyboard_arrow_down,
                            size: 20,
                            color: Color(0xFF4599FE),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // BAGIAN PENGATURAN WI-FI
            if (_selectedIndex == 1) ...[
              const SizedBox(height: 20),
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
              _buildCustomTextField(
                label: 'Alamat IP adaptor',
                controller: _ipController,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              _buildCustomTextField(
                label: 'Port IP Adaptor',
                controller: _portController,
                keyboardType: TextInputType.number,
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
            ],

            const SizedBox(height: 24),

            // TOMBOL HUBUNGKAN
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _selectedIndex == -1
                    ? null
                    : () async {
                        if (!isLoggedIn) {
                          await openLoginScreen(context);
                          return;
                        }

                        if (_selectedIndex == 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Saat ini koneksi Bluetooth belum aktif. Silakan gunakan mode Wi-Fi (ELM327 TCP).',
                              ),
                            ),
                          );
                          return;
                        }

                        final ip = _ipController.text.trim();
                        final port =
                            int.tryParse(_portController.text.trim()) ?? 35000;
                        Navigator.pop(
                          context,
                          PilihanKoneksiResult(
                            isWifi: true,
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
    );
  }

  Widget _buildCustomTextField({
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(
        fontSize: 14,
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 12, color: Colors.grey),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.black, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildToggleButton({
    required String text,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected ? Colors.black : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(
          text,
          style: TextStyle(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            color: isSelected ? Colors.white : Colors.grey[600],
            fontSize: 14,
            fontFamily: 'Manrope',
          ),
        ),
      ),
    );
  }
}
