<?php
/**
 * TEMPLATE KONEKSI DATABASE UPKEEP
 * =================================
 *
 * Cara pakai:
 *   1. Salin file ini menjadi `koneksi.php` di folder proyek:
 *        cp koneksi.example.php koneksi.php
 *   2. Sesuaikan host, port, nama database, user, dan password di bawah.
 *   3. Import `database.sql` lewat phpMyAdmin/HeidiSQL.
 *
 * `koneksi.php` TIDAK di-commit (sudah masuk .gitignore).
 *
 * Nilai juga dapat diatur tanpa mengubah file ini, lewat environment
 * variable (DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASS) atau lewat
 * `config.local.php` yang mengembalikan array dengan kunci yang sama.
 *
 * MODE PENGUJIAN (UPKEEP_TESTING=1):
 *   - Aplikasi dan skrip pengujian selalu memakai `koneksi.uji.php` yang
 *     ter-track Git. File `koneksi.php` (termasuk versi lama) tidak pernah
 *     dimuat pada mode pengujian.
 *   - `koneksi.uji.php` mengabaikan `config.local.php` sepenuhnya, sehingga
 *     konfigurasi operasional tidak pernah dipakai oleh pengujian.
 *   - Nilai diambil dari DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASS
 *     dengan default 127.0.0.1:3306 / db_upkeep_test / root / kosong.
 *   - Host wajib lokal (127.0.0.1, localhost, ::1) dan nama database
 *     wajib `db_upkeep_test`. Bila tidak, koneksi ditolak.
 *
 * ---------------------------------------------------------------------
 * XAMPP (Windows)
 *   host = 127.0.0.1   port = 3306   user = root   pass = (kosong)
 *
 * Laragon (Windows)
 *   host = 127.0.0.1   port = 3306   user = root   pass = (kosong)
 *   Jika port MySQL Laragon berbeda, sesuaikan `port`.
 * ---------------------------------------------------------------------
 */

$modeUji = getenv("UPKEEP_TESTING") === "1";

if ($modeUji) {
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
} else {
    $konfigurasi = [
        "host" => "127.0.0.1",
        "port" => "3306",
        "name" => "db_upkeep",   // gunakan db_upkeep_test untuk pengujian
        "user" => "root",
        "pass" => "",
    ];

    // Environment variable (cocok untuk server/CI).
    foreach ([
        "host" => getenv("DB_HOST"),
        "port" => getenv("DB_PORT"),
        "name" => getenv("DB_NAME"),
        "user" => getenv("DB_USER"),
        "pass" => getenv("DB_PASS"),
    ] as $kunci => $nilai) {
        if ($nilai !== false && $nilai !== "") {
            $konfigurasi[$kunci] = $nilai;
        }
    }

    // File konfigurasi lokal opsional (tidak di-commit).
    $fileLokal = __DIR__ . "/config.local.php";
    if (is_file($fileLokal)) {
        $lokal = require $fileLokal;
        if (is_array($lokal)) {
            foreach (["host", "port", "name", "user", "pass"] as $kunci) {
                if (array_key_exists($kunci, $lokal) && $lokal[$kunci] !== null) {
                    $konfigurasi[$kunci] = $lokal[$kunci];
                }
            }
        }
    }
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
    // Detail hanya ke log server, tidak ke browser.
    error_log("Koneksi database Upkeep gagal: " . $e->getMessage());

    if (PHP_SAPI === "cli") {
        fwrite(STDERR, "Koneksi database gagal. Periksa konfigurasi pengujian dan pastikan MySQL sudah berjalan." . PHP_EOL);
        exit(2);
    }

    http_response_code(500);
    header("Content-Type: text/plain; charset=utf-8");
    die(
        "Koneksi database gagal. Periksa konfigurasi koneksi.php " .
        "dan pastikan MySQL sudah berjalan. Lihat README.md bagian " .
        "Konfigurasi Database."
    );
}
