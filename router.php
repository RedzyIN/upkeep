<?php
// Router untuk PHP built-in server (php -S ... -t . router.php).
// Memblokir akses langsung ke folder penyimpanan foto. Foto hanya dilayani
// lewat dashboard/foto.php setelah pemeriksaan login dan hak akses.

$uri = (string) ($_SERVER["REQUEST_URI"] ?? "/");
$path = rawurldecode((string) parse_url($uri, PHP_URL_PATH));
$path = str_replace("\\", "/", $path);

if (preg_match('#(^|/)(uploads|uploads_test)(/|$)#i', $path)) {
    http_response_code(403);
    header("Content-Type: text/plain; charset=utf-8");
    echo "Akses langsung ke folder penyimpanan foto ditolak.";
    return true;
}

// File internal (pengujian, migrasi, seed, tool CLI, dokumentasi, .git,
// skema/dokumen, konfigurasi) tidak boleh diakses langsung melalui web.
$internal = preg_match('#(^|/)(tests|migrations|seeds|tools|docs|\.git)(/|$)#i', $path)
    || preg_match('#(^|/)\.#', $path)
    || preg_match('#\.(sql|md|log|bak|ini|env|example)$#i', $path)
    || preg_match('#(^|/)(koneksi(\.uji)?|config\.local)\.php$#i', $path);

if ($internal) {
    http_response_code(403);
    header("Content-Type: text/plain; charset=utf-8");
    echo "Akses langsung ke file internal ditolak.";
    return true;
}

return false;
