<?php
// Uji konfigurasi keamanan session (UPK-005) tanpa membuka koneksi database.
// Semua konfigurasi sesi diuji sebelum output apa pun dicetak.

require __DIR__ . "/../includes/session_security.php";

$pass = 0;
$fail = 0;
$log = [];

function ok(string $nama): void
{
    global $pass, $log;
    $pass++;
    $log[] = "PASS | $nama";
}

function bad(string $nama, string $detail): void
{
    global $fail, $log;
    $fail++;
    $log[] = "FAIL | $nama | $detail";
}

function check(string $nama, string $dapat, string $harap): void
{
    if ($dapat === $harap) {
        ok($nama);
    } else {
        bad($nama, "harap=$harap dapat=$dapat");
    }
}

// 1. Deteksi HTTPS untuk permintaan lokal HTTP dan HTTPS.
$_SERVER["HTTPS"] = "off";
$_SERVER["SERVER_PORT"] = "8081";
check("Permintaan HTTP lokal tidak dianggap HTTPS", permintaanHttps() ? "ya" : "tidak", "tidak");

$_SERVER["HTTPS"] = "on";
check("Permintaan HTTPS terdeteksi", permintaanHttps() ? "ya" : "tidak", "ya");

unset($_SERVER["HTTPS"]);
$_SERVER["SERVER_PORT"] = "443";
check("Port 443 terdeteksi sebagai HTTPS", permintaanHttps() ? "ya" : "tidak", "ya");

// 2. Konfigurasi cookie session untuk HTTP (lokal) dan HTTPS.
$_SERVER["HTTPS"] = "off";
$_SERVER["SERVER_PORT"] = "8081";
konfigurasiSesi(false);
$p = session_get_cookie_params();

check("Cookie HttpOnly aktif", !empty($p["httponly"]) ? "ya" : "tidak", "ya");
check("Cookie SameSite Lax", (string) ($p["samesite"] ?? ""), "Lax");
check("Cookie tidak Secure pada HTTP lokal", !empty($p["secure"]) ? "ya" : "tidak", "tidak");
check("session.use_strict_mode aktif", ini_get("session.use_strict_mode"), "1");
check("session.use_only_cookies aktif", ini_get("session.use_only_cookies"), "1");

konfigurasiSesi(true);
$p = session_get_cookie_params();
check("Cookie Secure aktif pada HTTPS", !empty($p["secure"]) ? "ya" : "tidak", "ya");
check("Cookie HttpOnly tetap aktif pada HTTPS", !empty($p["httponly"]) ? "ya" : "tidak", "ya");
check("Cookie SameSite tetap Lax pada HTTPS", (string) ($p["samesite"] ?? ""), "Lax");

foreach ($log as $baris) {
    echo $baris . PHP_EOL;
}
echo "----------------------------------------" . PHP_EOL;
echo "TOTAL PASS=$pass FAIL=$fail SKIPPED=0" . PHP_EOL;
exit($fail > 0 ? 1 : 0);
