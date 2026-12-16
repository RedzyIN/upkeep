<?php
// Validasi konfigurasi koneksi pengujian SEBELUM membuka koneksi database.
// File ini tidak membuka koneksi. Pemanggil me-require koneksi.php setelah
// validasi lolos. File koneksi.php milik pengguna tidak pernah ditimpa.

function tolakKoneksiUji(string $pesan): void
{
    fwrite(STDERR, $pesan . PHP_EOL);
    exit(2);
}

if (getenv("UPKEEP_TESTING") !== "1") {
    tolakKoneksiUji("Ditolak: pengujian wajib memakai UPKEEP_TESTING=1.");
}

$fileKoneksi = __DIR__ . "/../koneksi.php";

if (!is_file($fileKoneksi)) {
    tolakKoneksiUji("Ditolak: koneksi.php tidak ditemukan. Buat manual dari koneksi.example.php; skrip pengujian tidak menimpa konfigurasi.");
}

$isiKoneksi = @file_get_contents($fileKoneksi);

if ($isiKoneksi === false) {
    tolakKoneksiUji("Ditolak: koneksi.php tidak dapat dibaca.");
}

if (strpos($isiKoneksi, "UPKEEP_KONEKSI_ISOLASI") === false) {
    tolakKoneksiUji("Ditolak: koneksi.php lama atau tidak aman (tidak mendukung isolasi pengujian). Perbarui manual dari koneksi.example.php; file tidak ditimpa oleh skrip pengujian.");
}
