<?php
// Router untuk PHP built-in server (php -S ... -t . router.php).
// Memblokir akses langsung ke folder penyimpanan foto. Foto hanya dilayani
// lewat dashboard/foto.php setelah pemeriksaan login dan hak akses.

$uri = (string) ($_SERVER["REQUEST_URI"] ?? "/");
$path = rawurldecode((string) parse_url($uri, PHP_URL_PATH));
$path = str_replace("\\", "/", $path);

// Probe khusus browser test (REV-012). Hanya ada pada mode pengujian.
// Test harness memakai endpoint ini untuk memastikan server HTTP yang dituju
// benar-benar memakai UPKEEP_TESTING=1, db_upkeep_test, dan uploads_test
// sebelum reset database atau menghapus file.
if ($path === "/__upkeep_test_probe") {
    header("Content-Type: application/json; charset=utf-8");
    header("Cache-Control: no-store");

    if (getenv("UPKEEP_TESTING") !== "1") {
        http_response_code(404);
        echo json_encode(["ok" => false, "error" => "bukan mode pengujian"]);
        return true;
    }

    $dbHost = getenv("DB_HOST") ?: "127.0.0.1";
    $dbPort = getenv("DB_PORT") ?: "3306";
    $dbName = getenv("DB_NAME") ?: "db_upkeep_test";
    $dbUser = getenv("DB_USER") ?: "root";
    $dbPass = getenv("DB_PASS");
    $dbPass = $dbPass === false ? "" : $dbPass;

    $hostLokal = in_array(strtolower($dbHost), ["127.0.0.1", "localhost", "::1"], true);
    $connected = false;
    $activeDb = null;

    if ($hostLokal && $dbName === "db_upkeep_test") {
        try {
            $probePdo = new PDO(
                sprintf("mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4", $dbHost, $dbPort, $dbName),
                $dbUser,
                $dbPass,
                [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
            );
            $activeDb = (string) $probePdo->query("SELECT DATABASE()")->fetchColumn();
            $connected = $activeDb === "db_upkeep_test";
        } catch (Throwable $e) {
            $connected = false;
        }
    }

    echo json_encode([
        "ok" => true,
        "testing" => true,
        "db_host" => $dbHost,
        "db_host_local" => $hostLokal,
        "db_name_env" => $dbName,
        "connected" => $connected,
        "active_database" => $activeDb,
        "upload_dir" => "uploads_test",
    ]);
    return true;
}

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
    || preg_match('#(^|/)(koneksi(\.uji|\.example)?|config\.local)\.php$#i', $path);

if ($internal) {
    http_response_code(403);
    header("Content-Type: text/plain; charset=utf-8");
    echo "Akses langsung ke file internal ditolak.";
    return true;
}

return false;
