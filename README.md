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
- Logout menghapus session dan cookie session.
- Perubahan profil (nama, email) dengan pengecekan email duplikat.
- Ganti password dengan verifikasi password lama.

**Hak akses**

- Pengguna biasa hanya melihat laporan miliknya sendiri.
- Administrator melihat semua laporan, mengelola kategori/lokasi, dan
  mengubah status laporan.
- Halaman privat memanggil `wajibLogin()`; halaman admin memanggil
  `wajibAdmin()`. Pemeriksaan dilakukan di server, bukan hanya menu.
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
- Import kategori/lokasi dari file Excel/CSV (data divalidasi sebelum
  disimpan; baris tidak valid dilewati).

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
├── koneksi.example.php        # Template konfigurasi database (di-commit)
├── koneksi.php                # Konfigurasi lokal (TIDAK di-commit)
├── config.local.php           # Opsional, override konfigurasi (TIDAK di-commit)
├── database.sql               # Skema + data contoh (instalasi baru)
├── migrations/                # Migrasi aman untuk database yang sudah ada
├── includes/
│   ├── auth.php               # userLogin, loginUser, wajibLogin, wajibAdmin
│   ├── functions.php          # e(), redirect, flash, CSRF, badge, hapusFoto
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
│   ├── kategori.php  lokasi.php
│   ├── import.php  rekap.php
│   ├── profil.php  logout.php
│   ├── cek_serupa.php         # JSON laporan serupa
│   └── riwayat_status_api.php # JSON timeline
├── assets/js/                 # JavaScript per halaman
├── data/                      # data_unm.php (fakultas/jurusan), dummy.php (nonaktif)
├── uploads/                   # Foto unggahan + .htaccess pelindung
└── tests/                     # Uji end-to-end (bash + PHP)
```

## 5. Persyaratan

- PHP **8.0+** (diuji pada PHP 8.0.30) dengan ekstensi:
  `pdo_mysql`, `fileinfo`, `mbstring`, `session`.
- MySQL **8.x** (diuji 8.4.3) atau MariaDB **10.4+** (diuji 10.4.32).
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
- Pesan gagal koneksi hanya menampilkan instruksi umum; detail teknis masuk
  log server.

### Instalasi database baru

```bash
mysql -u root -p < database.sql
```

Atau lewat phpMyAdmin → tab **Import** → pilih `database.sql`.

### Migrasi database lama

Jika database dibuat sebelum penambahan kolom pelaku pada timeline:

```bash
mysql -u root -p db_upkeep < migrations/2026-12-06_riwayat_status_user_id.sql
```

Migrasi ini menambah `riwayat_status.user_id` (nullable) dan memperlebar
`catatan`, tanpa menghapus data. Aman dijalankan berulang.

## 7. Menjalankan dengan XAMPP

1. Pasang XAMPP, lalu jalankan **Apache** dan **MySQL** dari XAMPP Control Panel.
2. Salin folder proyek ke `C:\xampp\htdocs\upkeep`.
3. Buka <http://localhost/phpmyadmin>, pilih tab **Import**, unggah
   `database.sql`.
4. Salin `koneksi.example.php` menjadi `koneksi.php` di folder proyek.
5. Buka <http://localhost/upkeep/index.php>.
6. Masuk lewat <http://localhost/upkeep/auth/login.php>.

Untuk pengembangan tanpa Apache:

```bash
php -S 127.0.0.1:8081 -t .
# buka http://127.0.0.1:8081
```

## 8. Menjalankan dengan Laragon

1. Pasang Laragon (paket PHP 8 dan MySQL 8), lalu **Start All**.
2. Letakkan proyek di `C:\laragon\www\upkeep`.
3. Buka <http://localhost/phpmyadmin> (atau HeidiSQL), import `database.sql`.
4. Salin `koneksi.example.php` menjadi `koneksi.php`.
5. Buka <http://upkeep.test> atau <http://localhost/upkeep>.
6. Masuk lewat `/auth/login.php`.

Jika MySQL Laragon memakai port berbeda (mis. 3307), atur di `koneksi.php`
atau `config.local.php`:

```php
return ["host"=>"127.0.0.1","port"=>"3307","name"=>"db_upkeep","user"=>"root","pass"=>""];
```

## 9. Akun Demo dan Role

`database.sql` menyertakan dua akun contoh (kredensial demo, bukan data
rahasia):

| Role | Email | Password |
|---|---|---|
| Administrator | `admin@kampus.test` | `admin123` |
| Pelapor (mahasiswa) | `mahasiswa@kampus.test` | `user123` |

Segera ganti password akun demo sebelum dipakai di lingkungan nyata.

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

### Pemeriksaan sintaks

```bash
for f in $(git ls-files '*.php') dashboard/detail.php dashboard/riwayat_status_api.php dashboard/cek_serupa.php; do php -l "$f"; done
```

### Uji end-to-end dengan MySQL sungguhan

`tests/e2e.sh` menjalankan 94 pemeriksaan melalui HTTP (cookie session,
multipart upload, dan query database langsung). Skenario mencakup:
registrasi, login salah/benar, logout, akses tanpa login, pembatasan role,
CRUD laporan, upload valid/tidak valid/terlalu besar, pencarian, filter,
pagination, detail, perubahan status, timeline, edit, hapus, CSRF, SQL
injection, XSS, akses laporan pengguna lain, CRUD kategori/lokasi,
import, rekap, ganti password, dan rollback transaksi.

Persiapan:

```bash
# 1. Buat database uji (JANGAN memakai database produksi)
sed 's/db_upkeep/db_upkeep_test/g' database.sql \
  | mysql -h127.0.0.1 -P3306 -uroot

# 2. Arahkan aplikasi ke database uji, mis. lewat config.local.php
#    ["name" => "db_upkeep_test"]

# 3. Jalankan web server dari root proyek
php -S 127.0.0.1:8081 -t .

# 4. Di terminal lain, dari root proyek
bash tests/e2e.sh
```

Hasil yang benar-benar dijalankan pada lingkungan pengembangan:

| Mesin database | Perintah | Hasil |
|---|---|---|
| MariaDB 10.4.32 (XAMPP) | `DB_PORT=3307 bash tests/e2e.sh` | **94 PASS / 0 FAIL** (diulang 4x) |
| MySQL 8.4.3 (Laragon) | `DB_PORT=3308 MYSQL_BIN=... bash tests/e2e.sh` | **94 PASS / 0 FAIL** (diulang 6x) |

Catatan: uji ini membuat dan menghapus data di `db_upkeep_test` serta
menulis file sementara ke `uploads/` (dibersihkan di akhir skrip). Jangan
menjalankannya terhadap database produksi.

### Hasil pengujian utama

| Test case | Hasil | Keterangan |
|---|---|---|
| Login valid | PASS | Session dibuat, `session_regenerate_id` dipakai |
| Login password salah / email tidak ada | PASS | Pesan seragam, tidak membuat sesi |
| Registrasi | PASS | Hash bcrypt, role `user`, email duplikat ditolak |
| Logout | PASS | Session hancur, dashboard kembali ke login |
| Akses dashboard tanpa login | PASS | Dialihkan ke `auth/login.php` |
| Role access | PASS | User biasa ditolak di halaman admin |
| CRUD laporan | PASS | Buat, baca, edit (status `dilaporkan`), hapus |
| Upload foto | PASS | JPG/PNG valid diterima; PHP & >2 MB ditolak |
| Detail laporan | PASS | Menampilkan seluruh data + timeline |
| Update status | PASS | Hanya admin, tersimpan + transaksi |
| Timeline | PASS | Bertambah tiap perubahan, mencatat admin |
| Import | PASS | Baris valid masuk, duplikat/invalid dilewati |
| Export/rekap | PASS* | Sumber data rekap terverifikasi; file XLSX/PDF dibuat di browser (lihat batasan) |

\* Pembuatan file Excel/PDF memakai library sisi browser, sehingga tidak
dieksekusi oleh uji HTTP headless. Yang diuji adalah data rekap yang menjadi
sumber export.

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
| `dashboard/logout.php` | Login | GET | Logout |
| `dashboard/cek_serupa.php` | Login | GET | JSON laporan serupa |
| `dashboard/riwayat_status_api.php` | Login (pemilik/admin) | GET | JSON timeline |

## 13. Keamanan yang Diterapkan

- Semua query memakai PDO prepared statement (termasuk pencarian dan filter).
- Password: `password_hash()` / `password_verify()`; tidak ada teks biasa.
- CSRF token pada seluruh operasi POST; import memakai header `X-CSRF-Token`.
- Output di-escape dengan `e()` (`htmlspecialchars`, `ENT_QUOTES`).
- Upload: validasi `is_uploaded_file`, ukuran, MIME asli via `finfo`, nama
  file diacak, ekstensi mengikuti MIME; `uploads/.htaccess` memblokir
  eksekusi PHP (berlaku di Apache).
- Validasi ID dengan `filter_var(..., FILTER_VALIDATE_INT)`.
- Operasi `laporan` + `riwayat_status` memakai transaksi dan rollback.
- Error database dicatat ke `error_log`, tidak ditampilkan ke pengguna.
- Session di-regenerasi setelah login; cookie session dihapus saat logout.

## 14. Fitur yang Belum Selesai / Batasan

- Export Excel/PDF dijalankan di browser dan bergantung pada CDN; belum ada
  pengujian otomatis untuk berkas hasilnya.
- Import hanya mendukung kategori dan lokasi, belum import laporan.
- Belum ada verifikasi email, lupa password, manajemen pengguna, atau rating
  kepuasan pelapor.
- Kolom `users.status` belum ada, sehingga penonaktifan akun belum didukung.
- Kompatibilitas hosting diuji dengan Apache/PHP CLI di Windows (XAMPP dan
  Laragon). Konfigurasi Nginx tidak disertakan.
- `uploads/.htaccess` hanya berlaku di Apache; untuk Nginx tambahkan aturan
  sendiri agar folder `uploads/` tidak mengeksekusi skrip.
- Belum ada unit test otomatis; pengujian saat ini berupa end-to-end HTTP.

## 15. Lisensi

MIT. Lihat [LICENSE](LICENSE).
