<?php
// Endpoint JSON riwayat status laporan untuk pop-up di laporan.php.
// Hanya dapat diakses pengguna yang sudah login dan berhak atas laporan tersebut.
require "../init.php";

header("Content-Type: application/json; charset=utf-8");
header("Cache-Control: no-store");

function balas(array $data, int $kode = 200): void
{
    http_response_code($kode);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
    exit;
}

if (!userLogin()) {
    balas(["ok" => false, "pesan" => "Silakan login terlebih dahulu."], 401);
}

$idInput = $_GET["id"] ?? null;

$id = filter_var(
    is_string($idInput) || is_int($idInput) ? $idInput : null,
    FILTER_VALIDATE_INT,
    ["options" => ["min_range" => 1]]
);

if ($id === false || $id === null) {
    balas(["ok" => false, "pesan" => "ID laporan tidak valid."], 400);
}

try {
    $stmt = $pdo->prepare(
        "SELECT id, user_id FROM laporan WHERE id = :id LIMIT 1"
    );
    $stmt->execute(["id" => $id]);
    $laporan = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$laporan) {
        balas(["ok" => false, "pesan" => "Laporan tidak ditemukan."], 404);
    }

    $u = userLogin();

    if (
        !isAdmin() &&
        (int) $laporan["user_id"] !== (int) $u["id"]
    ) {
        balas(["ok" => false, "pesan" => "Kamu tidak memiliki akses ke laporan ini."], 403);
    }

    $riwayat = $pdo->prepare(
        "SELECT r.status, r.catatan, r.created_at, u.nama AS oleh
           FROM riwayat_status r
           LEFT JOIN users u ON u.id = r.user_id
          WHERE r.laporan_id = :id
       ORDER BY r.created_at ASC, r.id ASC"
    );
    $riwayat->execute(["id" => $id]);

    balas([
        "ok"      => true,
        "demo"    => false,
        "riwayat" => $riwayat->fetchAll(PDO::FETCH_ASSOC),
    ]);
} catch (Throwable $e) {
    error_log("API riwayat status gagal: " . $e->getMessage());
    balas(["ok" => false, "pesan" => "Riwayat status gagal dimuat."], 500);
}
