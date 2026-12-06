<?php
// =====================================================================
//  DATA DUMMY - DINONAKTIFKAN.
//
//  Mode preview (login palsu lewat ?as=admin / ?as=user) sudah dihapus
//  dari aplikasi produksi. Seluruh halaman dashboard sekarang memakai
//  session login dan data asli dari database.
//
//  File ini hanya dipertahankan sebagai data contoh untuk pengujian
//  manual/unit test. Jangan require file ini dari halaman aplikasi.
//  previewLogin() sengaja dibuat tidak melakukan apa pun.
// =====================================================================

const MODE_PREVIEW = false;

function previewLogin(): void
{
    // Tidak ada lagi login simulasi. Halaman wajib memakai session asli.
}

// ---------- Contoh data untuk pengujian (tidak dipakai halaman) ----------
function dataDashboardUser(): array
{
    return [
        "kartu"   => ["total" => 8, "dilaporkan" => 2, "diproses" => 2, "selesai" => 4],
        "status"  => ["labels" => ["Dilaporkan", "Diproses", "Selesai"], "data" => [2, 2, 4]],
        "bulanan" => ["labels" => ["Mei", "Jun", "Jul", "Agu", "Sep", "Okt"], "data" => [1, 2, 0, 3, 1, 1]],
        "terbaru" => [
            ["id" => 8, "judul" => "Tempat sampah penuh", "lokasi" => "Kantin", "status" => "dilaporkan", "tanggal" => "2026-10-10"],
            ["id" => 7, "judul" => "AC bocor ke meja",    "lokasi" => "AE 109", "status" => "dilaporkan", "tanggal" => "2026-10-09"],
            ["id" => 5, "judul" => "Kursi patah",         "lokasi" => "Laboratorium Sistem Cerdas - Gedung AE", "status" => "diproses", "tanggal" => "2026-10-02"],
        ],
    ];
}

function dataDashboardAdmin(): array
{
    return [
        "kartu"   => ["total" => 128, "dilaporkan" => 14, "diproses" => 22, "selesai" => 92],
        "status"  => ["labels" => ["Dilaporkan", "Diproses", "Selesai"], "data" => [14, 22, 92]],
        "bulanan" => ["labels" => ["Mei", "Jun", "Jul", "Agu", "Sep", "Okt"], "data" => [14, 19, 16, 24, 21, 34]],
        "kategori" => [
            "labels" => ["Listrik", "AC", "Jaringan & WiFi", "Furnitur", "Air & Sanitasi", "Kebersihan"],
            "data"   => [31, 28, 22, 19, 17, 11],
        ],
        "top_lokasi" => [
            ["Gedung B - Lab Komputer", 18], ["Gedung A - Ruang 201", 15], ["Perpustakaan", 12],
        ],
        "kinerja" => ["rata_hari" => 3.2, "terlambat" => 5],
        "perhatian" => [
            ["id" => 7,  "judul" => "AC bocor ke meja",        "lokasi" => "Gedung B - Lab Komputer", "prioritas" => "tinggi", "umur" => 2],
            ["id" => 4,  "judul" => "WiFi perpustakaan putus", "lokasi" => "Perpustakaan", "prioritas" => "tinggi", "umur" => 14],
        ],
    ];
}

function dataKategoriList(): array
{
    return [1 => "Listrik", 2 => "Air & Sanitasi", 3 => "AC", 4 => "Furnitur", 5 => "Jaringan & WiFi", 6 => "Kebersihan"];
}
