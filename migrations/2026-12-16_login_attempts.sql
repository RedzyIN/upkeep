-- Migrasi aman untuk database Upkeep yang sudah berjalan.
-- Menambah tabel login_attempts untuk rate limiting percobaan login.
-- Tidak menghapus data lama dan aman dijalankan berulang.

CREATE TABLE IF NOT EXISTS login_attempts (
  id    INT AUTO_INCREMENT PRIMARY KEY,
  kunci VARCHAR(64) NOT NULL,
  waktu TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_login_attempts_kunci_waktu (kunci, waktu)
);
