<?php
require "../init.php";

wajibLogin();

$u = userLogin();
$admin = isAdmin();

function tolakFoto(int $kode, string $pesan): void
{
    http_response_code($kode);
    header("Content-Type: text/plain; charset=utf-8");
    header("X-Content-Type-Options: nosniff");
    echo $pesan;
    exit;
}

$idInput = $_GET["id"] ?? null;
$id = filter_var(
    is_string($idInput) ? $idInput : null,
    FILTER_VALIDATE_INT,
    ["options" => ["min_range" => 1]]
);

if ($id === false || $id === null) {
    tolakFoto(400, "ID laporan tidak valid.");
}

$jenis = $_GET["jenis"] ?? null;
if (!is_string($jenis) || !in_array($jenis, ["foto", "selesai"], true)) {
    tolakFoto(400, "Jenis foto tidak valid.");
}

$file = $_GET["file"] ?? null;
if (!is_string($file) || !namaFotoValid($file)) {
    tolakFoto(400, "Nama file foto tidak valid.");
}

try {
    $stmt = $pdo->prepare(
        "SELECT id, user_id, foto, foto_selesai
           FROM laporan
          WHERE id = :id
          LIMIT 1"
    );
    $stmt->execute(["id" => $id]);
    $laporan = $stmt->fetch(PDO::FETCH_ASSOC);
} catch (Throwable $e) {
    error_log("Ambil foto laporan gagal: " . $e->getMessage());
    tolakFoto(500, "Foto gagal dimuat.");
}

if (!$laporan) {
    tolakFoto(404, "Laporan tidak ditemukan.");
}

if (!$admin && (int) $laporan["user_id"] !== (int) $u["id"]) {
    tolakFoto(403, "Kamu tidak memiliki akses ke foto ini.");
}

$kolom = $jenis === "selesai" ? "foto_selesai" : "foto";
$namaTersimpan = (string) ($laporan[$kolom] ?? "");

if ($namaTersimpan === "" || !hash_equals($namaTersimpan, $file)) {
    tolakFoto(404, "Foto tidak ditemukan.");
}

if (!namaFotoValid($namaTersimpan)) {
    tolakFoto(404, "Foto tidak ditemukan.");
}

$folder = realpath(folderUpload());
if ($folder === false || !is_dir($folder)) {
    tolakFoto(404, "Foto tidak ditemukan.");
}

$path = realpath($folder . DIRECTORY_SEPARATOR . $namaTersimpan);
if ($path === false || !is_file($path)) {
    tolakFoto(404, "Foto tidak ditemukan.");
}

$awalanFolder = rtrim($folder, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR;
if (strpos($path, $awalanFolder) !== 0) {
    tolakFoto(404, "Foto tidak ditemukan.");
}

$mime = (new finfo(FILEINFO_MIME_TYPE))->file($path);
$jenisKonten = [
    "image/jpeg" => "image/jpeg",
    "image/png" => "image/png",
    "image/webp" => "image/webp",
][$mime] ?? null;

if ($jenisKonten === null) {
    tolakFoto(404, "Foto tidak ditemukan.");
}

header("Content-Type: " . $jenisKonten);
header("Content-Length: " . filesize($path));
header("Content-Disposition: inline; filename=\"" . $namaTersimpan . "\"");
header("X-Content-Type-Options: nosniff");
header("Cache-Control: private, no-store, max-age=0");
readfile($path);
exit;
