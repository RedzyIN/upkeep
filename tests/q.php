<?php
// Helper uji: jalankan SQL pada database uji dan cetak hasil sebagai TSV.
// Menolak berjalan bila mode pengujian tidak aktif atau database bukan
// db_upkeep_test, supaya query pengujian tidak pernah menyentuh database
// operasional.

if (getenv("UPKEEP_TESTING") !== "1") {
    fwrite(STDERR, "Ditolak: tests/q.php hanya boleh dijalankan dengan UPKEEP_TESTING=1." . PHP_EOL);
    exit(2);
}

require __DIR__ . "/../koneksi.php";

try {
    $databaseAktif = (string) $pdo->query("SELECT DATABASE()")->fetchColumn();

    if ($databaseAktif !== "db_upkeep_test") {
        fwrite(STDERR, "Ditolak: database aktif '$databaseAktif', bukan db_upkeep_test." . PHP_EOL);
        exit(2);
    }

    $sql = $argv[1] ?? "";

    if (trim($sql) === "") {
        fwrite(STDERR, "SQL kosong." . PHP_EOL);
        exit(1);
    }

    $stmt = $pdo->query($sql);

    if ($stmt === false) {
        exit(1);
    }

    while ($row = $stmt->fetch(PDO::FETCH_NUM)) {
        echo implode("\t", array_map(fn($v) => $v === null ? "" : $v, $row)), PHP_EOL;
    }
} catch (Throwable $e) {
    fwrite(STDERR, $e->getMessage() . PHP_EOL);
    exit(1);
}
