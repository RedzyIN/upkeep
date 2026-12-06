<?php
// Endpoint JSON: laporan aktif dengan kategori & lokasi yang sama.
// Dipakai tambah.js untuk peringatan "sudah ada laporan serupa".
require "../init.php";

header("Content-Type: application/json; charset=utf-8");
header("Cache-Control: no-store");

if (!userLogin()) {
    http_response_code(401);
    echo json_encode(["error" => "Silakan login terlebih dahulu."]);
    exit;
}

$kategoriId = filter_var($_GET["kategori_id"] ?? null, FILTER_VALIDATE_INT, ["options" => ["min_range" => 1]]);
$lokasiId   = filter_var($_GET["lokasi_id"] ?? null, FILTER_VALIDATE_INT, ["options" => ["min_range" => 1]]);

if ($kategoriId === false || $kategoriId === null || $lokasiId === false || $lokasiId === null) {
    http_response_code(400);
    echo json_encode(["error" => "Parameter kategori_id dan lokasi_id tidak valid."]);
    exit;
}

try {
    $sql = "SELECT l.id,
                   l.judul,
                   l.status,
                   DATE(l.created_at) AS tanggal
              FROM laporan l
             WHERE l.kategori_id = :kategori_id
               AND l.lokasi_id   = :lokasi_id
               AND l.status <> 'selesai'";

    $param = [
        "kategori_id" => $kategoriId,
        "lokasi_id"   => $lokasiId,
    ];

    // Pelapor hanya melihat laporannya sendiri; admin melihat semua.
    if (!isAdmin()) {
        $sql .= " AND l.user_id = :user_id";
        $param["user_id"] = (int) userLogin()["id"];
    }

    $sql .= " ORDER BY l.created_at DESC LIMIT 3";

    $stmt = $pdo->prepare($sql);
    $stmt->execute($param);

    echo json_encode(
        $stmt->fetchAll(PDO::FETCH_ASSOC),
        JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE
    );
} catch (Throwable $e) {
    error_log("Cek laporan serupa gagal: " . $e->getMessage());
    http_response_code(500);
    echo json_encode(["error" => "Data laporan serupa gagal dimuat."]);
}
