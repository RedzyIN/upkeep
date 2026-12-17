#!/usr/bin/env bash
# Verifikasi perlindungan folder uploads/ dan uploads_test/ melalui Apache
# (mod_php), memakai foto uji yang benar-benar ada di folder uploads_test/.
#
# Lingkungan uji:
#   - Hanya database db_upkeep_test pada MySQL lokal.
#   - Folder operasional uploads/ tidak dibuat/diubah/dihapus isinya.
#   - Folder uploads_test/ memakai .htaccess penolak akses yang sama.
#
# Prasyarat:
#   - MySQL uji berjalan di 127.0.0.1 (default port 3307).
#   - HTTPD_BIN menunjuk ke httpd.exe Apache 2.4 (dengan mod_php).
#   - PHP_BIN menunjuk ke php.exe yang punya php8apache2_4.dll di foldernya.
#   - Port uji Apache (default 8099) belum dipakai.
#
# Variabel opsional:
#   HTTPD_BIN, PHP_BIN, MYSQL_BIN, DB_HOST, DB_PORT, DB_NAME (wajib
#   db_upkeep_test), DB_USER, DB_PASS, APACHE_TEST_PORT (default 8099).

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

PHP_BIN="${PHP_BIN:-php}"
MYSQL_BIN="${MYSQL_BIN:-mysql}"
HTTPD_BIN="${HTTPD_BIN:-httpd}"
DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-3307}"
DB_NAME="${DB_NAME:-db_upkeep_test}"
DB_USER="${DB_USER:-root}"
DB_PASS="${DB_PASS:-}"
PORT="${APACHE_TEST_PORT:-8099}"
BASE="http://127.0.0.1:${PORT}"
UPLOAD_DIR="$ROOT/uploads_test"

export UPKEEP_TESTING=1 DB_HOST DB_PORT DB_NAME DB_USER DB_PASS

abort() {
  printf 'ABORT | %s\n' "$1" >&2
  exit 2
}

ok()   { PASS=$((PASS+1)); printf 'PASS | %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL | %s | %s\n' "$1" "$2"; }
check(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "harap=$3 dapat=$2"; fi; }
has()  { if grep -q -- "$3" "$2"; then ok "$1"; else bad "$1" "teks '$3' tidak ada di $2"; fi; }

siapkan_upload_test() {
  mkdir -p "$UPLOAD_DIR" || abort "Gagal membuat folder upload pengujian."
  cp "$ROOT/uploads/.htaccess" "$UPLOAD_DIR/.htaccess" \
    || abort "Gagal memasang .htaccess pelindung di folder upload pengujian."
}

bersihkan_upload_test() {
  [ -d "$UPLOAD_DIR" ] || return 0
  for f in "$UPLOAD_DIR"/* "$UPLOAD_DIR"/.[!.]* "$UPLOAD_DIR"/..?*; do
    [ -e "$f" ] || continue
    [ "$f" = "$UPLOAD_DIR/.htaccess" ] && continue
    rm -rf "$f"
  done
}

case "$DB_HOST" in
  127.0.0.1|localhost|::1) ;;
  *) abort "DB_HOST='$DB_HOST' bukan host lokal." ;;
esac
[ "$DB_NAME" = "db_upkeep_test" ] || abort "DB_NAME='$DB_NAME' ditolak; wajib db_upkeep_test."
[ "$UPLOAD_DIR" = "$ROOT/uploads_test" ] || abort "Folder upload pengujian tidak valid."

command -v "$PHP_BIN" >/dev/null 2>&1 || abort "PHP tidak ditemukan: $PHP_BIN (set PHP_BIN)."
command -v "$MYSQL_BIN" >/dev/null 2>&1 || abort "Klien mysql tidak ditemukan: $MYSQL_BIN (set MYSQL_BIN)."
command -v "$HTTPD_BIN" >/dev/null 2>&1 || abort "Apache tidak ditemukan: $HTTPD_BIN (set HTTPD_BIN ke httpd.exe)."

if command -v cygpath >/dev/null 2>&1; then
  WIN="$(cygpath -m "$(mktemp -d "${TMPDIR:-/tmp}/upkeep_apache.XXXXXX")")" \
    || abort "Gagal membuat direktori sementara."
  DIR_UNIX="$(cygpath -u "$WIN")"
  ROOT_WIN="$(cygpath -m "$ROOT")"
  PHP_DIR_WIN="$(cygpath -m "$(cd "$(dirname "$PHP_BIN")" && pwd)")"
  HTTPD_BIN_ABS="$(command -v "$HTTPD_BIN")"
  HTTPD_DIR_WIN="$(cygpath -m "$(cd "$(dirname "$HTTPD_BIN_ABS")/.." && pwd)")"
else
  DIR_UNIX="$(mktemp -d "${TMPDIR:-/tmp}/upkeep_apache.XXXXXX")" \
    || abort "Gagal membuat direktori sementara."
  WIN="$DIR_UNIX"
  ROOT_WIN="$ROOT"
  PHP_DIR_WIN="$(cd "$(dirname "$PHP_BIN")" && pwd)"
  HTTPD_BIN_ABS="$(command -v "$HTTPD_BIN")"
  HTTPD_DIR_WIN="$(cd "$(dirname "$HTTPD_BIN_ABS")/.." && pwd)"
fi
HTTPD_BIN_ABS="$(command -v "$HTTPD_BIN")"

PHP_MOD="$PHP_DIR_WIN/php8apache2_4.dll"
[ -f "$PHP_MOD" ] \
  || abort "Modul Apache PHP tidak ditemukan: $PHP_MOD"

MODULES_DIR="$HTTPD_DIR_WIN/modules"
[ -d "$MODULES_DIR" ] || abort "Folder modul Apache tidak ditemukan: $MODULES_DIR"

# Port Apache uji harus bebas sebelum menyentuh database/folder.
if ! PORT_CHECK_OUT="$("$PHP_BIN" -r '
$c=@stream_socket_client("tcp://127.0.0.1:".$argv[1], $e, $m, 1);
if ($c) { fclose($c); fwrite(STDERR, "port ".$argv[1]." sudah menerima koneksi"); exit(1); }
$s=@stream_socket_server("tcp://127.0.0.1:".$argv[1], $e, $m);
if (!$s) { fwrite(STDERR, $m ?: "port tidak dapat dipakai"); exit(1); }
fclose($s);
' "$PORT" 2>&1)"; then
  abort "Port $PORT sudah dipakai proses lain ($PORT_CHECK_OUT). Set APACHE_TEST_PORT ke port lain."
fi

"$MYSQL_BIN" --protocol=TCP -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -e "SELECT 1;" >/dev/null 2>"$DIR_UNIX/mysql.err" \
  || abort "MySQL uji tidak dapat dihubungi di $DB_HOST:$DB_PORT. $(cat "$DIR_UNIX/mysql.err")"
if [ -n "$DB_PASS" ]; then
  export MYSQL_PWD="$DB_PASS"
fi

PHP_BIN="$PHP_BIN" MYSQL_BIN="$MYSQL_BIN" bash "$ROOT/tests/reset_database.sh" >/dev/null 2>"$DIR_UNIX/reset.err" \
  || abort "Gagal menyiapkan database uji. $(cat "$DIR_UNIX/reset.err")"

OP_BEFORE="$(ls -A uploads 2>/dev/null | sort | tr '\n' '|')"

SERVER_PID=""
ISOLATED_OK=0
cleanup() {
  if [ -n "$SERVER_PID" ]; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  if [ "$ISOLATED_OK" = "1" ] && [ "$UPLOAD_DIR" = "$ROOT/uploads_test" ]; then
    bersihkan_upload_test
    if [ ! -f "$UPLOAD_DIR/.htaccess" ]; then
      siapkan_upload_test
    fi
  fi
  if [ -n "${DIR_UNIX:-}" ] && [ -d "$DIR_UNIX" ]; then
    rm -rf "$DIR_UNIX"
  fi
}
trap cleanup EXIT

bersihkan_upload_test
siapkan_upload_test
ISOLATED_OK=1

# Salinan proyek terisolasi: foto nyata di uploads/ mode normal diuji di sini,
# bukan di folder uploads/ operasional proyek.
ISO_UNIX="$DIR_UNIX/isolasi_proyek"
ISO_WIN="$WIN/isolasi_proyek"
mkdir -p "$ISO_UNIX" || abort "Gagal membuat salinan proyek terisolasi."
( cd "$ROOT" && tar --exclude='./.git' --exclude='./uploads_test' --exclude='./tests/browser/node_modules' --exclude='./tmp' --exclude='./uploads/*' -cf - . ) \
  | ( cd "$ISO_UNIX" && tar -xf - ) || abort "Gagal menyalin proyek ke folder terisolasi."
mkdir -p "$ISO_UNIX/uploads" "$ISO_UNIX/uploads_test"
cp "$ROOT/uploads/.htaccess" "$ISO_UNIX/uploads/.htaccess" \
  || abort "Gagal memasang .htaccess di uploads salinan terisolasi."
cp "$ROOT/uploads_test/.htaccess" "$ISO_UNIX/uploads_test/.htaccess" \
  || abort "Gagal memasang .htaccess di uploads_test salinan terisolasi."
printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82' > "$ISO_UNIX/uploads/foto_operasional_uji.png"

CONF="$DIR_UNIX/httpd.conf"
{
  printf 'ServerRoot "%s"\n' "$HTTPD_DIR_WIN"
  printf 'Listen 127.0.0.1:%s\n' "$PORT"
  printf 'ServerName 127.0.0.1:%s\n' "$PORT"
  printf 'PidFile "%s/httpd.pid"\n' "$WIN"
  printf 'ErrorLog "%s/apache_error.log"\n' "$WIN"
  printf 'LogLevel warn\n'
  printf 'LoadModule access_compat_module "%s/mod_access_compat.so"\n' "$MODULES_DIR"
  printf 'LoadModule authn_core_module "%s/mod_authn_core.so"\n' "$MODULES_DIR"
  printf 'LoadModule authz_core_module "%s/mod_authz_core.so"\n' "$MODULES_DIR"
  printf 'LoadModule authz_host_module "%s/mod_authz_host.so"\n' "$MODULES_DIR"
  printf 'LoadModule mime_module "%s/mod_mime.so"\n' "$MODULES_DIR"
  printf 'LoadModule dir_module "%s/mod_dir.so"\n' "$MODULES_DIR"
  printf 'LoadModule log_config_module "%s/mod_log_config.so"\n' "$MODULES_DIR"
  if [ -f "$MODULES_DIR/mod_alias.so" ]; then
    printf 'LoadModule alias_module "%s/mod_alias.so"\n' "$MODULES_DIR"
  fi
  if [ -f "$MODULES_DIR/mod_rewrite.so" ]; then
    printf 'LoadModule rewrite_module "%s/mod_rewrite.so"\n' "$MODULES_DIR"
  fi
  if [ -f "${PHP_DIR_WIN}/libcrypto-3-x64.dll" ]; then
    printf 'LoadFile "%s/libcrypto-3-x64.dll"\n' "$PHP_DIR_WIN"
  fi
  if [ -f "${PHP_DIR_WIN}/libssl-3-x64.dll" ]; then
    printf 'LoadFile "%s/libssl-3-x64.dll"\n' "$PHP_DIR_WIN"
  fi
  printf 'LoadModule php_module "%s"\n' "$PHP_MOD"
  printf 'PHPIniDir "%s"\n' "$PHP_DIR_WIN"
  printf '<IfModule mime_module>\n'
  printf '  AddType application/x-httpd-php .php\n'
  printf '  AddType image/png .png\n'
  printf '</IfModule>\n'
  printf 'DocumentRoot "%s"\n' "$ROOT_WIN"
  printf '<Directory "%s">\n' "$ROOT_WIN"
  printf '  AllowOverride All\n'
  printf '  Options FollowSymLinks\n'
  printf '  Require all granted\n'
  printf '  DirectoryIndex index.php\n'
  printf '</Directory>\n'
  # Salinan proyek terisolasi untuk menguji uploads/ mode normal (foto nyata)
  # tanpa menyentuh folder uploads/ operasional.
  printf 'Alias /isolasi "%s"\n' "$ISO_WIN"
  printf '<Directory "%s">\n' "$ISO_WIN"
  printf '  AllowOverride All\n'
  printf '  Options FollowSymLinks\n'
  printf '  Require all granted\n'
  printf '</Directory>\n'
} > "$CONF"

"$HTTPD_BIN_ABS" -f "$CONF" -t > "$DIR_UNIX/httpd_test.log" 2>&1 \
  || abort "Konfigurasi Apache uji tidak valid: $(cat "$DIR_UNIX/httpd_test.log")"

"$HTTPD_BIN_ABS" -f "$CONF" -X > "$DIR_UNIX/apache.log" 2>&1 &
SERVER_PID=$!

# Prasyarat proteksi tidak boleh diam-diam nonaktif: pastikan modul wajib
# benar-benar termuat pada konfigurasi Apache yang dipakai.
"$HTTPD_BIN_ABS" -f "$CONF" -M > "$DIR_UNIX/modules.txt" 2>&1 \
  || abort "Gagal membaca daftar modul Apache: $(cat "$DIR_UNIX/modules.txt")"

READY=0
for _ in $(seq 1 50); do
  HTTP_SEEN="$(curl -s --max-time 1 -o /dev/null -w '%{http_code}' "$BASE/index.php" || true)"
  if [ "$HTTP_SEEN" = "200" ]; then
    READY=1
    break
  fi
  sleep 0.2
done
if [ "$READY" != "1" ]; then
  cat "$DIR_UNIX/apache.log" >&2
  cat "$DIR_UNIX/apache_error.log" >&2 2>/dev/null || true
  abort "Apache uji gagal dimulai di $BASE."
fi

PASS=0; FAIL=0

token() { # $1 = html file
  grep -o 'name="csrf" value="[a-f0-9]*"' "$1" | head -1 | sed 's/.*value="//;s/"//'
}
code() { # $1 jar, $2 path
  curl -s -b "$DIR_UNIX/jar_$1" -c "$DIR_UNIX/jar_$1" -o "$DIR_UNIX/out.html" -w "%{http_code}" "$2"
}

S=$(curl -s -o "$DIR_UNIX/index.html" -w "%{http_code}" "$BASE/index.php")
check "Aplikasi dapat dibuka melalui Apache" "$S" "200"

# Aktual foto uji (PNG 1x1) di direktori sementara, lalu diunggah lewat Apache.
printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82' > "$DIR_UNIX/foto.png"

# Login pelapor (seed demo).
code pel "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR_UNIX/out.html")
S=$(curl -s -b "$DIR_UNIX/jar_pel" -c "$DIR_UNIX/jar_pel" -o "$DIR_UNIX/login_pel.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=mahasiswa@kampus.test" \
  --data-urlencode "password=user123" -L "$BASE/auth/login.php")
check "Login pelapor melalui Apache berhasil" "$S" "200"
has "Dashboard pelapor tampil melalui Apache" "$DIR_UNIX/login_pel.html" "Halo, Mahasiswa"

KAT=$("$PHP_BIN" tests/q.php "SELECT id FROM kategori ORDER BY id LIMIT 1;")
LOK=$("$PHP_BIN" tests/q.php "SELECT id FROM lokasi ORDER BY id LIMIT 1;")
[ -n "$KAT" ] && [ -n "$LOK" ] || abort "Data kategori/lokasi uji tidak tersedia."

code pel "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR_UNIX/out.html")
S=$(curl -s -b "$DIR_UNIX/jar_pel" -c "$DIR_UNIX/jar_pel" -o "$DIR_UNIX/tambah.html" -w "%{http_code}" \
  -F "csrf=$TOK" -F "judul=Verifikasi Apache perlindungan foto" -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=sedang" -F "deskripsi=Laporan uji nyata untuk verifikasi Apache folder uploads dan uploads_test." \
  -F "foto=@$WIN/foto.png;type=image/png" -L "$BASE/dashboard/tambah_laporan.php")
check "Upload laporan+foto melalui Apache berhasil" "$S" "200"

NEWID=$("$PHP_BIN" tests/q.php "SELECT id FROM laporan WHERE judul='Verifikasi Apache perlindungan foto' ORDER BY id DESC LIMIT 1;")
NEWFOTO=$("$PHP_BIN" tests/q.php "SELECT foto FROM laporan WHERE id=$NEWID;")
if [ -n "$NEWID" ] && [ -n "$NEWFOTO" ] && [ -f "$UPLOAD_DIR/$NEWFOTO" ]; then
  ok "Foto uji nyata tersedia di uploads_test"
else
  bad "Foto uji nyata tersedia di uploads_test" "id=$NEWID berkas=$NEWFOTO"
fi

if [ -f "$UPLOAD_DIR/.htaccess" ] && cmp -s "$ROOT/uploads/.htaccess" "$UPLOAD_DIR/.htaccess"; then
  ok "uploads_test/.htaccess terpasang dan sama dengan uploads/.htaccess"
else
  bad "uploads_test/.htaccess terpasang dan sama dengan uploads/.htaccess" "berkas hilang atau berbeda"
fi

# Direktori Apache harus punya AllowOverride aktif; buktikan lewat 403 nyata.
grep -qi 'rewrite_module' "$DIR_UNIX/modules.txt" \
  && ok "mod_rewrite termuat pada Apache uji" \
  || bad "mod_rewrite termuat pada Apache uji" "rewrite_module tidak ada di daftar modul"
grep -qi 'alias_module' "$DIR_UNIX/modules.txt" \
  && ok "mod_alias termuat pada Apache uji" \
  || bad "mod_alias termuat pada Apache uji" "alias_module tidak ada di daftar modul"
grep -q 'AllowOverride All' "$ROOT/deploy/apache-upkeep.conf.example" \
  && ok "Contoh konfigurasi Apache produksi memakai AllowOverride All" \
  || bad "Contoh konfigurasi Apache produksi memakai AllowOverride All" "AllowOverride All tidak ada"
grep -q 'Require all denied' "$ROOT/deploy/apache-upkeep.conf.example" \
  && ok "Contoh konfigurasi Apache produksi memuat aturan penolakan berlapis" \
  || bad "Contoh konfigurasi Apache produksi memuat aturan penolakan berlapis" "Require all denied tidak ada"
for d in tests migrations seeds tools docs; do
  if [ -f "$ROOT/$d/.htaccess" ] && grep -q 'Require all denied' "$ROOT/$d/.htaccess"; then
    ok "$d/.htaccess terpasang (Require all denied)"
  else
    bad "$d/.htaccess terpasang (Require all denied)" "berkas hilang/tidak valid"
  fi
done

grep -q 'RedirectMatch 403' "$ROOT/.htaccess" \
  && ok "Root .htaccess memuat lapis mod_alias tanpa mod_rewrite" \
  || bad "Root .htaccess memuat lapis mod_alias tanpa mod_rewrite" "RedirectMatch tidak ada"

S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/uploads/")
check "Akses langsung ke folder uploads ditolak Apache (403)" "$S" "403"

# REV-013: file internal nyata tidak boleh dapat diakses melalui Apache.
for p in database.sql README.md koneksi.php config.local.php koneksi.uji.php koneksi.example.php \
  .git/HEAD tests/e2e.sh tests/browser/harness.js \
  migrations/2026-12-06_riwayat_status_user_id.sql seeds/demo.sql \
  tools/create_admin.php docs/screenshots/01-landing-desktop.png; do
  S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/$p")
  check "Akses langsung $p ditolak Apache (403)" "$S" "403"
done

# Foto nyata di uploads/ mode normal pada salinan proyek terisolasi.
S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/isolasi/uploads/foto_operasional_uji.png")
check "Akses langsung foto di uploads/ (salinan terisolasi) ditolak Apache (403)" "$S" "403"
S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/isolasi/uploads/")
check "Akses langsung folder uploads/ (salinan terisolasi) ditolak Apache (403)" "$S" "403"

S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/uploads_test/$NEWFOTO")
check "Akses langsung ke foto nyata di uploads_test ditolak Apache (403)" "$S" "403"

S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/database.sql")
check "Akses database.sql melalui Apache ditolak (403)" "$S" "403"

S=$(curl -s -b "$DIR_UNIX/jar_pel" -c "$DIR_UNIX/jar_pel" -o /dev/null -w "%{http_code}" \
  "$BASE/uploads_test/$NEWFOTO")
check "Akses langsung foto uploads_test tetap ditolak meski sudah login (403)" "$S" "403"

# Endpoint foto melalui Apache.
S=$(curl -s -b "$DIR_UNIX/jar_pel" -c "$DIR_UNIX/jar_pel" -D "$DIR_UNIX/foto_pel_headers.txt" \
  -o "$DIR_UNIX/foto_pel.bin" -w "%{http_code}" --get \
  --data-urlencode "id=$NEWID" --data-urlencode "jenis=foto" --data-urlencode "file=$NEWFOTO" \
  "$BASE/dashboard/foto.php")
check "Endpoint foto mengizinkan pemilik melalui Apache (200)" "$S" "200"
grep -qi "Content-Type: image/png" "$DIR_UNIX/foto_pel_headers.txt" \
  && ok "Endpoint Apache mengirim Content-Type image/png" \
  || bad "Endpoint Apache mengirim Content-Type image/png" "$(tr -d '\r' < "$DIR_UNIX/foto_pel_headers.txt")"
if cmp -s "$DIR_UNIX/foto.png" "$DIR_UNIX/foto_pel.bin"; then
  ok "Endpoint Apache menyajikan isi foto yang benar"
else
  bad "Endpoint Apache menyajikan isi foto yang benar" "isi berkas berbeda"
fi

# Login admin.
code adm "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR_UNIX/out.html")
S=$(curl -s -b "$DIR_UNIX/jar_adm" -c "$DIR_UNIX/jar_adm" -o "$DIR_UNIX/login_adm.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=admin@kampus.test" \
  --data-urlencode "password=admin123" -L "$BASE/auth/login.php")
check "Login admin melalui Apache berhasil" "$S" "200"
S=$(curl -s -b "$DIR_UNIX/jar_adm" -c "$DIR_UNIX/jar_adm" -o /dev/null -w "%{http_code}" --get \
  --data-urlencode "id=$NEWID" --data-urlencode "jenis=foto" --data-urlencode "file=$NEWFOTO" \
  "$BASE/dashboard/foto.php")
check "Endpoint foto mengizinkan admin melalui Apache (200)" "$S" "200"

# Registrasi dan login pengguna lain melalui Apache.
code lain "$BASE/auth/register.php" >/dev/null
TOK=$(token "$DIR_UNIX/out.html")
curl -s -b "$DIR_UNIX/jar_lain" -c "$DIR_UNIX/jar_lain" -o "$DIR_UNIX/reg_lain.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "nama=Pengguna Lain Apache" \
  --data-urlencode "email=lain.apache@kampus.test" --data-urlencode "tipe=mahasiswa" \
  --data-urlencode "no_induk=20261216" \
  --data-urlencode "fakultas=Fakultas Matematika dan Ilmu Pengetahuan Alam" \
  --data-urlencode "jurusan=Matematika" \
  --data-urlencode "password=Rahasia123" --data-urlencode "konfirmasi=Rahasia123" \
  "$BASE/auth/register.php"
check "Registrasi pengguna lain melalui Apache" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM users WHERE email='lain.apache@kampus.test';")" "1"
code lain "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR_UNIX/out.html")
curl -s -b "$DIR_UNIX/jar_lain" -c "$DIR_UNIX/jar_lain" -o /dev/null \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=lain.apache@kampus.test" \
  --data-urlencode "password=Rahasia123" "$BASE/auth/login.php"
S=$(curl -s -b "$DIR_UNIX/jar_lain" -c "$DIR_UNIX/jar_lain" -o /dev/null -w "%{http_code}" --get \
  --data-urlencode "id=$NEWID" --data-urlencode "jenis=foto" --data-urlencode "file=$NEWFOTO" \
  "$BASE/dashboard/foto.php")
check "Endpoint foto menolak pengguna lain melalui Apache (403)" "$S" "403"

S=$(curl -s -o /dev/null -w "%{http_code}" --get \
  --data-urlencode "id=$NEWID" --data-urlencode "jenis=foto" --data-urlencode "file=$NEWFOTO" \
  "$BASE/dashboard/foto.php")
check "Endpoint foto menolak tamu melalui Apache (302)" "$S" "302"

# Cleanup dan pembuatan ulang folder uji harus memasang kembali aturan tolak.
bersihkan_upload_test
[ -f "$UPLOAD_DIR/.htaccess" ] \
  && ok "Cleanup Apache mempertahankan uploads_test/.htaccess" \
  || bad "Cleanup Apache mempertahankan uploads_test/.htaccess" "berkas hilang"
rm -f "$UPLOAD_DIR/.htaccess"
siapkan_upload_test
cp "$DIR_UNIX/foto.png" "$UPLOAD_DIR/verifikasi_ulang.png"
if [ -f "$UPLOAD_DIR/.htaccess" ] && cmp -s "$ROOT/uploads/.htaccess" "$UPLOAD_DIR/.htaccess"; then
  ok "Pembuatan ulang uploads_test memasang kembali .htaccess"
else
  bad "Pembuatan ulang uploads_test memasang kembali .htaccess" "berkas tidak sama"
fi
S=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/uploads_test/verifikasi_ulang.png")
check "Akses langsung foto setelah pembuatan ulang folder ditolak Apache (403)" "$S" "403"

OP_AFTER="$(ls -A uploads 2>/dev/null | sort | tr '\n' '|')"
check "Folder uploads operasional tidak berubah" "$OP_AFTER" "$OP_BEFORE"

echo "----------------------------------------"
echo "TOTAL PASS=$PASS FAIL=$FAIL SKIPPED=0"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
