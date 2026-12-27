import 'package:flutter/material.dart';

class Langkah {
  final String title;
  final String desc;
  final String detail;
  final List<String> images;

  Langkah({
    required this.title,
    required this.desc,
    required this.detail,
    required this.images,
  });
}

class DialogCaraMenghubungkan extends StatefulWidget {
  const DialogCaraMenghubungkan({super.key});

  @override
  State<DialogCaraMenghubungkan> createState() =>
      _DialogCaraMenghubungkanState();
}

class _DialogCaraMenghubungkanState extends State<DialogCaraMenghubungkan> {
  int _expandedIndex = -1;

  final List<Langkah> _langkahWifi = [
    Langkah(
      title: 'Langkah 1',
      desc: 'Hubungkan adaptor OBD ke mobil',
      detail: 'Port OBD-II biasanya terletak di bawah dashboard. Untuk mobil tertentu, lokasinya bisa berbeda.',
      images: ['assets/images/car.png', 'assets/images/avanza.png'],
    ),
    Langkah(
      title: 'Langkah 2',
      desc: 'Sambungkan ponsel ke Wi-Fi OBD',
      detail: 'Buka pengaturan Wi-Fi ponsel, pilih jaringan milik adaptor OBD, lalu sambungkan.',
      images: ['assets/images/car.png', 'assets/images/avanza.png'],
    ),
    Langkah(
      title: 'Langkah 3',
      desc: 'Buka aplikasi AUTO',
      detail: 'Pastikan ponsel sudah terhubung ke jaringan Wi-Fi adaptor sebelum memulai koneksi.',
      images: ['assets/images/car.png', 'assets/images/car.png'],
    ),
    Langkah(
      title: 'Langkah 4',
      desc: 'Pilih mobil aktif',
      detail: 'Di layar Home, pilih mobil yang akan dihubungkan.',
      images: ['assets/images/car.png', 'assets/images/car.png'],
    ),
    Langkah(
      title: 'Langkah 5',
      desc: 'Hubungkan adaptor melalui Wi-Fi',
      detail: 'Di layar Home, tekan tombol Hubungkan. Jika diperlukan, masukkan alamat IP dan port adaptor. Default ELM327 Wi-Fi adalah 192.168.0.10 dengan port 35000.',
      images: ['assets/images/car.png', 'assets/images/car.png'],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    // 👇 Ganti Dialog menjadi Scaffold 👇
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, size: 24, color: Colors.black),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Cara menghubungkan',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFamily: 'Manrope',
            color: Colors.black,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              itemCount: _langkahWifi.length,
              itemBuilder: (context, index) {
                final item = _langkahWifi[index];
                final isExpanded = _expandedIndex == index;

                return Column(
                  children: [
                    InkWell(
                      onTap: () => setState(() {
                        _expandedIndex = isExpanded ? -1 : index;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: const TextStyle(
                                      color: Colors.blue,
                                      fontSize: 14,
                                      fontFamily: 'Manrope',
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.desc,
                                    style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 14,
                                      fontFamily: 'Manrope',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              isExpanded
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              // 👇 Perbaikan typo AppColors.black87 menjadi Colors.black87 👇
                              color: Colors.black87,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // === KONTEN DETAIL ===
                    if (isExpanded)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.detail,
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 14,
                                color: Colors.black,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 12),
                            // Images
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: item.images.map((imagePath) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.asset(
                                        imagePath,
                                        height: 200,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const Divider(
                              height: 32,
                            ), // Tambahkan garis pembatas di bawah detail
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
