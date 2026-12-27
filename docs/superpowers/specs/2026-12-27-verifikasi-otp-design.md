# Verifikasi OTP setelah daftar email — Design

Tanggal: 2026-12-27
Ukuran: perubahan kecil

## Yang diinginkan

Setelah "Buat Akun" berhasil, pengguna masuk ke layar verifikasi OTP 6 digit yang
dikirim ke emailnya. Verifikasi sukses langsung login dan kembali ke beranda.
Tampilan menyatu dengan layar auth lain (belum ada desain Figma).

## Kenapa

Backend sudah mewajibkan verifikasi email:

- `POST /api/v1/auth/register` → `{ email, message }`, tanpa token. OTP 6 digit,
  berlaku 5 menit, maksimal 5 percobaan salah.
- `POST /api/v1/auth/verify-email` `{ email, code }` → `{ accessToken, user }`.
  Gagal: 400 "Kode OTP salah" / "Kode OTP tidak ditemukan atau sudah kedaluwarsa" /
  "Terlalu banyak percobaan, minta kode OTP baru"; 400 "Email sudah diverifikasi,
  silakan login"; 404 "Email … belum terdaftar".
- `POST /api/v1/auth/resend-otp` `{ email }` → `{ email, message }`; gagal 429
  "Tunggu 60 detik sebelum meminta kode baru".
- `POST /api/v1/auth/login` → 403 `EMAIL_NOT_VERIFIED` untuk akun belum terverifikasi.

Di aplikasi, `AuthProvider.verifyEmail` dan `resendOtp` sudah cocok dengan kontrak
itu. Yang kurang: `RegisterForm._submit` langsung `popUntil` setelah `register()`
sukses, padahal pengguna belum login. Pengguna berakhir di beranda dalam keadaan
tidak login, tanpa pernah diminta kode.

## Tujuan

- Layar verifikasi OTP 6 digit dengan tampilan yang selaras `LoginScreen`/`RegisterScreen`.
- Alur daftar: Daftar → kode dikirim → verifikasi → login otomatis → beranda.
- Pengguna yang login ke akun belum terverifikasi (403) diarahkan ke layar OTP yang sama.
- Kirim ulang kode dengan hitung mundur 60 detik dan pesan error dari server.

## Bukan tujuan

- OTP reset password (`fotgot_password.dart` tetap dibiarkan kosong/dihapus nanti).
- Perubahan backend, dependency baru, atau perubahan tampilan layar auth lain.
- Auto-fill lintas aplikasi atau deteksi OTP dari email.

## Pendekatan

1. **Layar OTP sendiri (dipilih).** `OtpScreen` dibuka lewat `pushReplacement` dari
   `RegisterForm` (dan dari `LoginForm` saat 403), email dioper lewat constructor.
   Bisa dipakai ulang, tidak membawa password ke layar verifikasi, tombol kembali jelas.
2. **Langkah ke-3 di wizard `RegisterForm` (ditolak).** Akun sudah dibuat setelah
   langkah 2, jadi "Kembali" ke langkah password janggal (kirim ulang "Buat Akun" → 409);
   password tetap di memori selama verifikasi; tidak bisa dipakai untuk login 403.

## Rencana desain

### Token (memakai `AppColors` yang ada, tanpa token baru)

- Kanvas: `black` #000000; teks utama: `white` #FFFFFF; teks redup: `statusGrey` #9E9E9E.
- Aksi & fokus: `blue` #4599FE; sel kode: `surface` #FFFFFF dengan garis `border` #EEEEEE;
  error: `anomali` #FF3700; digit: `black87`.
- Bentuk: radius sel 14 (sama dengan `AppTextField`), tombol stadium tinggi 48
  (`AppSpacing.buttonHeight`), jarak layar 24 (`AppSpacing.screenPadding`).

### Tipografi

Manrope saja, sama seperti layar lain: judul 28/w700 (via `AuthHeader`), subjudul 14/w400
`statusGrey`, digit OTP 24/w700, tombol 16/w700, baris kirim ulang 13/w600.

### Layout

Kerangka sama dengan `LoginScreen`: `SafeArea` → `SingleChildScrollView` (padding
horizontal 24) → `ConstrainedBox` minHeight ±90% layar → kolom rata tengah:
`AutoLogo` → 24 → `AuthHeader` → 28 → enam sel kode → 20 → tombol biru → 8 → baris
kirim ulang → 8 → tautan kembali.

```
┌────────────────────────────────────┐
│              ( AUTO )              │
│                                    │
│          Verifikasi Email          │
│  Masukkan 6 digit kode yang        │
│  dikirim ke nama@email.com         │
│                                    │
│  ┌─────┐┌─────┐┌─────┐┌─────┐┌───  │
│  │  4  ││  8  ││  1  ││     ││     │
│  └─────┘└─────┘└─────┘└─────┘└───  │
│                                    │
│  (          Verifikasi         )   │
│                                    │
│  Tidak menerima kode? Kirim ulang  │
│                                    │
│  ← Kembali ke Login                │
└────────────────────────────────────┘
```

Fokus di satu tempat: enam sel kode — satu-satunya elemen putih besar di layar hitam,
terisi berurutan dari kiri, sel aktif bergaris `blue` 1.6, sel error bergaris `anomali`.
Sisanya ikut pola auth yang sudah ada, tanpa dekorasi tambahan.

### Copy

- Judul: `Verifikasi Email`
- Subjudul: `Masukkan 6 digit kode yang dikirim ke {email}`
- Tombol: `Verifikasi`
- Kirim ulang (menunggu): `Tidak menerima kode? Kirim ulang dalam 0:59` (redup, tidak bisa ditekan)
- Kirim ulang (siap): `Tidak menerima kode? Kirim ulang` — "Kirim ulang" putih/w700, pola sama dengan "Sudah punya akun? Login"
- Kembali: `Kembali ke Login` dengan ikon `arrow_back_rounded`

## Perilaku

- **Input:** satu `TextField` tersembunyi di balik sel (kontroler tunggal, `maxLength: 6`,
  `TextInputType.number`, `FilteringTextInputFormatter.digitsOnly`, counter disembunyikan,
  `autofillHints: [AutofillHints.oneTimeCode]`). Mengetuk area sel memfokuskan field.
  Sel menampilkan digit dari kode yang sama, jadi tempel (paste) dan hapus ikut benar.
- **Kirim:** otomatis saat digit ke-6 masuk, dan lewat tombol `Verifikasi` (aktif hanya
  bila 6 digit lengkap dan tidak sedang mengirim). Selama mengirim tombol menampilkan
  spinner, input dikunci. Penjaga `_isSubmitting` mencegah kirim ganda.
- **Sukses:** `AuthProvider.verifyEmail` sudah menyimpan token dan menandai login.
  Layar memanggil `fetchVehicles()` tanpa menunggu, lalu `Navigator.pop(context, true)`
  ke beranda (lihat catatan navigasi di bawah).
- **Gagal verifikasi:** pesan dari server ditampilkan di banner error bergaya
  `RegisterForm` di atas sel; digit dikosongkan dan fokus dikembalikan ke sel pertama.
- **Kirim ulang:** hitung mundur 60 detik dimulai saat layar dibuka. Saat mencapai 0,
  tautan aktif; menekannya memanggil `resendOtp(email)`. Sukses → SnackBar
  "Kode OTP baru telah dikirim ke email" dan hitung mundur mulai lagi dari 60. Gagal →
  pesan server di banner; bila 429, hitung mundur direset ke 60. Timer dibatalkan di
  `dispose`; semua callback memeriksa `mounted`.
- **Kembali:** `Kembali ke Login` → `pushReplacement(LoginScreen())`. Tombol back sistem
  dibiarkan default (kembali ke route sebelumnya).
- **Login 403:** di `LoginForm._submit`, `ApiException` dengan `statusCode == 403`
  diarahkan ke `OtpScreen(email: ...)` lewat `pushReplacement`, bukan banner error.

### Navigasi

- Daftar dari Login: `[Home, Login]` → Register (`pushReplacement`) → OTP (`pushReplacement`)
  = `[Home, OTP]` → verifikasi sukses `pop(true)` = `[Home]`.
- Daftar dari menu beranda: `[Home, Register]` → OTP = `[Home, OTP]` → `pop(true)` = `[Home]`.
- Login 403: `[Home, Login]` → OTP = `[Home, OTP]` → `pop(true)` = `[Home]`.

`fetchVehicles()` pindah dari `RegisterForm._submit` ke langkah sukses di `OtpScreen`.

## File yang tersentuh

- Baru: `lib/features/auth/screens/otp_screen.dart` (layar + widget sel kode privat di file yang sama).
- Ubah: `lib/features/auth/widgets/register_form.dart` — setelah `register()` sukses,
  `pushReplacement` ke `OtpScreen(email: ...)`; hapus `fetchVehicles()` dan `popUntil` dari sini.
- Ubah: `lib/features/auth/widgets/login_form.dart` — cabang 403 mengarah ke `OtpScreen`.
- Baru: `test/features/auth/otp_screen_test.dart` — uji widget kecil dengan `AuthProvider`
  palsu: kode 6 digit memanggil `verifyEmail` dengan email & kode benar, tombol kirim ulang
  nonaktif selama hitung mundur lalu memanggil `resendOtp` setelah 60 detik.

## Yang diserahkan ke builder

- Nama file/privat widget dan cara menata `TextField` di balik sel.
- Format hitung mundur `0:59` dan reset saat 429.
- Verifikasi manual: `flutter analyze`, `flutter test`, jalankan alur daftar dengan backend nyata.
