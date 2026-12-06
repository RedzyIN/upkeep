<?php
  // File pusat: cukup `require "init.php";` di baris pertama setiap halaman.
  session_start();
  ob_start();   // tahan output supaya header("Location: ...") aman walau HTML sudah tercetak

  // Alamat web folder proyek (mis. "/lapor-fasilitas/")
  $docRoot = str_replace("\\", "/", realpath($_SERVER["DOCUMENT_ROOT"]));
  $root    = str_replace("\\", "/", realpath(__DIR__));
  define("BASE_URL", rtrim(str_replace($docRoot, "", $root), "/") . "/");

  // Konfigurasi koneksi wajib tersedia sebelum halaman lain dimuat.
  if (!is_file(__DIR__ . "/koneksi.php")) {
    http_response_code(500);
    header("Content-Type: text/plain; charset=utf-8");
    die(
      "File koneksi.php belum ada. Salin koneksi.example.php menjadi koneksi.php " .
      "lalu sesuaikan host, nama database, user, dan password. Lihat README.md."
    );
  }

  require_once __DIR__ . "/koneksi.php";

  // Muat semua file di folder includes/ otomatis (tinggal taruh file baru di sana)
  foreach (glob(__DIR__ . "/includes/*.php") as $file) {
    require_once $file;
  }
