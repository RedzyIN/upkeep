<?php
require "../init.php";

// Logout hanya boleh melalui POST dengan token CSRF yang valid.
if ($_SERVER["REQUEST_METHOD"] !== "POST") {
    http_response_code(405);
    header("Allow: POST");
    exit("Metode permintaan tidak diizinkan.");
}

csrfCek();

// Hapus seluruh data pengguna dari sesi.
$_SESSION = [];

// Hapus cookie sesi dari browser dengan atribut yang sama.
if (ini_get("session.use_cookies")) {
    $parameter = session_get_cookie_params();

    setcookie(session_name(), "", [
        "expires" => time() - 42000,
        "path" => $parameter["path"],
        "domain" => $parameter["domain"],
        "secure" => $parameter["secure"],
        "httponly" => $parameter["httponly"],
        "samesite" => $parameter["samesite"] ?? "Lax",
    ]);
}

// Hancurkan sesi PHP.
session_destroy();

// Arahkan pengguna ke halaman login.
header("Location: " . BASE_URL . "auth/login.php");
exit;
