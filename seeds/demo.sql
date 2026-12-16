-- Upkeep Database - Seed Data Demo
-- HANYA untuk demonstrasi dan automated testing. Jangan dijalankan di produksi.
-- Jalankan setelah skema database.sql pada database kosong/demo:
--   mysql -u root -p < seeds/demo.sql
--
-- Akun demo (kredensial diketahui publik, bukan kredensial operasional):
--   admin@kampus.test / admin123
--   mahasiswa@kampus.test / user123

USE db_upkeep;

INSERT INTO users (nama, email, password, role, tipe, no_induk, unit) VALUES
('Admin Sarpras',  'admin@kampus.test',     '$2y$10$LiTI9wo2sIaRqi1Le1XkbOydtksWdUVn2giZUANN1/RGoWQABR39.', 'admin', 'tendik',    'ADM-001',    'Sarana & Prasarana'),
('Mahasiswa Demo', 'mahasiswa@kampus.test', '$2y$10$NhWeqSiKokCLL4oXsSEHYO3z50JkBTmYOb8B/YG2OF4yrN.i28ISG', 'user',  'mahasiswa', '2024101001', 'Teknik Informatika');

INSERT INTO kategori (nama) VALUES ('Listrik'), ('Air & Sanitasi'), ('AC'), ('Furnitur'), ('Jaringan & WiFi'), ('Kebersihan');

INSERT INTO lokasi (nama) VALUES
('Gedung A - Ruang 101'), ('Gedung A - Ruang 201'), ('Gedung B - Lab Komputer'),
('Perpustakaan'), ('Kantin'), ('Toilet Lantai 1 Gedung A'), ('Masjid Kampus');

INSERT INTO laporan (user_id, kategori_id, lokasi_id, judul, deskripsi, prioritas, status, created_at) VALUES
(2, 3, 2, 'AC tidak dingin',            'AC ruang 201 menyala tapi tidak dingin sejak Senin.', 'sedang', 'selesai',    NOW() - INTERVAL 40 DAY),
(2, 1, 3, 'Stop kontak lab mati',       'Tiga stop kontak di barisan belakang tidak ada arus.', 'tinggi', 'selesai',    NOW() - INTERVAL 33 DAY),
(2, 2, 6, 'Keran wastafel bocor',       'Air menetes terus dari keran kedua.',                  'rendah', 'selesai',    NOW() - INTERVAL 25 DAY),
(2, 5, 4, 'WiFi perpustakaan putus',    'Sinyal sering hilang di area baca lantai 2.',          'tinggi', 'diproses',   NOW() - INTERVAL 14 DAY),
(2, 4, 1, 'Kursi patah',                'Dua kursi di baris depan kakinya patah.',              'sedang', 'diproses',   NOW() - INTERVAL 9 DAY),
(2, 1, 2, 'Lampu ruangan berkedip',     'Lampu tengah berkedip dan mengganggu perkuliahan.',    'sedang', 'dilaporkan', NOW() - INTERVAL 4 DAY),
(2, 3, 3, 'AC bocor menetes ke meja',   'Air menetes dari unit AC ke meja komputer.',           'tinggi', 'dilaporkan', NOW() - INTERVAL 2 DAY),
(2, 6, 5, 'Tempat sampah penuh',        'Tempat sampah kantin belum diangkut dua hari.',        'rendah', 'dilaporkan', NOW() - INTERVAL 1 DAY);

INSERT INTO riwayat_status (laporan_id, status, catatan)
SELECT id, 'dilaporkan', 'Laporan diterima' FROM laporan;
