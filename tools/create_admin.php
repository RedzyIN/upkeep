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
 * Mode pengujian: UPKEEP_TESTING=1 memakai koneksi.uji.php (db_upkeep_test).
 * Mode normal memakai koneksi.php seperti aplikasi.
 */

if (PHP_SAPI !== "cli") {
    http_response_code(404);
    exit(1);
}

$root = dirname(__DIR__);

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

function bacaInput(string $label, bool $rahasia = false): string
{
    fwrite(STDOUT, $label);

    $interaktif = function_exists("stream_isatty") && @stream_isatty(STDIN);
    $pakaiStty = $rahasia && $interaktif && PHP_OS_FAMILY !== "Windows" && function_exists("shell_exec");

    if ($pakaiStty) {
        @shell_exec("stty -echo 2>/dev/null");
    }

    $baris = fgets(STDIN);

    if ($pakaiStty) {
        @shell_exec("stty echo 2>/dev/null");
        fwrite(STDOUT, PHP_EOL);
    }

    if ($baris === false) {
        fwrite(STDERR, PHP_EOL . "Input tidak tersedia." . PHP_EOL);
        exit(2);
    }

    return trim($baris);
}

$nama = bacaInput("Nama administrator: ");
$email = strtolower(bacaInput("Email administrator: "));
$password = bacaInput("Password administrator (minimal 8 karakter): ", true);
$konfirmasi = bacaInput("Konfirmasi password: ", true);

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
