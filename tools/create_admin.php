<?php
/**
 * Membuat akun administrator pertama/baru lewat CLI.
 *
 * Pemakaian:
 *   php tools/create_admin.php
 *
 * Script meminta nama, email, password, dan konfirmasi password lewat STDIN.
 * Password tidak diterima sebagai argumen agar tidak tersimpan di riwayat
 * shell atau terlihat di daftar proses. Password disimpan sebagai hash
 * password_hash(); password tidak ditulis ke layar, log, atau file.
 *
 * Input password interaktif:
 *   - POSIX: disembunyikan dengan stty -echo.
 *   - Windows: disembunyikan dengan PowerShell Read-Host -AsSecureString.
 *   - Bila penyembunyian tidak tersedia, proses berhenti dengan exit code 2
 *     dan instruksi yang jelas; password tidak pernah diminta secara terlihat.
 *
 * Mode pengujian: UPKEEP_TESTING=1 memakai koneksi.uji.php (db_upkeep_test).
 * Mode normal memakai koneksi.php seperti aplikasi.
 */

if (PHP_SAPI !== "cli") {
    http_response_code(404);
    exit(1);
}

$root = dirname(__DIR__);

require $root . "/tools/input.php";

if (getenv("UPKEEP_TESTING") === "1") {
    require $root . "/tests/bootstrap.php";
    require $root . "/koneksi.uji.php";
} else {
    $fileKoneksi = $root . "/koneksi.php";
    if (!is_file($fileKoneksi)) {
        fwrite(STDERR, "File koneksi.php belum ada. Salin koneksi.example.php menjadi koneksi.php terlebih dahulu." . PHP_EOL);
        exit(2);
    }
    require $fileKoneksi;
}

$sttyNonaktif = false;

function pulihkanEcho(): void
{
    if (!empty($GLOBALS["sttyNonaktif"])) {
        @exec("stty echo 2>/dev/null");
        $GLOBALS["sttyNonaktif"] = false;
    }
}
register_shutdown_function("pulihkanEcho");

function bacaTerbuka(string $label): string
{
    fwrite(STDOUT, $label);
    $baris = fgets(STDIN);
    if ($baris === false) {
        throw new RuntimeException("Input tidak tersedia. Proses dihentikan.");
    }
    return rtrim($baris, "\r\n");
}

function bacaTersembunyiUnix(string $label): string
{
    fwrite(STDOUT, $label);

    $keluaran = [];
    $kode = 1;
    exec("stty -echo 2>/dev/null", $keluaran, $kode);

    if ($kode !== 0) {
        fwrite(STDOUT, PHP_EOL);
        throw new RuntimeException(
            "Penyembunyian password (stty) tidak tersedia. Proses dihentikan demi keamanan. " .
            "Gunakan input pipa (stdin) untuk automated testing atau terminal yang mendukung stty."
        );
    }

    $GLOBALS["sttyNonaktif"] = true;
    $baris = fgets(STDIN);
    @exec("stty echo 2>/dev/null");
    $GLOBALS["sttyNonaktif"] = false;
    fwrite(STDOUT, PHP_EOL);

    if ($baris === false) {
        throw new RuntimeException("Input tidak tersedia. Proses dihentikan.");
    }
    return rtrim($baris, "\r\n");
}

function bacaTersembunyiWindows(string $label): string
{
    $prompt = str_replace("'", "''", $label);
    $perintah =
        '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; ' .
        '$s = Read-Host -AsSecureString -Prompt \'' . $prompt . '\'; ' .
        '$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s); ' .
        'try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }';

    $deskriptor = [
        0 => STDIN,
        1 => ["pipe", "w"],
        2 => ["pipe", "w"],
    ];
    $proses = @proc_open(["powershell.exe", "-NoLogo", "-NoProfile", "-Command", $perintah], $deskriptor, $pipa);

    if (!is_resource($proses)) {
        throw new RuntimeException(
            "Penyembunyian password Windows (PowerShell) tidak tersedia. Proses dihentikan demi keamanan. " .
            "Gunakan input pipa (stdin) untuk automated testing atau jalankan di terminal Windows yang memiliki PowerShell."
        );
    }

    $keluaran = stream_get_contents($pipa[1]);
    fclose($pipa[1]);
    stream_get_contents($pipa[2]);
    fclose($pipa[2]);
    $kode = proc_close($proses);
    fwrite(STDOUT, PHP_EOL);

    if ($kode !== 0) {
        throw new RuntimeException(
            "Penyembunyian password Windows (PowerShell) gagal. Proses dihentikan demi keamanan. " .
            "Gunakan input pipa (stdin) untuk automated testing atau jalankan di terminal interaktif Windows."
        );
    }

    $keluaran = preg_replace('/^\xEF\xBB\xBF/', '', (string) $keluaran);
    return rtrim((string) $keluaran, "\r\n");
}

$interaktif = function_exists("stream_isatty") && @stream_isatty(STDIN);
$bacaTersembunyi = $interaktif
    ? pembacaTersembunyi(PHP_OS_FAMILY, "bacaTersembunyiWindows", "bacaTersembunyiUnix")
    : null;

try {
    $nama = trim(bacaInput("Nama administrator: ", false, $interaktif, "bacaTerbuka", null));
    $email = strtolower(trim(bacaInput("Email administrator: ", false, $interaktif, "bacaTerbuka", null)));
    $password = bacaInput("Password administrator (minimal 8 karakter): ", true, $interaktif, "bacaTerbuka", $bacaTersembunyi);
    $konfirmasi = bacaInput("Konfirmasi password: ", true, $interaktif, "bacaTerbuka", $bacaTersembunyi);
} catch (RuntimeException $e) {
    fwrite(STDERR, $e->getMessage() . PHP_EOL);
    exit(2);
}

if ($nama === "" || mb_strlen($nama) > 100) {
    fwrite(STDERR, "Nama wajib diisi dan maksimal 100 karakter." . PHP_EOL);
    exit(1);
}

if (strlen($email) > 100 || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
    fwrite(STDERR, "Masukkan alamat email yang valid." . PHP_EOL);
    exit(1);
}

if (strlen($password) < 8) {
    fwrite(STDERR, "Password minimal 8 karakter." . PHP_EOL);
    exit(1);
}

if ($password !== $konfirmasi) {
    fwrite(STDERR, "Konfirmasi password tidak sama." . PHP_EOL);
    exit(1);
}

try {
    $stmt = $pdo->prepare("SELECT id FROM users WHERE email = :email LIMIT 1");
    $stmt->execute(["email" => $email]);

    if ($stmt->fetch()) {
        fwrite(STDERR, "Email sudah terdaftar. Gunakan email lain." . PHP_EOL);
        exit(1);
    }

    $hashPassword = password_hash($password, PASSWORD_DEFAULT);
    if ($hashPassword === false) {
        throw new RuntimeException("Password gagal diproses.");
    }

    $stmt = $pdo->prepare(
        "INSERT INTO users (nama, email, password, role, tipe, no_induk, unit)
         VALUES (:nama, :email, :password, 'admin', 'tendik', NULL, NULL)"
    );
    $stmt->execute([
        "nama" => $nama,
        "email" => $email,
        "password" => $hashPassword,
    ]);

    fwrite(STDOUT, "Administrator berhasil dibuat: " . $email . PHP_EOL);
} catch (PDOException $e) {
    error_log("Pembuatan administrator Upkeep gagal: " . $e->getMessage());
    fwrite(STDERR, "Gagal menyimpan administrator. Periksa koneksi database dan coba lagi." . PHP_EOL);
    exit(1);
} catch (RuntimeException $e) {
    error_log("Pembuatan administrator Upkeep gagal: " . $e->getMessage());
    fwrite(STDERR, "Gagal membuat administrator. Coba lagi." . PHP_EOL);
    exit(1);
}
