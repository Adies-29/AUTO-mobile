# Tugas: AURI bereaksi terhadap kondisi mobil (sehat, medium, kritis)

File `auri_kondisi.dart` sudah ada di folder shared widgets. Baca dulu:
`auri_kondisi.dart`, `auri_controller.dart`, `floating_ai_companion.dart`, `auri_peek.dart`,
`car_status_provider.dart`, `dtc_model.dart`, `app_providers.dart`, dan layar beranda.

## 1. Tentukan kondisi
Cari aturan sehat / medium / kritis yang **sudah dipakai aplikasi** (di DtcModel, layar
beranda, atau car_status_card). Pakai aturan itu lewat satu fungsi
`KondisiMobil kondisiDari(CarStatusProvider s)`, jangan buat aturan kedua.
- `s.isConnected == false` berarti `belumTerhubung`
- Kalau aturannya tidak ditemukan, **berhenti dan tanya saya**. Jangan mengarang batasnya.

## 2. Sambungkan
- Buat satu `AuriKondisi(auri)` di sebelah `AuriController`.
- Pasang satu listener ke `CarStatusProvider`:
  `auriKondisi.perbarui(kondisiDari(carStatus));`
  Panggil juga sekali saat pertama dipasang. Lepas listener saat dispose.
  Jangan panggil dari dalam `build`.

## 3. Tampilkan penanda
- `FloatingAiCompanion`: tambah parameter `kondisi`, lalu bungkus AuriCharacter di
  `_buildButton` dengan `AuriBadge(kondisi: ..., child: ...)`.
- Saat tersembunyi: bungkus `AuriPeek` dengan `AuriBadge`, alignment
  `_onRight ? Alignment.topLeft : Alignment.topRight` (sisi dalam layar).
- Layar chat: bungkus `AuriCharacter` dengan `AuriBadge` juga.

## Batasan
Jangan ubah logika diagnostik, OBD, atau AI. Jangan tambah package.

## Verifikasi
Jalankan `flutter analyze`. Uji tiga kondisi: sehat (senang, penanda hijau), medium
(bingung, penanda kuning), kritis (mata merah lalu melambai, penanda merah berkedip).
Pastikan reaksi tidak terulang selama kondisinya sama, dan penanda hilang saat terputus.
Laporkan aturan kondisi yang kamu pakai dan dari file mana.