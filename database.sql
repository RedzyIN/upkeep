-- Upkeep Database - Skema Instalasi
-- Cara pakai: import file ini lewat phpMyAdmin (tab Import) atau:
--   mysql -u root -p < database.sql
--
-- File ini HANYA berisi skema dan aman dijalankan ulang:
--   - Tidak menghapus tabel maupun database.
--   - Tabel yang sudah ada tidak diubah dan datanya tetap tersimpan.
--   - Tidak ada akun demo. Buat administrator pertama dengan:
--       php tools/create_admin.php
--   - Data demo untuk demonstrasi/pengujian ada di seeds/demo.sql (terpisah).

CREATE DATABASE IF NOT EXISTS db_upkeep CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE db_upkeep;

CREATE TABLE IF NOT EXISTS users (
  id         INT AUTO_INCREMENT PRIMARY KEY,
  nama       VARCHAR(100) NOT NULL,
  email      VARCHAR(100) NOT NULL UNIQUE,
  password   VARCHAR(255) NOT NULL,
  role       ENUM('user','admin') NOT NULL DEFAULT 'user',      -- hak akses
  tipe       ENUM('mahasiswa','dosen','tendik') NOT NULL DEFAULT 'mahasiswa',  -- konteks pelapor
  no_induk   VARCHAR(30)  NULL UNIQUE,                          -- NIM / NIDN / NIP
  unit       VARCHAR(100) NULL,                                 -- prodi / homebase / unit kerja
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS kategori (
  id   INT AUTO_INCREMENT PRIMARY KEY,
  nama VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS lokasi (
  id   INT AUTO_INCREMENT PRIMARY KEY,
  nama VARCHAR(100) NOT NULL UNIQUE      -- contoh: "Gedung A - Ruang 201"
);

CREATE TABLE IF NOT EXISTS laporan (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  user_id       INT NOT NULL,
  kategori_id   INT NOT NULL,
  lokasi_id     INT NOT NULL,
  judul         VARCHAR(150) NOT NULL,
  deskripsi     TEXT NOT NULL,
  foto          VARCHAR(100) NULL,        -- foto kerusakan (dari pelapor)
  foto_selesai  VARCHAR(100) NULL,        -- foto setelah diperbaiki (dari admin)
  prioritas     ENUM('rendah','sedang','tinggi') NOT NULL DEFAULT 'sedang',
  status        ENUM('dilaporkan','diproses','selesai') NOT NULL DEFAULT 'dilaporkan',
  catatan_admin TEXT NULL,
  created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id)     REFERENCES users(id)    ON DELETE CASCADE,
  FOREIGN KEY (kategori_id) REFERENCES kategori(id),
  FOREIGN KEY (lokasi_id)   REFERENCES lokasi(id)
);

-- Jejak perubahan status (dipakai untuk timeline di halaman detail)
CREATE TABLE IF NOT EXISTS riwayat_status (
  id         INT AUTO_INCREMENT PRIMARY KEY,
  laporan_id INT NOT NULL,
  status     ENUM('dilaporkan','diproses','selesai') NOT NULL,
  catatan    VARCHAR(1000) NULL,
  user_id    INT NULL,                    -- admin yang mengubah status (NULL untuk riwayat awal)
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (laporan_id) REFERENCES laporan(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id)    REFERENCES users(id)   ON DELETE SET NULL
);

-- Catatan percobaan login gagal untuk rate limiting (tanpa session ID).
CREATE TABLE IF NOT EXISTS login_attempts (
  id    INT AUTO_INCREMENT PRIMARY KEY,
  kunci VARCHAR(64) NOT NULL,
  waktu TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_login_attempts_kunci_waktu (kunci, waktu)
);
