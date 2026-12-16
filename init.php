<?php
  // File pusat: cukup `require "init.php";` di baris pertama setiap halaman.
  require_once __DIR__ . "/includes/session_security.php";
  konfigurasiSesi(permintaanHttps());
  session_start();
  ob_start();   // tahan output supaya header("Location: ...") aman walau HTML sudah tercetak

  // Alamat web folder proyek (mis. "/lapor-fasilitas/")
  $docRoot = str_replace("\\", "/", realpath($_SERVER["DOCUMENT_ROOT"]));
  $root    = str_replace("\\", "/", realpath(__DIR__));
  define("BASE_URL", rtrim(str_replace($docRoot, "", $root), "/") . "/");

  // Konfigurasi koneksi wajib tersedia sebelum halaman lain dimuat.
  // Mode pengujian selalu memakai implementasi ter-track koneksi.uji.php
  // sehingga koneksi.php lokal (termasuk versi lama) tidak pernah dimuat.
  $modeUji = getenv("UPKEEP_TESTING") === "1";
  $fileKoneksi = __DIR__ . ($modeUji ? "/koneksi.uji.php" : "/koneksi.php");

  if (!is_file($fileKoneksi)) {
    http_response_code(500);
    header("Content-Type: text/plain; charset=utf-8");
    die($modeUji
      ? "File koneksi.uji.php tidak ditemukan. File ini ter-track Git dan wajib ada untuk mode pengujian."
      : "File koneksi.php belum ada. Salin koneksi.example.php menjadi koneksi.php " .
        "lalu sesuaikan host, nama database, user, dan password. Lihat README.md."
    );
  }

  require_once $fileKoneksi;

  // Muat semua file di folder includes/ otomatis (tinggal taruh file baru di sana)
  foreach (glob(__DIR__ . "/includes/*.php") as $file) {
    require_once $file;
  }
