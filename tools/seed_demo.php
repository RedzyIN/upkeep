<?php
/**
 * Memuat seed data demo ke database demo/pengujian yang kosong.
 *
 * Pemakaian:
 *   php tools/seed_demo.php --database=db_upkeep_demo
 *   php tools/seed_demo.php --database=db_upkeep_test
 *
 * Keamanan:
 *   - Target database wajib salah satu dari db_upkeep_demo, db_upkeep_test,
 *     atau db_upkeep_install_test. Database operasional (db_upkeep) ditolak.
 *   - Host wajib lokal (127.0.0.1, localhost, ::1).
 *   - Database target wajib sudah berisi skema dan masih kosong.
 *   - Validasi dilakukan sebelum INSERT; file seeds/demo.sql tidak memilih
 *     database sendiri (tanpa USE) dan memakai pencarian relasi berdasarkan
 *     email/nama, bukan ID hard-coded.
 */

if (PHP_SAPI !== "cli") {
    http_response_code(404);
    exit(1);
}

$root = dirname(__DIR__);
$tujuanDiizinkan = ["db_upkeep_demo", "db_upkeep_test", "db_upkeep_install_test"];

$target = null;
foreach (array_slice($argv, 1) as $argumen) {
    if (strpos($argumen, "--database=") === 0) {
        $target = substr($argumen, strlen("--database="));
    }
}

if ($target === null || !in_array($target, $tujuanDiizinkan, true)) {
    fwrite(
        STDERR,
        "Ditolak: target database harus salah satu dari " . implode(", ", $tujuanDiizinkan) . ". " .
        "Database operasional tidak boleh diisi data demo." . PHP_EOL
    );
    exit(2);
}

$host = getenv("DB_HOST") ?: "127.0.0.1";
if (!in_array(strtolower($host), ["127.0.0.1", "localhost", "::1"], true)) {
    fwrite(STDERR, "Ditolak: seed demo hanya boleh memakai MySQL lokal." . PHP_EOL);
    exit(2);
}

$port = getenv("DB_PORT") ?: "3306";
$user = getenv("DB_USER") ?: "root";
$pass = getenv("DB_PASS");
$pass = $pass === false ? "" : $pass;

$fileSeed = $root . "/seeds/demo.sql";
$sql = @file_get_contents($fileSeed);
if ($sql === false) {
    fwrite(STDERR, "Gagal membaca seeds/demo.sql." . PHP_EOL);
    exit(2);
}

try {
    $dsn = sprintf("mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4", $host, $port, $target);
    $pdo = new PDO($dsn, $user, $pass, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::MYSQL_ATTR_MULTI_STATEMENTS => true,
    ]);

    $databaseAktif = (string) $pdo->query("SELECT DATABASE()")->fetchColumn();
    if ($databaseAktif !== $target) {
        fwrite(STDERR, "Ditolak: database aktif '$databaseAktif' bukan target '$target'." . PHP_EOL);
        exit(2);
    }

    $jumlahIsi = (int) $pdo->query(
        "SELECT (SELECT COUNT(*) FROM users) + (SELECT COUNT(*) FROM kategori) + " .
        "(SELECT COUNT(*) FROM lokasi) + (SELECT COUNT(*) FROM laporan) + " .
        "(SELECT COUNT(*) FROM riwayat_status) + (SELECT COUNT(*) FROM login_attempts)"
    )->fetchColumn();

    if ($jumlahIsi > 0) {
        fwrite(STDERR, "Ditolak: seed demo hanya boleh dimuat ke database yang masih kosong." . PHP_EOL);
        exit(2);
    }

    $pdo->beginTransaction();
    $pdo->exec($sql);
    $pdo->commit();

    fwrite(STDOUT, "Seed demo berhasil dimuat ke database " . $target . PHP_EOL);
} catch (PDOException $e) {
    if (isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log("Seed demo Upkeep gagal: " . $e->getMessage());
    fwrite(STDERR, "Gagal memuat seed demo. Pastikan database target ada, berisi skema lengkap, dan MySQL berjalan." . PHP_EOL);
    exit(1);
}
