<?php
// Helper uji: jalankan SQL dan cetak hasil sebagai TSV.
require __DIR__ . "/../koneksi.php";
$sql = $argv[1] ?? "";
try {
    $stmt = $pdo->query($sql);
    if ($stmt === false) { exit(1); }
    while ($row = $stmt->fetch(PDO::FETCH_NUM)) {
        echo implode("\t", array_map(fn($v) => $v === null ? "" : $v, $row)), PHP_EOL;
    }
} catch (Throwable $e) {
    fwrite(STDERR, $e->getMessage() . PHP_EOL);
    exit(1);
}
