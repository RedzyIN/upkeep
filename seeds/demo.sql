-- Upkeep Database - Seed Data Demo
-- HANYA untuk database demo/pengujian yang kosong. Jangan dijalankan di produksi.
-- File ini TIDAK memilih database sendiri (tanpa USE). Muat lewat mekanisme
-- tervalidasi agar tidak dapat mengisi database operasional:
--   php tools/seed_demo.php --database=db_upkeep_demo
--   php tools/seed_demo.php --database=db_upkeep_test
--
-- Akun demo (kredensial diketahui publik, bukan kredensial operasional):
--   admin@kampus.test / admin123
--   mahasiswa@kampus.test / user123

INSERT INTO users (nama, email, password, role, tipe, no_induk, unit) VALUES
('Admin Sarpras',  'admin@kampus.test',     '$2y$10$LiTI9wo2sIaRqi1Le1XkbOydtksWdUVn2giZUANN1/RGoWQABR39.', 'admin', 'tendik',    'ADM-001',    'Sarana & Prasarana'),
('Mahasiswa Demo', 'mahasiswa@kampus.test', '$2y$10$NhWeqSiKokCLL4oXsSEHYO3z50JkBTmYOb8B/YG2OF4yrN.i28ISG', 'user',  'mahasiswa', '2024101001', 'Teknik Informatika');

INSERT INTO kategori (nama) VALUES ('Listrik'), ('Air & Sanitasi'), ('AC'), ('Furnitur'), ('Jaringan & WiFi'), ('Kebersihan');

INSERT INTO lokasi (nama) VALUES
('Gedung A - Ruang 101'), ('Gedung A - Ruang 201'), ('Gedung B - Lab Komputer'),
('Perpustakaan'), ('Kantin'), ('Toilet Lantai 1 Gedung A'), ('Masjid Kampus');

-- Relasi laporan dicari berdasarkan email pengguna dan nama kategori/lokasi,
-- bukan ID hard-coded.
INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'AC tidak dingin', 'AC ruang 201 menyala tapi tidak dingin sejak Senin.', 'sedang', 'selesai', NOW() - INTERVAL 40 DAY
FROM users u JOIN kategori k ON k.nama = 'AC' JOIN lokasi l ON l.nama = 'Gedung A - Ruang 201'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'Stop kontak lab mati', 'Tiga stop kontak di barisan belakang tidak ada arus.', 'tinggi', 'selesai', NOW() - INTERVAL 33 DAY
FROM users u JOIN kategori k ON k.nama = 'Listrik' JOIN lokasi l ON l.nama = 'Gedung B - Lab Komputer'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'Keran wastafel bocor', 'Air menetes terus dari keran kedua.', 'rendah', 'selesai', NOW() - INTERVAL 25 DAY
FROM users u JOIN kategori k ON k.nama = 'Air & Sanitasi' JOIN lokasi l ON l.nama = 'Toilet Lantai 1 Gedung A'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'WiFi perpustakaan putus', 'Sinyal sering hilang di area baca lantai 2.', 'tinggi', 'diproses', NOW() - INTERVAL 14 DAY
FROM users u JOIN kategori k ON k.nama = 'Jaringan & WiFi' JOIN lokasi l ON l.nama = 'Perpustakaan'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'Kursi patah', 'Dua kursi di baris depan kakinya patah.', 'sedang', 'diproses', NOW() - INTERVAL 9 DAY
FROM users u JOIN kategori k ON k.nama = 'Furnitur' JOIN lokasi l ON l.nama = 'Gedung A - Ruang 101'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'Lampu ruangan berkedip', 'Lampu tengah berkedip dan mengganggu perkuliahan.', 'sedang', 'dilaporkan', NOW() - INTERVAL 4 DAY
FROM users u JOIN kategori k ON k.nama = 'Listrik' JOIN lokasi l ON l.nama = 'Gedung A - Ruang 201'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'AC bocor menetes ke meja', 'Air menetes dari unit AC ke meja komputer.', 'tinggi', 'dilaporkan', NOW() - INTERVAL 2 DAY
FROM users u JOIN kategori k ON k.nama = 'AC' JOIN lokasi l ON l.nama = 'Gedung B - Lab Komputer'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at)
SELECT u.id, k.id, l.id, 'Tempat sampah penuh', 'Tempat sampah kantin belum diangkut dua hari.', 'rendah', 'dilaporkan', NOW() - INTERVAL 1 DAY
FROM users u JOIN kategori k ON k.nama = 'Kebersihan' JOIN lokasi l ON l.nama = 'Kantin'
WHERE u.email = 'mahasiswa@kampus.test';

INSERT INTO riwayat_status (laporan_id, status, catatan)
SELECT id, 'dilaporkan', 'Laporan diterima' FROM laporan;
