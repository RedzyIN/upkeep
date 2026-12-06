-- Migrasi aman untuk database Upkeep yang sudah berjalan.
-- Jalankan sekali lewat phpMyAdmin / HeidiSQL / mysql CLI.
-- Tidak menghapus data lama.
--
-- Perubahan:
--   1. riwayat_status.user_id  -> mencatat admin yang mengubah status.
--   2. riwayat_status.catatan  -> VARCHAR(1000) agar muat catatan penanganan.
--
-- Untuk instalasi baru, cukup import database.sql (sudah memuat perubahan ini).

-- Pastikan memakai database yang benar:
-- USE db_upkeep;

-- 1. Tambah kolom user_id hanya jika belum ada (idempoten).
SET @ada_kolom := (
  SELECT COUNT(*)
    FROM information_schema.COLUMNS
   WHERE TABLE_SCHEMA = DATABASE()
     AND TABLE_NAME   = 'riwayat_status'
     AND COLUMN_NAME  = 'user_id'
);

SET @sql := IF(
  @ada_kolom = 0,
  'ALTER TABLE riwayat_status
     ADD COLUMN user_id INT NULL AFTER catatan,
     ADD CONSTRAINT fk_riwayat_status_user
       FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL',
  'DO 0'
);

PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 2. Perlebar kolom catatan agar sesuai validasi aplikasi.
ALTER TABLE riwayat_status
  MODIFY catatan VARCHAR(1000) NULL;

-- Verifikasi.
-- SHOW COLUMNS FROM riwayat_status;
