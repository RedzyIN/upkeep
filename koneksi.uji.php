<?php
/**
 * KONEKSI DATABASE KHUSUS MODE PENGUJIAN (UPKEEP_TESTING=1)
 * ==========================================================
 *
 * File ini ter-track Git dan selalu dipakai oleh init.php, tests/q.php, dan
 * tests/e2e.sh saat UPKEEP_TESTING=1. koneksi.php lokal tidak pernah dimuat
 * pada mode pengujian, sehingga konfigurasi operasional (termasuk versi lama
 * koneksi.php) tidak dapat terbuka.
 *
 * Aturan:
 *   - config.local.php diabaikan sepenuhnya.
 *   - Nilai diambil dari DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASS.
 *   - Host wajib lokal (127.0.0.1, localhost, ::1) dan nama database wajib
 *     db_upkeep_test. Bila tidak, koneksi ditolak sebelum PDO dibuat.
 */

if (getenv("UPKEEP_TESTING") !== "1") {
    if (PHP_SAPI === "cli") {
        fwrite(STDERR, "Ditolak: koneksi.uji.php hanya untuk UPKEEP_TESTING=1." . PHP_EOL);
        exit(2);
    }

    http_response_code(500);
    header("Content-Type: text/plain; charset=utf-8");
    die("Ditolak: koneksi.uji.php hanya untuk UPKEEP_TESTING=1.");
}

$passUji = getenv("DB_PASS");

$konfigurasi = [
    "host" => getenv("DB_HOST") ?: "127.0.0.1",
    "port" => getenv("DB_PORT") ?: "3306",
    "name" => getenv("DB_NAME") ?: "db_upkeep_test",
    "user" => getenv("DB_USER") ?: "root",
    "pass" => $passUji === false ? "" : $passUji,
];

$hostLokal = in_array(strtolower($konfigurasi["host"]), ["127.0.0.1", "localhost", "::1"], true);
$namaUji   = $konfigurasi["name"] === "db_upkeep_test";

if (!$hostLokal || !$namaUji) {
    error_log("Konfigurasi pengujian ditolak: host={$konfigurasi["host"]} name={$konfigurasi["name"]}");

    if (PHP_SAPI === "cli") {
        fwrite(STDERR, "Konfigurasi pengujian ditolak: hanya host lokal dan database db_upkeep_test yang diizinkan." . PHP_EOL);
        exit(2);
    }

    http_response_code(500);
    header("Content-Type: text/plain; charset=utf-8");
    die("Konfigurasi pengujian ditolak: hanya host lokal dan database db_upkeep_test yang diizinkan.");
}

$dsn = sprintf(
    "mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4",
    $konfigurasi["host"],
    $konfigurasi["port"],
    $konfigurasi["name"]
);

try {
    $pdo = new PDO($dsn, $konfigurasi["user"], $konfigurasi["pass"], [
        PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES   => false,
    ]);
} catch (PDOException $e) {
    error_log("Koneksi database Upkeep gagal: " . $e->getMessage());

    if (PHP_SAPI === "cli") {
        fwrite(STDERR, "Koneksi database gagal. Periksa konfigurasi pengujian dan pastikan MySQL sudah berjalan." . PHP_EOL);
        exit(2);
    }

    http_response_code(500);
    header("Content-Type: text/plain; charset=utf-8");
    die(
        "Koneksi database gagal. Periksa konfigurasi pengujian " .
        "dan pastikan MySQL sudah berjalan. Lihat README.md bagian " .
        "Konfigurasi Database."
    );
}
