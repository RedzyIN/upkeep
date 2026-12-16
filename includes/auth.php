<?php
function userLogin() {                    // null kalau belum login
  return $_SESSION["user"] ?? null;
}

function loginUser(array $row) {          // panggil setelah password_verify() berhasil
  session_regenerate_id(true);
  $_SESSION["user"] = [
    "id"    => (int) $row["id"],
    "nama"  => $row["nama"],
    "email" => $row["email"] ?? null,
    "role"  => $row["role"],
  ];
}

function wajibLogin() {
  if (!userLogin()) {
    setFlash("warning", "Silakan login terlebih dahulu.");
    redirect(BASE_URL . "auth/login.php");
  }
}

function wajibAdmin() {
  wajibLogin();
  if ((userLogin()["role"] ?? "") !== "admin") {
    setFlash("error", "Halaman ini khusus admin.");
    redirect(BASE_URL . "dashboard/dashboard.php");
  }
}

function wajibTamu() {
  if (userLogin()) redirect(BASE_URL . "dashboard/dashboard.php");
}

function isAdmin(): bool {
  return (userLogin()["role"] ?? "") === "admin";
}

// ===== Rate limiting login =====
// 5 percobaan gagal per kombinasi email+IP dalam 15 menit. Disimpan di MySQL
// agar tetap berlaku walau pengguna membuat session baru.
const LOGIN_MAKS_GAGAL = 5;
const LOGIN_JENDELA_DETIK = 900;

function kunciLogin(string $email, string $ip): string {
  return hash("sha256", strtolower(trim($email)) . "|" . trim($ip));
}

function sisaPembatasanLogin(PDO $pdo, string $kunci): int {
  $stmt = $pdo->prepare(
    "SELECT COUNT(*) AS jumlah,
            COALESCE(MAX(TIMESTAMPDIFF(SECOND, waktu, NOW())), 0) AS umur
       FROM login_attempts
      WHERE kunci = :kunci
        AND waktu >= DATE_SUB(NOW(), INTERVAL " . LOGIN_JENDELA_DETIK . " SECOND)"
  );
  $stmt->execute(["kunci" => $kunci]);
  $row = $stmt->fetch(PDO::FETCH_ASSOC) ?: [];

  if ((int) ($row["jumlah"] ?? 0) < LOGIN_MAKS_GAGAL) {
    return 0;
  }

  $umur = max(0, (int) ($row["umur"] ?? 0));
  return max(1, LOGIN_JENDELA_DETIK - $umur);
}

function catatLoginGagal(PDO $pdo, string $kunci): void {
  $bersih = $pdo->prepare(
    "DELETE FROM login_attempts
      WHERE kunci = :kunci
        AND waktu < DATE_SUB(NOW(), INTERVAL " . LOGIN_JENDELA_DETIK . " SECOND)"
  );
  $bersih->execute(["kunci" => $kunci]);

  $stmt = $pdo->prepare("INSERT INTO login_attempts (kunci) VALUES (:kunci)");
  $stmt->execute(["kunci" => $kunci]);
}

function hapusLoginGagal(PDO $pdo, string $kunci): void {
  $stmt = $pdo->prepare("DELETE FROM login_attempts WHERE kunci = :kunci");
  $stmt->execute(["kunci" => $kunci]);
}
