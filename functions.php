<?php
/**
 * Kompatibilitas: file ini dulu berisi salinan fungsi umum.
 * Sumber tunggal helper sekarang ada di includes/functions.php yang
 * dimuat otomatis oleh init.php. File ini hanya meneruskan pemuatan
 * agar tidak terjadi "Cannot redeclare function" bila ada kode lama
 * yang masih me-require functions.php di root proyek.
 */
require_once __DIR__ . "/includes/functions.php";
