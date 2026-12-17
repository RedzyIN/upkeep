#!/usr/bin/env bash
# Verifikasi cookie session Secure melalui koneksi HTTPS nyata (Apache + mod_ssl)
# dengan sertifikat self-signed di lingkungan uji.
#
# Prasyarat:
#   - MySQL uji berjalan di host lokal (default port 3307).
#   - HTTPD_BIN menunjuk ke httpd.exe Apache 2.4 (dengan mod_ssl dan mod_php).
#   - PHP_BIN menunjuk ke php.exe yang punya php8apache2_4.dll di foldernya.
#   - openssl tersedia di PATH.
#   - Port uji HTTPS (default 8443) belum dipakai.
#
# Variabel opsional:
#   HTTPD_BIN, PHP_BIN, MYSQL_BIN, DB_HOST, DB_PORT, DB_NAME (wajib
#   db_upkeep_test), DB_USER, DB_PASS, HTTPS_TEST_PORT (default 8443).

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
PORT="${HTTPS_TEST_PORT:-8443}"
BASE="https://127.0.0.1:${PORT}"

export UPKEEP_TESTING=1 DB_HOST DB_PORT DB_NAME DB_USER DB_PASS

abort() {
  printf 'ABORT | %s\n' "$1" >&2
  exit 2
}

ok()  { PASS=$((PASS + 1)); printf 'PASS | %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL | %s | %s\n' "$1" "$2"; }

case "$DB_HOST" in
  127.0.0.1|localhost|::1) ;;
  *) abort "DB_HOST='$DB_HOST' bukan host lokal." ;;
esac
[ "$DB_NAME" = "db_upkeep_test" ] || abort "DB_NAME='$DB_NAME' ditolak; wajib db_upkeep_test."

command -v "$PHP_BIN" >/dev/null 2>&1 || abort "PHP tidak ditemukan: $PHP_BIN."
command -v "$MYSQL_BIN" >/dev/null 2>&1 || abort "Klien mysql tidak ditemukan: $MYSQL_BIN."
command -v "$HTTPD_BIN" >/dev/null 2>&1 || abort "Apache tidak ditemukan: $HTTPD_BIN."
command -v openssl >/dev/null 2>&1 || abort "openssl tidak ditemukan di PATH."

if command -v cygpath >/dev/null 2>&1; then
  DIR_UNIX="$(mktemp -d "${TMPDIR:-/tmp}/upkeep_https.XXXXXX")" || abort "Gagal membuat direktori sementara."
  DIR_WIN="$(cygpath -m "$DIR_UNIX")"
  ROOT_WIN="$(cygpath -m "$ROOT")"
  PHP_DIR_WIN="$(cygpath -m "$(cd "$(dirname "$PHP_BIN")" && pwd)")"
  HTTPD_BIN_ABS="$(command -v "$HTTPD_BIN")"
  HTTPD_DIR_WIN="$(cygpath -m "$(cd "$(dirname "$HTTPD_BIN_ABS")/.." && pwd)")"
else
  DIR_UNIX="$(mktemp -d "${TMPDIR:-/tmp}/upkeep_https.XXXXXX")" || abort "Gagal membuat direktori sementara."
  DIR_WIN="$DIR_UNIX"
  ROOT_WIN="$ROOT"
  PHP_DIR_WIN="$(cd "$(dirname "$PHP_BIN")" && pwd)"
  HTTPD_BIN_ABS="$(command -v "$HTTPD_BIN")"
  HTTPD_DIR_WIN="$(cd "$(dirname "$HTTPD_BIN_ABS")/.." && pwd)"
fi
HTTPD_BIN_ABS="$(command -v "$HTTPD_BIN")"

PHP_MOD="$PHP_DIR_WIN/php8apache2_4.dll"
[ -f "$PHP_MOD" ] || abort "Modul Apache PHP tidak ditemukan: $PHP_MOD"
MODULES_DIR="$HTTPD_DIR_WIN/modules"
[ -d "$MODULES_DIR" ] || abort "Folder modul Apache tidak ditemukan: $MODULES_DIR"
[ -f "$MODULES_DIR/mod_ssl.so" ] || abort "mod_ssl.so tidak ditemukan di $MODULES_DIR."

# Port uji harus bebas sebelum menyiapkan apa pun.
if ! PORT_CHECK_OUT="$("$PHP_BIN" -r '
$c=@stream_socket_client("tcp://127.0.0.1:".$argv[1], $e, $m, 1);
if ($c) { fclose($c); fwrite(STDERR, "port ".$argv[1]." sudah menerima koneksi"); exit(1); }
$s=@stream_socket_server("tcp://127.0.0.1:".$argv[1], $e, $m);
if (!$s) { fwrite(STDERR, $m ?: "port tidak dapat dipakai"); exit(1); }
fclose($s);
' "$PORT" 2>&1)"; then
  abort "Port $PORT sudah dipakai proses lain ($PORT_CHECK_OUT). Set HTTPS_TEST_PORT ke port lain."
fi

if [ -n "$DB_PASS" ]; then
  export MYSQL_PWD="$DB_PASS"
fi
"$MYSQL_BIN" --protocol=TCP -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -e "SELECT 1;" >/dev/null 2>"$DIR_UNIX/mysql.err" \
  || abort "MySQL uji tidak dapat dihubungi di $DB_HOST:$DB_PORT. $(cat "$DIR_UNIX/mysql.err")"

PHP_BIN="$PHP_BIN" MYSQL_BIN="$MYSQL_BIN" bash "$ROOT/tests/reset_database.sh" >/dev/null 2>"$DIR_UNIX/reset.err" \
  || abort "Gagal menyiapkan database uji. $(cat "$DIR_UNIX/reset.err")"

SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ]; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  [ -n "${DIR_UNIX:-}" ] && [ -d "$DIR_UNIX" ] && rm -rf "$DIR_UNIX"
}
trap cleanup EXIT

# Sertifikat self-signed untuk 127.0.0.1.
cat > "$DIR_UNIX/openssl.cnf" <<'EOF'
[req]
distinguished_name = dn
x509_extensions = v3
prompt = no
[dn]
CN = 127.0.0.1
[v3]
subjectAltName = IP:127.0.0.1
basicConstraints = CA:TRUE
EOF
openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$DIR_UNIX/server.key" -out "$DIR_UNIX/server.crt" \
  -days 2 -config "$DIR_UNIX/openssl.cnf" >/dev/null 2>"$DIR_UNIX/openssl.err" \
  || abort "Gagal membuat sertifikat uji: $(cat "$DIR_UNIX/openssl.err")"

CONF="$DIR_UNIX/httpd_ssl.conf"
{
  printf 'ServerRoot "%s"\n' "$HTTPD_DIR_WIN"
  printf 'Listen 127.0.0.1:%s\n' "$PORT"
  printf 'ServerName 127.0.0.1:%s\n' "$PORT"
  printf 'PidFile "%s/httpd.pid"\n' "$DIR_WIN"
  printf 'ErrorLog "%s/apache_error.log"\n' "$DIR_WIN"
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
  printf 'LoadModule socache_shmcb_module "%s/mod_socache_shmcb.so"\n' "$MODULES_DIR"
  printf 'LoadModule ssl_module "%s/mod_ssl.so"\n' "$MODULES_DIR"
  if [ -f "${PHP_DIR_WIN}/libcrypto-3-x64.dll" ]; then
    printf 'LoadFile "%s/libcrypto-3-x64.dll"\n' "$PHP_DIR_WIN"
  fi
  if [ -f "${PHP_DIR_WIN}/libssl-3-x64.dll" ]; then
    printf 'LoadFile "%s/libssl-3-x64.dll"\n' "$PHP_DIR_WIN"
  fi
  printf 'LoadModule php_module "%s"\n' "$PHP_MOD"
  printf 'PHPIniDir "%s"\n' "$PHP_DIR_WIN"
  printf '<IfModule mime_module>\n  AddType application/x-httpd-php .php\n</IfModule>\n'
  printf 'SSLSessionCache "none"\n'
  printf 'DocumentRoot "%s"\n' "$ROOT_WIN"
  printf '<VirtualHost 127.0.0.1:%s>\n' "$PORT"
  printf '  SSLEngine on\n'
  printf '  SSLCertificateFile "%s/server.crt"\n' "$DIR_WIN"
  printf '  SSLCertificateKeyFile "%s/server.key"\n' "$DIR_WIN"
  printf '  <Directory "%s">\n' "$ROOT_WIN"
  printf '    AllowOverride All\n'
  printf '    Options FollowSymLinks\n'
  printf '    Require all granted\n'
  printf '    DirectoryIndex index.php\n'
  printf '  </Directory>\n'
  printf '</VirtualHost>\n'
} > "$CONF"

"$HTTPD_BIN_ABS" -f "$CONF" -t > "$DIR_UNIX/httpd_test.log" 2>&1 \
  || abort "Konfigurasi Apache HTTPS tidak valid: $(cat "$DIR_UNIX/httpd_test.log")"

"$HTTPD_BIN_ABS" -f "$CONF" -X > "$DIR_UNIX/apache.log" 2>&1 &
SERVER_PID=$!

READY=0
for _ in $(seq 1 50); do
  HTTP_SEEN="$(curl -sk --max-time 1 -o /dev/null -w '%{http_code}' "$BASE/index.php" || true)"
  if [ "$HTTP_SEEN" = "200" ]; then
    READY=1
    break
  fi
  sleep 0.2
done
if [ "$READY" != "1" ]; then
  cat "$DIR_UNIX/apache.log" >&2
  cat "$DIR_UNIX/apache_error.log" >&2 2>/dev/null || true
  abort "Apache HTTPS gagal dimulai di $BASE."
fi

PASS=0; FAIL=0

token() {
  grep -o 'name="csrf" value="[a-f0-9]*"' "$1" | head -1 | sed 's/.*value="//;s/"//'
}

curl -sk -c "$DIR_UNIX/jar" -b "$DIR_UNIX/jar" -D "$DIR_UNIX/headers.txt" -o "$DIR_UNIX/login.html" "$BASE/auth/login.php"
tr -d '\r' < "$DIR_UNIX/headers.txt" > "$DIR_UNIX/headers_clean.txt"
if grep -qi '^Set-Cookie: PHPSESSID=' "$DIR_UNIX/headers_clean.txt"; then
  ok "Halaman login melalui HTTPS mengirim cookie session"
else
  bad "Halaman login melalui HTTPS mengirim cookie session" "tidak ada Set-Cookie PHPSESSID"
fi
if grep -qi '^Set-Cookie: PHPSESSID=.*; secure' "$DIR_UNIX/headers_clean.txt"; then
  ok "Cookie session memiliki atribut Secure pada HTTPS nyata"
else
  bad "Cookie session memiliki atribut Secure pada HTTPS nyata" "$(grep -i '^Set-Cookie' "$DIR_UNIX/headers_clean.txt" | tr -d '\r')"
fi
if grep -qi '^Set-Cookie: PHPSESSID=.*HttpOnly' "$DIR_UNIX/headers_clean.txt"; then
  ok "Cookie session tetap HttpOnly pada HTTPS"
else
  bad "Cookie session tetap HttpOnly pada HTTPS" "atribut HttpOnly tidak ada"
fi
if grep -qi '^Set-Cookie: PHPSESSID=.*SameSite=Lax' "$DIR_UNIX/headers_clean.txt"; then
  ok "Cookie session tetap SameSite=Lax pada HTTPS"
else
  bad "Cookie session tetap SameSite=Lax pada HTTPS" "atribut SameSite=Lax tidak ada"
fi

TOK="$(token "$DIR_UNIX/login.html")"
S="$(curl -sk -c "$DIR_UNIX/jar" -b "$DIR_UNIX/jar" -o "$DIR_UNIX/login_ok.html" -w '%{http_code}' -L \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=mahasiswa@kampus.test" \
  --data-urlencode "password=user123" "$BASE/auth/login.php")"
if [ "$S" = "200" ] && grep -q "Halo, Mahasiswa" "$DIR_UNIX/login_ok.html"; then
  ok "Login dan dashboard melalui HTTPS berhasil"
else
  bad "Login dan dashboard melalui HTTPS berhasil" "status=$S"
fi

S="$(curl -sk -o /dev/null -w '%{http_code}' -b "$DIR_UNIX/jar" "$BASE/dashboard/dashboard.php")"
if [ "$S" = "200" ]; then
  ok "Dashboard dapat dibuka dengan cookie Secure melalui HTTPS"
else
  bad "Dashboard dapat dibuka dengan cookie Secure melalui HTTPS" "status=$S"
fi

S="$(curl -sk -o /dev/null -w '%{http_code}' "$BASE/uploads_test/")"
if [ "$S" = "403" ]; then ok "Akses langsung uploads_test tetap ditolak (403) melalui HTTPS"; else bad "Akses langsung uploads_test tetap ditolak (403) melalui HTTPS" "status=$S"; fi

S="$(curl -sk -o /dev/null -w '%{http_code}' "$BASE/uploads/")"
if [ "$S" = "403" ]; then ok "Akses langsung uploads tetap ditolak (403) melalui HTTPS"; else bad "Akses langsung uploads tetap ditolak (403) melalui HTTPS" "status=$S"; fi

S="$(curl -sk -o /dev/null -w '%{http_code}' "$BASE/database.sql")"
if [ "$S" = "403" ]; then ok "Akses langsung database.sql ditolak (403) melalui HTTPS"; else bad "Akses langsung database.sql ditolak (403) melalui HTTPS" "status=$S"; fi

S="$(curl -sk -o /dev/null -w '%{http_code}' "$BASE/tests/e2e.sh")"
if [ "$S" = "403" ]; then ok "Akses langsung tests/e2e.sh ditolak (403) melalui HTTPS"; else bad "Akses langsung tests/e2e.sh ditolak (403) melalui HTTPS" "status=$S"; fi

echo "----------------------------------------"
printf 'TOTAL PASS=%d FAIL=%d SKIPPED=0\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
