<?php
// Validasi mode pengujian SEBELUM membuka koneksi database.
// Mode UPKEEP_TESTING=1 selalu memakai koneksi.uji.php (ter-track), bukan
// koneksi.php lokal. File ini tidak membuka koneksi dan tidak menimpa file apa pun.

function tolakKoneksiUji(string $pesan): void
{
    fwrite(STDERR, $pesan . PHP_EOL);
    exit(2);
}

if (getenv("UPKEEP_TESTING") !== "1") {
    tolakKoneksiUji("Ditolak: pengujian wajib memakai UPKEEP_TESTING=1.");
}

$fileKoneksiUji = __DIR__ . "/../koneksi.uji.php";

if (!is_file($fileKoneksiUji) || !is_readable($fileKoneksiUji)) {
    tolakKoneksiUji("Ditolak: koneksi.uji.php (implementasi koneksi ter-track untuk pengujian) tidak ditemukan atau tidak dapat dibaca.");
}
