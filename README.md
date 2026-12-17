# Upkeep

**Aplikasi pelaporan dan penanganan kerusakan fasilitas kampus.**

Upkeep adalah aplikasi web berbasis PHP dan MySQL untuk melaporkan kerusakan
sarana kampus (AC, listrik, jaringan, furnitur, kebersihan, dan lain-lain),
memantau status penanganannya, serta merekap laporan untuk pengelola sarana
dan prasarana.

Repository: <https://github.com/RedzyIN/upkeep>

---

## 1. Tujuan Aplikasi

- Menyatukan laporan kerusakan fasilitas yang sebelumnya tersebar di chat
  atau kertas ke satu tempat.
- Memberi pelapor gambaran yang jelas: laporan diterima, sedang diproses,
  atau sudah selesai.
- Memberi administrator sarana prasarana daftar pekerjaan, riwayat
  penanganan, serta rekap untuk evaluasi.

## 2. Fitur yang Sudah Berfungsi

Fitur di bawah ini sudah dijalankan dan diuji end-to-end dengan PHP dan
MySQL (lihat bagian [Pengujian](#11-pengujian)).

**Autentikasi dan akun**

- Registrasi dengan validasi server (nama, email, tipe pengguna,
  NIM/NIDN/NIP, fakultas/jurusan atau unit kerja, password + konfirmasi).
- Password disimpan dengan `password_hash()` (bcrypt) dan diverifikasi
  dengan `password_verify()`.
- Login memakai PDO prepared statement, `session_regenerate_id(true)`,
  dan session dengan `id`, `nama`, `email`, `role`.
- Cookie session memakai `HttpOnly`, `SameSite=Lax`, `Secure` saat HTTPS,
  dan `session.use_strict_mode`.
- Percobaan login gagal dibatasi 5 kali per kombinasi email+IP dalam
  15 menit. Data disimpan di tabel `login_attempts`, sehingga membuat
  session baru tidak melewati pembatasan.
- Logout hanya melalui POST dengan CSRF; session dan cookie dihapus.
- Perubahan profil (nama, email) dengan pengecekan email duplikat.
- Ganti password dengan verifikasi password lama.

**Hak akses**

- Pengguna biasa hanya melihat laporan miliknya sendiri.
- Administrator melihat semua laporan, mengelola kategori/lokasi, dan
  mengubah status laporan.
- Halaman privat memanggil `wajibLogin()`; halaman admin memanggil
  `wajibAdmin()`. Pemeriksaan dilakukan di server, bukan hanya menu.
- Foto laporan hanya dilayani lewat `dashboard/foto.php` setelah cek login,
  kepemilikan laporan, dan role. Administrator boleh mengakses semua foto;
  pelapor hanya foto laporannya sendiri.
- Mode preview (`data/dummy.php`, `?as=admin`) sudah dinonaktifkan;
  dashboard memakai session dan data database sebenarnya.

**Laporan**

- Membuat laporan dengan foto (JPG/PNG/WebP, maks. 2 MB, divalidasi dari
  isi file dan diganti nama dengan aman).
- Daftar laporan dengan pencarian, filter status/prioritas/kategori, dan
  pagination.
- Peringatan laporan serupa (kategori + lokasi sama) melalui
  `dashboard/cek_serupa.php`.
- Edit laporan oleh pelapor selama status masih `dilaporkan`.
- Batalkan/hapus laporan (pelapor hanya saat `dilaporkan`; admin kapan saja).
- Halaman detail laporan (`dashboard/detail.php`): identitas laporan,
  deskripsi, pelapor, kategori, lokasi, prioritas, tanggal, status, foto,
  catatan administrator, foto hasil perbaikan, dan timeline status.
- Administrator mengubah status, menulis catatan penanganan, dan
  mengunggah foto hasil perbaikan. Perubahan `laporan` + `riwayat_status`
  disimpan dalam satu transaksi, dan pelaku perubahan dicatat.

**Dashboard dan rekap**

- Kartu ringkasan, grafik laporan 6 bulan terakhir, donut status.
- Khusus admin: laporan per kategori, 5 lokasi tersering, kinerja
  penanganan (rata-rata hari selesai, jumlah terlambat), daftar "perlu
  perhatian".
- Rekap per periode dengan export Excel (SheetJS) dan PDF (jsPDF) yang
  dijalankan di browser.
- Import kategori/lokasi dari file Excel `.xlsx` dengan satu kolom
  bernama `Nama` (template disediakan; baris kosong, duplikat, atau nama
  terlalu panjang dilewati). CSV tidak didukung.

**Status layanan publik**

- `status_api.php` mengirim agregat jumlah laporan untuk halaman utama
  tanpa membocorkan lokasi, pelapor, atau isi laporan.

## 3. Teknologi

| Bagian | Teknologi |
|---|---|
| Backend | PHP 8 (procedural, PDO) |
| Database | MySQL 8 / MariaDB 10.4+ |
| Frontend | HTML, Tailwind CSS (CDN), JavaScript vanilla |
| Grafik | ApexCharts (CDN) |
| Export | SheetJS dan jsPDF (CDN, sisi browser) |
| Ikon | Lucide (CDN) |

Tidak ada framework PHP atau proses build. Semua halaman dijalankan
langsung oleh Apache/Nginx atau `php -S`.

## 4. Struktur Direktori Penting

```text
upkeep/
├── index.php                  # Landing page + status layanan
├── init.php                   # session, BASE_URL, koneksi, auto-load includes/
├── .htaccess                  # Proteksi berlapis file internal (Require, mod_alias, mod_rewrite)
├── router.php                 # Router php -S: blokir uploads/, file/folder internal, probe uji
├── koneksi.example.php        # Template konfigurasi database (di-commit)
├── koneksi.uji.php            # Koneksi mode pengujian (ter-track)
├── koneksi.php                # Konfigurasi lokal (TIDAK di-commit)
├── config.local.php           # Opsional, override konfigurasi (TIDAK di-commit)
├── database.sql               # Skema database saja (aman dijalankan ulang)
├── seeds/demo.sql             # Seed demo (dimuat via tools/seed_demo.php)
├── migrations/                # Migrasi aman untuk database yang sudah ada
├── tools/create_admin.php     # Pembuatan akun administrator lewat CLI
├── tools/seed_demo.php        # Seeding demo tervalidasi (database demo/uji kosong)
├── includes/
│   ├── auth.php               # userLogin, loginUser, rate limit, wajibLogin
│   ├── functions.php          # e(), redirect, flash, CSRF, URL & validasi foto
│   ├── session_security.php   # Cookie session: HttpOnly, SameSite, Secure
│   ├── upload.php             # Validasi & penyimpanan foto
│   ├── data_dashboard.php     # Query dashboard
│   └── data_rekap.php         # Query rekap
├── auth/
│   ├── login.php
│   └── register.php
├── dashboard/
│   ├── dashboard.php          # Ringkasan + grafik
│   ├── laporan.php            # Daftar, cari, filter, pagination
│   ├── tambah_laporan.php
│   ├── detail.php             # Detail + timeline + kelola status
│   ├── edit.php  hapus.php
│   ├── foto.php               # Endpoint foto dengan cek login & hak akses
│   ├── kategori.php  lokasi.php
│   ├── import.php  rekap.php
│   ├── profil.php  logout.php
│   ├── cek_serupa.php         # JSON laporan serupa
│   └── riwayat_status_api.php # JSON timeline
├── assets/favicon.svg         # Favicon aplikasi
├── assets/js/                 # JavaScript per halaman
├── deploy/
│   └── apache-upkeep.conf.example # Contoh vhost Apache 2.4 produksi (HTTPS)
├── docs/                      # docs/.htaccess menolak akses web; berisi screenshots/
├── data/                      # data_unm.php (fakultas/jurusan), dummy.php (nonaktif)
├── uploads/                   # Foto unggahan (akses langsung ditolak via .htaccess)
├── uploads_test/              # Foto pengujian + .htaccess pelindung (isi diabaikan Git)
├── tests/                     # Uji end-to-end, Apache, HTTPS, reset & uji instalasi DB
│   ├── .htaccess              # Folder internal ditolak (Require all denied)
│   ├── e2e.sh
│   ├── apache_upload_test.sh
│   ├── https_secure_cookie_test.sh
│   ├── db_install_test.sh
│   ├── reset_database.sh
│   ├── password_input_test.php
│   ├── session_security_test.php
│   └── browser/               # Uji browser Playwright + harness isolasi
│       ├── harness.js         # Validasi target + server uji milik harness (REV-012)
│       ├── isolation_test.js  # Kontrol negatif isolasi browser test
│       ├── flow.js  responsive.js  screenshots.js
├── migrations/.htaccess       # Folder internal ditolak
├── seeds/.htaccess            # Folder internal ditolak
├── tools/.htaccess            # Folder internal ditolak
```

## 5. Persyaratan

- PHP **8.0+** (diuji pada PHP 8.3.37) dengan ekstensi:
  `pdo_mysql`, `fileinfo`, `mbstring`, `session`.
- MySQL **8.x** (diuji 8.4.3) atau MariaDB **10.4+**.
- Untuk pengujian otomatis: `bash`, `curl`, dan klien `mysql`.
- Untuk uji browser (opsional): Node.js 18+, Playwright, paket `xlsx`, dan Chrome/Chromium.
- Untuk uji HTTPS lokal (opsional): Apache dengan `mod_ssl` dan `openssl`.
- Apache (XAMPP/Laragon) atau web server lain. Untuk pengembangan cepat,
  `php -S` juga cukup.
- Browser modern untuk Tailwind, ApexCharts, dan export.

## 6. Konfigurasi Database

Konfigurasi dibaca berurutan (yang terakhir menimpa):

1. Default lokal di `koneksi.php` (`127.0.0.1:3306`, user `root`, tanpa password).
2. Environment variable: `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASS`.
3. File `config.local.php` (opsional) yang mengembalikan array.
4. Nilai yang ditulis langsung di `koneksi.php`.

Langkah:

```bash
# 1. Salin template
cp koneksi.example.php koneksi.php

# 2. Sesuaikan host/port/nama database/user/password (atau pakai config.local.php)
```

Contoh `config.local.php`:

```php
<?php
return [
    "host" => "127.0.0.1",
    "port" => "3306",
    "name" => "db_upkeep",
    "user" => "root",
    "pass" => "",
];
```

Catatan:

- `koneksi.php`, `config.local.php`, dan `.env` **diabaikan Git**; jangan
  pernah menaruh kredensial asli di repository.
- Koneksi memakai PDO dengan `ERRMODE_EXCEPTION`, `utf8mb4`, dan
  `EMULATE_PREPARES = false`.
- Mode pengujian (`UPKEEP_TESTING=1`) selalu memakai `koneksi.uji.php` yang
  ter-track (bukan `koneksi.php` lokal), mengabaikan `config.local.php`, hanya
  mengizinkan host lokal dan database `db_upkeep_test`, serta menyimpan foto
  ke `uploads_test/`. Lihat bagian [11. Pengujian](#11-pengujian).
- Pesan gagal koneksi hanya menampilkan instruksi umum; detail teknis masuk
  log server.

### Instalasi database baru

```bash
mysql -u root -p < database.sql
```

Atau lewat phpMyAdmin → tab **Import** → pilih `database.sql`.

Catatan keamanan instalasi:

- `database.sql` hanya berisi skema. File ini tidak memakai `DROP TABLE`
  dan aman dijalankan ulang; data yang sudah ada tetap tersimpan.
- `database.sql` tidak membuat akun demo. Buat administrator pertama lewat
  CLI. Password diminta interaktif dengan input tersembunyi (Windows memakai
  PowerShell `Read-Host -AsSecureString`; bila penyembunyian tidak tersedia,
  proses berhenti dengan exit code 2 dan instruksi jelas). Password disimpan
  sebagai hash dan tidak ditulis ke layar, log, atau Git:
  ```bash
  php tools/create_admin.php
  ```
- Data demo untuk demonstrasi dan automated testing dipisahkan di
  `seeds/demo.sql` dan hanya boleh dimuat lewat `tools/seed_demo.php`:
  ```bash
  php tools/seed_demo.php --database=db_upkeep_demo
  ```
  `seeds/demo.sql` tidak memilih database sendiri (tanpa `USE`). Tool hanya
  menerima database demo/pengujian yang masih kosong (`db_upkeep_demo`,
  `db_upkeep_test`, `db_upkeep_install_test`) pada host lokal; database
  operasional `db_upkeep` ditolak. Relasi laporan demo dicari berdasarkan
  email pengguna dan nama kategori/lokasi, bukan ID hard-coded.
- Perubahan skema untuk database lama dijalankan lewat file di
  `migrations/`.

### Migrasi database lama

Jika database dibuat sebelum penambahan kolom pelaku pada timeline:

```bash
mysql -u root -p db_upkeep < migrations/2026-12-06_riwayat_status_user_id.sql
```

Migrasi ini menambah `riwayat_status.user_id` (nullable) dan memperlebar
`catatan`, tanpa menghapus data. Aman dijalankan berulang.

Untuk database lama yang belum memiliki tabel rate limiting login:

```bash
mysql -u root -p db_upkeep < migrations/2026-12-16_login_attempts.sql
```

Migrasi ini membuat tabel `login_attempts` tanpa menghapus data dan aman
dijalankan berulang.

## 7. Menjalankan dengan XAMPP

1. Pasang XAMPP, lalu jalankan **Apache** dan **MySQL** dari XAMPP Control Panel.
2. Salin folder proyek ke `C:\xampp\htdocs\upkeep`.
3. Buka <http://localhost/phpmyadmin>, pilih tab **Import**, unggah
   `database.sql`.
4. Salin `koneksi.example.php` menjadi `koneksi.php` di folder proyek.
5. Buat administrator pertama: `php tools/create_admin.php`.
6. Buka <http://localhost/upkeep/index.php>.
7. Masuk lewat <http://localhost/upkeep/auth/login.php>.

Untuk pengembangan tanpa Apache:

```bash
php -S 127.0.0.1:8081 -t . router.php
# buka http://127.0.0.1:8081
```

## 8. Menjalankan dengan Laragon

1. Pasang Laragon (paket PHP 8 dan MySQL 8), lalu **Start All**.
2. Letakkan proyek di `C:\laragon\www\upkeep`.
3. Buka <http://localhost/phpmyadmin> (atau HeidiSQL), import `database.sql`.
4. Salin `koneksi.example.php` menjadi `koneksi.php`.
5. Buat administrator pertama: `php tools/create_admin.php`.
6. Buka <http://upkeep.test> atau <http://localhost/upkeep>.
7. Masuk lewat `/auth/login.php`.

Jika MySQL Laragon memakai port berbeda (mis. 3307), atur di `koneksi.php`
atau `config.local.php`:

```php
return ["host"=>"127.0.0.1","port"=>"3307","name"=>"db_upkeep","user"=>"root","pass"=>""];
```

## 9. Akun Demo dan Role

`database.sql` tidak membuat akun demo. Akun demo hanya tersedia setelah
`seeds/demo.sql` dimuat lewat `tools/seed_demo.php` ke database
demonstrasi/pengujian yang kosong (kredensial demo, bukan kredensial
operasional):

| Role | Email | Password |
|---|---|---|
| Administrator | `admin@kampus.test` | `admin123` |
| Pelapor (mahasiswa) | `mahasiswa@kampus.test` | `user123` |

Untuk instalasi produksi, buat administrator dengan password sendiri lewat
`php tools/create_admin.php`. Password diminta dengan input tersembunyi
(Windows memakai PowerShell), disimpan dengan `password_hash()`, dan tidak
disimpan dalam source code, log, atau Git.

**Role**

- `user` (Pelapor): membuat laporan, melihat/mengedit/membatalkan
  laporannya sendiri sesuai aturan status, mengelola profil.
- `admin` (Administrator): melihat semua laporan, mengubah status, memberi
  catatan dan foto perbaikan, mengelola kategori/lokasi, import, dan rekap.

Role disimpan pada kolom `users.role` dan **tidak** dapat diubah dari form
registrasi (registrasi selalu membuat role `user`).

## 10. Alur Pelaporan dan Status

```text
Pelapor membuat laporan + foto
        ↓
   [dilaporkan]  "Laporan diterima"
        ↓  admin ubah status / beri catatan
   [diproses]     admin menangani
        ↓  admin unggah foto hasil perbaikan
   [selesai]
```

Status yang dipakai (sesuai ENUM database): `dilaporkan`, `diproses`,
`selesai`. Setiap perubahan status (dan setiap catatan baru) menambah baris
di `riwayat_status` beserta waktu dan admin pelakunya. Riwayat lama tidak
dihapus.

Aturan akses:

- Pelapor tidak dapat mengubah status melalui POST langsung; server
  menolak dan mengalihkan kembali ke halaman detail.
- Pelapor hanya dapat mengedit/membatalkan laporan berstatus `dilaporkan`
  dan miliknya sendiri.
- Detail laporan milik pengguna lain tidak dapat dibuka.

## 11. Pengujian

### Lingkungan yang diuji

| Komponen | Nilai |
|---|---|
| PHP CLI | 8.3.37 (Windows, Laragon) |
| Ekstensi PHP | `pdo_mysql`, `fileinfo`, `mbstring`, `session`, `json`, `openssl` |
| Database | MySQL 8.4.3 (instance sementara di `127.0.0.1:3307`) |
| Web server Apache | Apache 2.4.71 (Win64, Laragon) + mod_php PHP 8.3.37, `AllowOverride All` |
| Alat bantu | Git Bash, `curl`, klien `mysql`, `openssl` 3.5.9 |
| Browser | Google Chrome + Playwright 1.66.0, `xlsx` 0.18.5 |
| HTTPS lokal | Apache 2.4.71 + `mod_ssl`, sertifikat self-signed |
| Sintaks PHP | 41 file diperiksa dengan `php -l`, 0 error |

### Pemeriksaan sintaks

```bash
PHP_BIN=php
for f in $(git ls-files '*.php'); do "$PHP_BIN" -l "$f" || exit 1; done
```

### Menyiapkan database pengujian

Pengujian hanya memakai database **`db_upkeep_test`** pada MySQL lokal
(`127.0.0.1`, `localhost`, atau `::1`). Database operasional tidak dipakai.

`tests/e2e.sh` menyiapkan ulang database uji secara otomatis lewat
`tests/reset_database.sh`. Skrip reset hanya berjalan dengan
`UPKEEP_TESTING=1` pada host lokal dan database `db_upkeep_test`, lalu
memuat skema `database.sql` dan seed demo lewat `tools/seed_demo.php`.
Jika ingin menyiapkan manual:

```bash
# HANYA untuk database uji. Jangan jalankan terhadap database operasional.
UPKEEP_TESTING=1 DB_PORT=3307 PHP_BIN=php MYSQL_BIN=mysql bash tests/reset_database.sh
```

Uji keamanan instalasi database (skema idempoten, tanpa demo di produksi,
seed demo tervalidasi, relasi data, migration, guard reset):

```bash
UPKEEP_TESTING=1 PHP_BIN=/path/ke/php MYSQL_BIN=/path/ke/mysql DB_PORT=3307 \
  bash tests/db_install_test.sh
```

Uji input password CLI (input pipa, pilihan Windows/POSIX, fallback aman)
dan konfigurasi cookie session (HttpOnly, SameSite, Secure, strict mode):

```bash
php tests/password_input_test.php
php tests/session_security_test.php
```

Uji perlindungan akses langsung folder `uploads/` dan `uploads_test/`
melalui Apache (`mod_php`) dengan foto nyata yang diunggah lewat Apache:

```bash
HTTPD_BIN=/path/ke/httpd.exe PHP_BIN=/path/ke/php.exe \
MYSQL_BIN=/path/ke/mysql DB_PORT=3307 bash tests/apache_upload_test.sh
```

Skrip membuat konfigurasi Apache sementara (port default `8099`, dapat
diubah lewat `APACHE_TEST_PORT`), memuat `mod_rewrite` dan `mod_alias`, dan
memakai database uji `db_upkeep_test`. Skrip memeriksa: aplikasi berjalan di
Apache, unggah foto nyata ke `uploads_test/`, akses langsung ke `uploads/`
dan `uploads_test/` ditolak (403) termasuk saat sudah login, endpoint foto
mengizinkan pemilik dan admin (200), menolak pengguna lain (403) dan tamu
(302), serta aturan `.htaccess` tetap terpasang setelah cleanup dan
pembuatan ulang folder uji. REV-013: skrip juga memeriksa mod_rewrite/mod_alias
termuat, contoh vhost produksi memakai `AllowOverride All` dan aturan
penolakan, `.htaccess` folder internal terpasang, serta akses langsung (403)
ke `database.sql`, `README.md`, `koneksi.php`, `config.local.php`,
`koneksi.uji.php`, `koneksi.example.php`, `.git/HEAD`, file nyata di
`tests/`, `migrations/`, `seeds/`, `tools/`, `docs/`. Foto nyata di `uploads/`
mode normal diuji pada **salinan proyek terisolasi** di direktori sementara
(bukan folder `uploads/` operasional); isi `uploads/` operasional dibandingkan
sebelum dan sesudah pengujian.

Uji cookie session `Secure` melalui HTTPS nyata (Apache + `mod_ssl`,
sertifikat self-signed, database uji):

```bash
HTTPD_BIN=/path/ke/httpd.exe PHP_BIN=/path/ke/php.exe \
MYSQL_BIN=/path/ke/mysql DB_PORT=3307 bash tests/https_secure_cookie_test.sh
```

Skrip membuat sertifikat dan konfigurasi Apache sementara (port default
`8443`, dapat diubah lewat `HTTPS_TEST_PORT`), lalu memeriksa cookie session
pada HTTPS memiliki atribut `Secure`, `HttpOnly`, `SameSite=Lax`, login dan
dashboard melalui HTTPS berhasil, serta akses langsung `uploads/`,
`uploads_test/`, `database.sql`, dan `tests/e2e.sh` tetap ditolak (403).

Uji browser fungsional, responsif, dan isolasi (Playwright, database uji):

```bash
# 1. Siapkan dependensi sekali (memakai Chrome sistem lewat CHROME_PATH)
cd tests/browser && npm install

# 2. Jalankan pengujian dari folder tests/browser.
#    Harness menyalakan sendiri server php -S dengan UPKEEP_TESTING=1,
#    db_upkeep_test, dan uploads_test, lalu memvalidasinya lewat probe.
PHP_BIN=/path/ke/php MYSQL_BIN=/path/ke/mysql DB_PORT=3307 \
CHROME_PATH="/path/ke/chrome" node isolation_test.js
PHP_BIN=/path/ke/php MYSQL_BIN=/path/ke/mysql DB_PORT=3307 \
CHROME_PATH="/path/ke/chrome" node flow.js
PHP_BIN=/path/ke/php MYSQL_BIN=/path/ke/mysql DB_PORT=3307 \
CHROME_PATH="/path/ke/chrome" node responsive.js
PHP_BIN=/path/ke/php MYSQL_BIN=/path/ke/mysql DB_PORT=3307 \
CHROME_PATH="/path/ke/chrome" node screenshots.js
```

`isolation_test.js` membuktikan kontrol negatif REV-012: URL nonlokal,
server lokal mode normal, dan server dengan database berbeda ditolak;
data sentinel di database dan `uploads_test/` tetap utuh saat penolakan.
`flow.js` menguji alur pengunjung, pelapor, dan admin dengan foto JPEG nyata
(`tests/browser/fixtures/foto_rusak.jpg`) serta file Excel nyata untuk import,
termasuk verifikasi file XLSX dan PDF hasil export. `responsive.js` memeriksa
halaman utama pada viewport 390×844, 768×1024, dan 1440×900 (overflow
horizontal, menu mobile, grafik, modal). `screenshots.js` menyimpan screenshot
ke `docs/screenshots/`. Semua skrip memvalidasi target lebih dulu, lalu
mereset database `db_upkeep_test` (memerlukan `PHP_BIN` dan `MYSQL_BIN`).
Bila `BASE_URL` diisi, harness memeriksa URL lokal dan probe
`/__upkeep_test_probe`: server ditolak bila bukan `UPKEEP_TESTING=1`,
database bukan `db_upkeep_test`, atau folder upload bukan `uploads_test`.
Tanpa `BASE_URL`, harness memakai server uji miliknya sendiri.

### Menjalankan aplikasi dalam mode pengujian

```bash
mkdir -p uploads_test
cp uploads/.htaccess uploads_test/.htaccess
UPKEEP_TESTING=1 DB_PORT=3307 php -S 127.0.0.1:8081 -t . router.php
```

Pada mode ini:

- Aplikasi selalu memakai `koneksi.uji.php` yang ter-track Git; `koneksi.php`
  lokal (termasuk versi lama) tidak pernah dimuat.
- `config.local.php` diabaikan; koneksi memakai `DB_HOST`, `DB_PORT`,
  `DB_NAME`, `DB_USER`, `DB_PASS` dan ditolak bila host bukan lokal atau
  nama database bukan `db_upkeep_test`.
- Foto ditulis dan dibaca dari `uploads_test/`, bukan `uploads/`.

`tests/e2e.sh` menjalankan server uji ini sendiri dan menghentikannya di
akhir, sehingga aplikasi HTTP dan skrip CLI pasti memakai database serta
folder upload yang sama.

### Menjalankan pengujian otomatis

Prasyarat: MySQL lokal berjalan (default port `3307`) dan port uji `8081`
belum dipakai. Bila `php` atau `mysql` tidak ada di `PATH`, set `PHP_BIN`
dan `MYSQL_BIN`.

```bash
PHP_BIN=/path/ke/php MYSQL_BIN=/path/ke/mysql DB_PORT=3307 bash tests/e2e.sh
```

Variabel opsional: `DB_HOST`, `DB_PORT`, `DB_NAME` (wajib
`db_upkeep_test`), `DB_USER`, `DB_PASS`, `E2E_PORT` (default 8081),
`PHP_BIN`, `MYSQL_BIN`.

Kontrol negatif untuk membuktikan exit code kegagalan:

```bash
E2E_SELF_TEST_FAIL=1 PHP_BIN=... MYSQL_BIN=... DB_PORT=3307 bash tests/e2e.sh
```

### Mekanisme isolasi dan safety check

1. **Validasi sebelum operasi apa pun.** `tests/e2e.sh` menghentikan proses
   dengan exit code 2 bila `DB_HOST` bukan host lokal, `DB_NAME` bukan
   `db_upkeep_test`, folder upload bukan `uploads_test`, atau `PHP_BIN` /
   `MYSQL_BIN` tidak ditemukan. Pemeriksaan ini terjadi sebelum impor,
   reset database, atau penghapusan file.
   Port HTTP juga diperiksa sebelum reset database dan sebelum menghapus
   `uploads_test/` dengan uji socket (probe koneksi dan bind), tanpa HTTP
   request ke server yang sedang berjalan. Bila port terpakai, skrip berhenti
   dengan exit code 2 tanpa mengubah database maupun folder uji.
   Mode `UPKEEP_TESTING=1` selalu memakai `koneksi.uji.php` yang ter-track
   Git, baik lewat aplikasi HTTP maupun skrip pengujian. `koneksi.php` lokal
   (termasuk versi lama) tidak pernah dimuat, sehingga tidak dapat membuka
   koneksi operasional. `tests/bootstrap.php` memeriksa mode pengujian dan
   keberadaan `koneksi.uji.php` sebelum koneksi dibuka. Skrip tidak pernah
   menimpa `koneksi.php`.
2. **Konfigurasi operasional diabaikan.** `koneksi.uji.php` tidak membaca
   `config.local.php` dan menolak host non-lokal atau database selain
   `db_upkeep_test` sebelum PDO dibuat. Mode normal tetap memakai
   `koneksi.php` seperti sebelumnya.
3. **Helper query ikut menolak.** `tests/q.php` menjalankan
   `tests/bootstrap.php`, memuat `koneksi.uji.php`, lalu menolak bila
   database aktif bukan `db_upkeep_test`.
4. **Database uji di-reset oleh mekanisme khusus uji.** Hanya
   `db_upkeep_test` yang di-reset lewat `tests/reset_database.sh` (skema
   `database.sql` + seed lewat `tools/seed_demo.php`) di awal setiap
   putaran. Skrip reset menolak berjalan tanpa `UPKEEP_TESTING=1`, pada host
   non-lokal, atau untuk database selain `db_upkeep_test`. Tool seed demo
   juga menolak database non-demo/uji, database tidak kosong, dan host
   non-lokal.
5. **HTTP dan CLI memakai lingkungan yang sama.** Skrip menjalankan
   `php -S 127.0.0.1:$E2E_PORT -t . router.php` dengan environment variable
   pengujian yang sama dengan perintah CLI. Router memblokir akses langsung
   ke `uploads/` dan `uploads_test/`.
6. **Foto terisolasi dan terlindungi.** Semua unggahan pengujian masuk ke
   `uploads_test/` (isinya diabaikan `.gitignore`, kecuali
   `uploads_test/.htaccess` yang ter-track Git). Sebelum pengujian,
   `uploads_test/.htaccess` disalin dari `uploads/.htaccess`; cleanup hanya
   menghapus isi folder uji dan mempertahankan `.htaccess`. Skrip
   membandingkan isi `uploads/` sebelum dan sesudah pengujian; perubahan pada
   folder operasional membuat test gagal.
7. **Tidak menyentuh database operasional.** Tidak ada kredensial yang
ditulis ke repository. `config.local.php` dan `koneksi.php` tetap
diabaikan Git.
8. **Browser test memvalidasi server HTTP (REV-012).** `tests/browser/harness.js`
   menolak URL nonlokal, lalu memanggil probe `/__upkeep_test_probe` (hanya
   ada bila `UPKEEP_TESTING=1`) dan mewajibkan `testing=true`,
   `db_name_env=db_upkeep_test`, host database lokal, `active_database=db_upkeep_test`,
   serta `upload_dir=uploads_test` sebelum reset database atau menghapus isi
   `uploads_test/`. Harness menjalankan server uji miliknya sendiri
   (`php -S` + `router.php`). Setelah reset, probe diverifikasi ulang. Bila
   safety check gagal, database dan file tidak diubah (dibuktikan oleh
   `tests/browser/isolation_test.js`).

### Exit code

| Kode | Arti |
|---|---|
| `0` | Semua test case PASS |
| `1` | Minimal satu test case FAIL |
| `2` | Prasyarat atau pemeriksaan keamanan gagal (tidak ada pengujian dijalankan) |

### Hasil pengujian aktual

Dijalankan pada 17 Desember 2026 dengan MySQL 8.4.3, PHP 8.3.37, dan Apache 2.4.71 (uji Apache):

| Skenario | Total | PASS | FAIL | SKIPPED | Exit code |
|---|---|---|---|---|---|
| `tests/e2e.sh` (baseline + REV-012 probe + router internal + UPK-007 batas judul) | 182 | 182 | 0 | 0 | 0 |
| `tests/apache_upload_test.sh` (REV-013, mod_rewrite/mod_alias, file internal, salinan terisolasi) | 47 | 47 | 0 | 0 | 0 |
| `tests/db_install_test.sh` (UPK-002/003 + REV-009/010 + login_attempts) | 39 | 39 | 0 | 0 | 0 |
| `tests/password_input_test.php` (REV-011) | 5 | 5 | 0 | 0 | 0 |
| `tests/session_security_test.php` (UPK-005) | 11 | 11 | 0 | 0 | 0 |
| `tests/https_secure_cookie_test.sh` (Apache 2.4.71 + mod_ssl, file internal 403) | 10 | 10 | 0 | 0 | 0 |
| `tests/browser/isolation_test.js` (REV-012 safety check + sentinel) | 18 | 18 | 0 | 0 | 0 |
| `tests/browser/flow.js` (Playwright + Chrome, foto & Excel nyata, UPK-008 label) | 112 | 112 | 0 | 0 | 0 |
| `tests/browser/responsive.js` (mobile/tablet/desktop) | 103 | 103 | 0 | 0 | 0 |
| **Total suite otomatis + browser** | **527** | **527** | **0** | **0** | - |
| `E2E_SELF_TEST_FAIL=1 bash tests/e2e.sh` | 183 | 182 | 1 | 0 | 1 (gagal) |
| `DB_NAME=db_upkeep bash tests/e2e.sh` | 0 | 0 | 0 | 0 | 2 (ditolak) |
| `DB_HOST=192.0.2.1 bash tests/e2e.sh` | 0 | 0 | 0 | 0 | 2 (ditolak) |
| `tests/reset_database.sh` tanpa `UPKEEP_TESTING=1` | 0 | 0 | 0 | 0 | 2 (ditolak) |

Skenario yang dicakup: registrasi, login/logout, autentikasi dan otorisasi,
dashboard, CRUD laporan, detail laporan, perubahan status, timeline, CRUD
kategori/lokasi, upload dan penghapusan foto, pencarian/filter/pagination,
import, rekap, profil, perubahan password, CSRF, SQL injection, XSS,
akses laporan pengguna lain, transaksi dan rollback, instalasi database
kosong, instalasi ulang tanpa kehilangan data, pemisahan seed demo,
validasi target dan database kosong untuk seed demo, kebenaran relasi
pengguna/kategori/lokasi laporan demo, migration yang menjaga data, guard
reset database uji, pembuatan dan login administrator pertama dengan
password hash, input password tersembunyi Windows/POSIX, fallback aman bila
penyembunyian tidak tersedia, authorization foto laporan (pemilik, admin,
pengguna lain, tamu, path traversal, URL langsung), kompatibilitas foto
lama, cookie session (HttpOnly, SameSite, Secure, strict mode), rate
limiting login lintas session, logout POST dengan CSRF, serta perlindungan
akses langsung `uploads/` dan `uploads_test/` melalui Apache dengan foto
nyata (pemilik, admin, pengguna lain, tamu, cleanup, dan pembuatan ulang
folder uji). Uji browser mencakup pengunjung (landing, status layanan,
registrasi, login, validasi), pelapor (dashboard, grafik, buat/edit/hapus
laporan, foto nyata dan penggantian foto, pencarian, filter, popup timeline,
profil, ganti password, logout), admin (dashboard, semua laporan, pagination,
penanganan status + catatan + foto perbaikan, CRUD kategori/lokasi, import
Excel nyata dan penanganan file tidak valid, filter rekap, export XLSX/PDF
yang diverifikasi isinya), serta monitoring error console/jaringan. Uji
responsif memeriksa 3 viewport (390×844, 768×1024, 1440×900) pada halaman
pengunjung, pelapor, dan admin tanpa horizontal overflow.

### Hasil pengujian utama

| Test case | Hasil | Keterangan |
|---|---|---|
| Login valid | PASS | Session dibuat, `session_regenerate_id` dipakai |
| Login password salah / email tidak ada | PASS | Pesan seragam, tidak membuat sesi |
| Registrasi | PASS | Hash bcrypt, role `user`, email duplikat ditolak |
| Logout | PASS | POST + CSRF; GET ditolak; session & cookie dihapus |
| Foto laporan | PASS | Pemilik/admin boleh; tamu/pengguna lain/URL langsung ditolak |
| Apache foto | PASS | `uploads/` & `uploads_test/` 403; endpoint pemilik/admin 200, pengguna lain 403, tamu 302 |
| Session cookie | PASS | HttpOnly, SameSite=Lax, Secure saat HTTPS nyata (Apache mod_ssl), strict mode |
| HTTPS lokal | PASS | Cookie `Secure` terkirim, login/dashboard 200 lewat HTTPS, `uploads/` & `uploads_test/` 403 |
| Browser pelapor | PASS | Lihat/ubah/hapus laporan, foto nyata, timeline, profil, ganti password, logout |
| Browser admin | PASS | Penanganan laporan, CRUD master data, import Excel, export XLSX/PDF terverifikasi |
| Responsif | PASS | 3 viewport, tanpa horizontal overflow, menu mobile dan modal berfungsi |
| File internal | PASS | `.htaccess` + `router.php` menolak `database.sql`, `README.md`, `tests/`, `.git/`, `migrations/`, `seeds/`, `tools/`, `docs/`, `koneksi*.php` (403); diuji pada Apache nyata dengan mod_rewrite + mod_alias |
| Judul laporan (UPK-007) | PASS | 5–150 karakter di tambah dan edit; batas 4, 5, 150, 151 diuji |
| Import Excel (UPK-008) | PASS | Hanya `.xlsx` satu kolom `Nama`; CSV ditolak; petunjuk dan label sesuai implementasi |
| Isolasi browser (REV-012) | PASS | URL nonlokal, server mode normal, dan database berbeda ditolak; sentinel tetap utuh |
| Backup di luar dokumen | PASS (dokumentasi) | Prosedur backup database dan foto disimpan di luar document root |
| Rate limit login | PASS | 5 gagal/15 menit per email+IP; lintas session; pulih setelah jendela lewat |
| Akses dashboard tanpa login | PASS | Dialihkan ke `auth/login.php` |
| Role access | PASS | User biasa ditolak di halaman admin |
| CRUD laporan | PASS | Buat, baca, edit (status `dilaporkan`), hapus |
| Upload foto | PASS | JPG/PNG valid diterima; PHP & >2 MB ditolak |
| Detail laporan | PASS | Menampilkan seluruh data + timeline |
| Update status | PASS | Hanya admin, tersimpan + transaksi |
| Timeline | PASS | Bertambah tiap perubahan, mencatat admin |
| Import | PASS | Baris valid masuk, duplikat/invalid dilewati |
| Export/rekap | PASS | File XLSX terunduh dapat dibaca dan isinya cocok dengan tabel; PDF terunduh memiliki header %PDF dan penanda %%EOF |

Catatan: export memakai library di browser (SheetJS, jsPDF) dari CDN, sehingga
pengujian browser membutuhkan koneksi internet. Pengujian browser dilakukan
dengan Chrome headless melalui Playwright.

## 12. Daftar Route

| Route | Akses | Metode | Fungsi |
|---|---|---|---|
| `index.php` | Publik | GET | Landing page |
| `status_api.php` | Publik | GET | JSON agregat status layanan |
| `auth/login.php` | Publik (tamu) | GET/POST | Login |
| `auth/register.php` | Publik (tamu) | GET/POST | Registrasi |
| `dashboard/dashboard.php` | Login | GET | Ringkasan + grafik |
| `dashboard/laporan.php` | Login | GET | Daftar laporan (cari/filter/pagination) |
| `dashboard/tambah_laporan.php` | Login (user) | GET/POST | Buat laporan |
| `dashboard/detail.php` | Login (pemilik/admin) | GET/POST | Detail, timeline, kelola status |
| `dashboard/edit.php` | Login (pemilik) | GET/POST | Edit laporan |
| `dashboard/hapus.php` | Login (pemilik/admin) | POST | Hapus/batalkan laporan |
| `dashboard/kategori.php` | Admin | GET/POST | CRUD kategori |
| `dashboard/lokasi.php` | Admin | GET/POST | CRUD lokasi |
| `dashboard/import.php` | Admin | GET/POST(JSON) | Import kategori/lokasi |
| `dashboard/rekap.php` | Login | GET | Rekap + export |
| `dashboard/profil.php` | Login | GET/POST | Profil & ganti password |
| `dashboard/foto.php` | Login (pemilik/admin) | GET | Menyajikan foto laporan setelah cek hak akses |
| `dashboard/logout.php` | Login | POST + CSRF | Logout |
| `dashboard/cek_serupa.php` | Login | GET | JSON laporan serupa |
| `dashboard/riwayat_status_api.php` | Login (pemilik/admin) | GET | JSON timeline |

## 13. Keamanan yang Diterapkan

- Semua query memakai PDO prepared statement (termasuk pencarian dan filter).
- Password: `password_hash()` / `password_verify()`; tidak ada teks biasa.
- CSRF token pada seluruh operasi POST; import memakai header `X-CSRF-Token`.
- Output di-escape dengan `e()` (`htmlspecialchars`, `ENT_QUOTES`).
- Upload: validasi `is_uploaded_file`, ukuran, MIME asli via `finfo`, nama
  file diacak, ekstensi mengikuti MIME.
- Foto tidak diakses langsung dari folder penyimpanan. Endpoint
  `dashboard/foto.php` memeriksa login, kepemilikan/role, ID laporan, nama
  file, dan path sebelum menyajikan file. Akses langsung ditolak oleh
  `router.php` (PHP built-in server) dan `.htaccess` di kedua folder
  (`uploads/.htaccess` dan `uploads_test/.htaccess`) pada Apache.
  `uploads_test/.htaccess` ter-track Git dan dipasang ulang setiap persiapan
  folder uji.
- Validasi ID dengan `filter_var(..., FILTER_VALIDATE_INT)`.
- Operasi `laporan` + `riwayat_status` memakai transaksi dan rollback.
- Error database dicatat ke `error_log`, tidak ditampilkan ke pengguna.
- Session di-regenerasi setelah login; cookie memakai HttpOnly,
  SameSite=Lax, Secure saat HTTPS, dan `session.use_strict_mode`.
- Logout hanya POST dengan CSRF; session dan cookie dihapus.
- Login dibatasi 5 percobaan gagal per email+IP dalam 15 menit
  (tabel `login_attempts`, berlaku lintas session).
- File internal tidak dapat diakses melalui web: root `.htaccess` dan
  `router.php` menolak `tests/`, `migrations/`, `seeds/`, `tools/`, `docs/`,
  `.git`, file tersembunyi, file `.sql`/`.md`/log, serta `koneksi*.php` dan
  `config.local.php`. Root `.htaccess` memakai lapis `Require all denied` per
  folder (`tests/.htaccess`, `migrations/.htaccess`, `seeds/.htaccess`,
  `tools/.htaccess`, `docs/.htaccess`), `RedirectMatch` (mod_alias), dan
  `RewriteRule` (mod_rewrite), sehingga proteksi tidak bergantung pada satu
  modul saja. Prasyarat Apache: `AllowOverride All`, `mod_rewrite`, dan
  `mod_alias`; contoh konfigurasi dan langkah verifikasi ada di
  `deploy/apache-upkeep.conf.example` dan bagian 15.
- Cookie session `Secure` sudah diverifikasi melalui koneksi HTTPS nyata
  (Apache + `mod_ssl`), selain pengujian unit konfigurasi session.

## 14. Fitur yang Belum Selesai / Batasan

- Export Excel/PDF dijalankan di browser dan bergantung pada CDN (SheetJS,
  jsPDF). Pengujian browser memverifikasi file hasil unduhan dengan koneksi
  internet; tanpa internet fitur export tidak tersedia.
- Import hanya mendukung kategori dan lokasi, belum import laporan.
- Belum ada verifikasi email, lupa password, manajemen pengguna, atau rating
  kepuasan pelapor.
- Kolom `users.status` belum ada, sehingga penonaktifan akun belum didukung.
- Input password administrator pada terminal Windows interaktif nyata belum
  diverifikasi otomatis; perilaku `Read-Host -AsSecureString` dan fallback
  aman sudah diuji lewat simulasi di `tests/password_input_test.php`.
- Cookie `Secure` sudah diverifikasi melalui HTTPS nyata pada Apache 2.4.71 +
  `mod_ssl` dengan sertifikat self-signed di lingkungan lokal. Verifikasi
  dengan sertifikat CA publik dan hosting nyata belum dilakukan.
- Perlindungan upload melalui Apache diuji dengan `AllowOverride All`.
  Bila hosting memakai Nginx atau `AllowOverride None`, gunakan aturan
  ekuivalen di konfigurasi server (contoh untuk Apache ada di
  `deploy/apache-upkeep.conf.example`; konfigurasi Nginx belum diuji).
- Untuk `php -S`, jalankan dengan `router.php` seperti di dokumentasi;
  tanpa router, server bawaan PHP dapat menyajikan file statis langsung.
- Jika folder `uploads_test/` dihapus manual, pulihkan dengan `git checkout`
  atau salin `uploads/.htaccess` ke `uploads_test/.htaccess` sebelum
  menjalankannya di Apache.
- Uji browser membutuhkan Node.js, Playwright, dan Chrome; belum ada framework
  unit test PHP.
- Browser test memakai server `php -S` milik harness. Pengujian browser
  terhadap Apache nyata belum dilakukan; perilaku Apache diuji lewat skrip
  terpisah (`tests/apache_upload_test.sh`, `tests/https_secure_cookie_test.sh`).
- Konfigurasi Nginx belum disediakan/diuji; aturan ekuivalen untuk menolak
  `/tests/`, `/migrations/`, `/seeds/`, `/tools/`, `/docs/`, `/.git/`,
  `/uploads/`, `/uploads_test/`, `database.sql`, `koneksi*.php`, dan
  `config.local.php` harus ditulis di konfigurasi server.

## 15. Deployment

### Persyaratan hosting

- PHP 8.0+ (disarankan 8.3) dengan ekstensi `pdo_mysql`, `fileinfo`,
  `mbstring`, `session`, `openssl`.
- MySQL 8.x atau MariaDB 10.4+.
- Apache 2.4 dengan `mod_php` atau PHP-FPM, `mod_rewrite` dan `mod_alias`
  aktif, dukungan `.htaccess` (`AllowOverride All`), dan HTTPS (`mod_ssl`
  atau TLS di reverse proxy). Bila `AllowOverride All` tidak tersedia, aturan
  `<LocationMatch>`/`<FilesMatch>` di contoh vhost tetap wajib aktif agar
  proteksi file internal tidak nonaktif diam-diam.
- Folder `uploads/` dapat ditulisi user web. Folder `uploads_test/` tidak
  diperlukan di produksi.
- Browser pengguna dapat memuat CDN Tailwind, ApexCharts, Lucide, SweetAlert2,
  SheetJS, dan jsPDF. Bila hosting offline, aset CDN harus di-host sendiri.

### Konfigurasi produksi

1. Salin file proyek ke document root hosting. Hapus `.git`, `tests/`, `docs/`,
   dan `deploy/` bila tidak diperlukan (perlindungan `.htaccess` tetap aktif).
2. Salin `koneksi.example.php` menjadi `koneksi.php` lalu isi kredensial
   database produksi. Alternatif: environment variable `DB_HOST`, `DB_PORT`,
   `DB_NAME`, `DB_USER`, `DB_PASS` atau `config.local.php`. Jangan commit
   kredensial.
3. Set `display_errors=Off` dan `log_errors=On` di php.ini/hosting. Contoh
   konfigurasi Apache produksi ada di `deploy/apache-upkeep.conf.example`
   (redirect HTTP ke HTTPS, TLS 1.2/1.3, batas upload, proteksi berlapis).
   Pastikan `AllowOverride All` atau aturan penolakan di vhost aktif, dan
   `mod_rewrite`/`mod_alias` termuat (`httpd -M`).
   Verifikasi wajib setelah deploy:
   ```bash
   curl -I https://<domain>/index.php       # 200
   curl -I https://<domain>/database.sql    # 403
   curl -I https://<domain>/tests/e2e.sh    # 403
   curl -I https://<domain>/.git/HEAD       # 403
   curl -I https://<domain>/uploads/        # 403
   curl -I https://<domain>/koneksi.php     # 403
   ```
   Bila salah satu hasil bukan 403, proteksi file internal nonaktif; perbaiki
   konfigurasi sebelum dipakai.
4. Izinkan `uploads/` ditulisi user web; jangan memberi izin tulis ke file PHP.
   Pastikan `uploads/.htaccess` ikut terpasang.
5. Aktifkan HTTPS. Aplikasi menandai cookie session `Secure` bila request
   HTTPS (`HTTPS=on` atau port 443).
6. Pastikan `UPKEEP_TESTING` tidak diset di produksi. `koneksi.uji.php`
   menolak host non-lokal dan database selain `db_upkeep_test`.

### Instalasi database dan administrator

```bash
mysql -u root -p < database.sql
php tools/create_admin.php
```

`database.sql` hanya membuat skema dan tidak membuat akun demo. Untuk database
lama, jalankan migrasi di `migrations/` secara berurutan (aman dijalankan
berulang).

Periksa akun demo pada database lama sebelum produksi (jangan hapus otomatis
tanpa persetujuan pengelola):

```sql
SELECT id, email, role FROM users
 WHERE email IN ('admin@kampus.test','mahasiswa@kampus.test');
```

Jika akun demo ditemukan di database produksi, ganti kredensial atau tangani
sesuai prosedur pengelola.

### Backup, pemulihan, dan rollback

Backup database dan foto wajib disimpan **di luar document root** (mis.
`/var/backups/upkeep/` atau storage terpisah), bukan di dalam folder proyek,
agar file backup tidak dapat diunduh melalui web. Batasi izin baca hanya untuk
operator.

```bash
# Backup database (disimpan di luar document root)
mysqldump -u root -p --single-transaction db_upkeep > /var/backups/upkeep/backup-db-YYYYMMDD.sql
# Backup foto (disimpan di luar document root)
tar -czf /var/backups/upkeep/backup-uploads-YYYYMMDD.tar.gz /var/www/upkeep/uploads/
```

Pemulihan: impor file SQL ke database kosong, ekstrak arsip `uploads/` ke
folder `uploads/` proyek, lalu pastikan `koneksi.php` menunjuk database yang
benar. Rollback aplikasi: deploy
commit/tag sebelumnya lalu sesuaikan migrasi database (semua migrasi bersifat
aditif; backup sebelum migrasi wajib). Uji prosedur backup/restore di staging
sebelum produksi.

### Simulasi staging

Jalankan aplikasi di salinan terisolasi dengan database uji `db_upkeep_test`
dan `UPKEEP_TESTING=1`, lalu jalankan seluruh suite otomatis dan uji browser
(bagian 11). Simulasi lokal dengan Apache 2.4.71 + PHP 8.3.37 + MySQL 8.4.3
sudah dilakukan; deployment ke hosting nyata belum dilakukan dan memerlukan
persetujuan pengguna.

## 16. Screenshot

Screenshot diambil dari aplikasi yang berjalan dengan database uji (Chrome,
Playwright, animasi dinonaktifkan). File ada di `docs/screenshots/`:

| Halaman | Desktop | Mobile / lainnya |
|---|---|---|
| Landing | `01-landing-desktop.png` | `02-landing-mobile.png` |
| Login | - | `03-login-mobile.png` |
| Dashboard pelapor | `04-reporter-dashboard-desktop.png` | `14-reporter-dashboard-mobile.png` |
| Buat laporan + preview foto | `05-tambah-laporan-desktop.png` | - |
| Detail laporan (pelapor) | `06-detail-laporan-desktop.png` | `16-detail-laporan-mobile.png` |
| Profil | - | `17-profil-mobile.png` |
| Dashboard admin | `07-admin-dashboard-desktop.png` | `18-admin-dashboard-mobile.png` |
| Daftar laporan admin | `09-admin-reports-desktop.png` | `20-admin-laporan-mobile.png` |
| Detail + penanganan admin | `10-admin-detail-handling.png` | - |
| Rekap & export | `13-admin-rekap-desktop.png` | `18c-admin-rekap-mobile.png` |
| Import Excel | `12-admin-import-desktop.png` | `19-admin-import-mobile.png` |
| Kategori | `11-admin-kategori-desktop.png` | `11-admin-kategori-tablet.png` (tablet) |

Contoh tampilan:

![Landing desktop](docs/screenshots/01-landing-desktop.png)
![Dashboard admin mobile](docs/screenshots/18-admin-dashboard-mobile.png)
![Detail penanganan admin](docs/screenshots/10-admin-detail-handling.png)

## 17. Lisensi

MIT. Lihat [LICENSE](LICENSE).
