<?php
// Mengembalikan [true, namaFile|null] kalau sukses, atau [false, pesanError].
// Pemakaian:  [$ok, $hasil] = uploadFoto($_FILES["foto"], "laporan");
function uploadFoto(array $file, string $prefix = "foto"): array
{
    $error = $file["error"] ?? UPLOAD_ERR_NO_FILE;

    if ($error === UPLOAD_ERR_NO_FILE) {
        return [true, null];                       // upload bersifat opsional
    }

    if ($error === UPLOAD_ERR_INI_SIZE || $error === UPLOAD_ERR_FORM_SIZE) {
        return [false, "Ukuran foto melebihi batas server."];
    }

    if ($error !== UPLOAD_ERR_OK) {
        return [false, "Upload foto gagal (kode " . (int) $error . ")."];
    }

    if (
        !isset($file["tmp_name"], $file["size"]) ||
        !is_string($file["tmp_name"]) ||
        !is_int($file["size"]) ||
        $file["size"] <= 0
    ) {
        return [false, "Data foto tidak valid."];
    }

    if ($file["size"] > 2 * 1024 * 1024) {
        return [false, "Ukuran foto maksimal 2 MB."];
    }

    if (!is_uploaded_file($file["tmp_name"])) {
        return [false, "Foto tidak berasal dari proses upload."];
    }

    // Cek isi file, bukan nama/ekstensi yang dikirim browser.
    $mime = (new finfo(FILEINFO_MIME_TYPE))->file($file["tmp_name"]);
    $ext  = [
        "image/jpeg" => "jpg",
        "image/png"  => "png",
        "image/webp" => "webp",
    ][$mime] ?? null;

    if (!$ext) {
        return [false, "Format foto harus JPG, PNG, atau WebP."];
    }

    $prefix = preg_replace('/[^a-z0-9_-]/i', '', $prefix) ?: "foto";
    $nama   = $prefix . "_" . bin2hex(random_bytes(8)) . "." . $ext;

    $folder = __DIR__ . "/../uploads/";

    if (!is_dir($folder) || !is_writable($folder)) {
        return [false, "Folder uploads/ tidak ditemukan atau tidak dapat ditulisi."];
    }

    if (!move_uploaded_file($file["tmp_name"], $folder . $nama)) {
        return [false, "Foto gagal disimpan. Periksa izin folder uploads/."];
    }

    return [true, $nama];
}
