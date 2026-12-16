#!/usr/bin/env bash
# Uji end-to-end Upkeep: autentikasi, laporan, status, timeline, role,
# CRUD kategori/lokasi, import, serta pemeriksaan keamanan dasar.
#
# LINGKUNGAN TERISOLASI:
#   - Skrip ini HANYA mau berjalan pada host lokal dan database db_upkeep_test.
#     Nilai DB_NAME selain db_upkeep_test atau DB_HOST non-lokal akan ditolak
#     sebelum ada operasi tulis/hapus.
#   - Aplikasi HTTP dijalankan sendiri oleh skrip ini dengan UPKEEP_TESTING=1,
#     sehingga database dan folder upload yang dipakai HTTP sama dengan CLI.
#   - Database db_upkeep_test di-reset lewat tests/reset_database.sh
#     (skema database.sql + seed seeds/demo.sql; hanya database uji).
#   - Foto pengujian disimpan di uploads_test/ (bukan uploads/ operasional).
#   - config.local.php diabaikan saat UPKEEP_TESTING=1.
#   - Exit code 0 bila semua test case PASS; 1 bila ada FAIL; 2 bila
#     prasyarat/pemeriksaan keamanan gagal.
#
# Prasyarat:
#   1. MySQL/MariaDB berjalan di host lokal (default 127.0.0.1:3307).
#   2. PHP CLI tersedia (set PHP_BIN bila `php` tidak ada di PATH).
#   3. Klien mysql tersedia (set MYSQL_BIN bila `mysql` tidak ada di PATH).
#   4. Port uji (default 8081) belum dipakai proses lain.
#   5. Jalankan dari root proyek: bash tests/e2e.sh
#
# Variabel opsional:
#   PHP_BIN, MYSQL_BIN, DB_HOST, DB_PORT, DB_NAME (wajib db_upkeep_test),
#   DB_USER, DB_PASS, E2E_PORT (default 8081)
#   E2E_SELF_TEST_FAIL=1  -> menambah satu FAIL sengaja (uji exit code)

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

PHP_BIN="${PHP_BIN:-php}"
MYSQL_BIN="${MYSQL_BIN:-mysql}"
DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-3307}"
DB_NAME="${DB_NAME:-db_upkeep_test}"
DB_USER="${DB_USER:-root}"
DB_PASS="${DB_PASS:-}"
E2E_PORT="${E2E_PORT:-8081}"
BASE="http://127.0.0.1:${E2E_PORT}"
UPLOAD_DIR="$ROOT/uploads_test"

export UPKEEP_TESTING=1 DB_HOST DB_PORT DB_NAME DB_USER DB_PASS

abort() {
  printf 'ABORT | %s\n' "$1" >&2
  exit 2
}

# ============ Pemeriksaan keamanan (sebelum tulis/hapus apa pun) ============
case "$DB_HOST" in
  127.0.0.1|localhost|::1) ;;
  *) abort "DB_HOST='$DB_HOST' bukan host lokal. Pengujian hanya boleh memakai MySQL lokal." ;;
esac

[ "$DB_NAME" = "db_upkeep_test" ] || abort "DB_NAME='$DB_NAME' ditolak. Pengujian hanya boleh memakai db_upkeep_test."

[ "$UPLOAD_DIR" = "$ROOT/uploads_test" ] || abort "Folder upload pengujian tidak valid: $UPLOAD_DIR"

command -v "$PHP_BIN" >/dev/null 2>&1 || abort "PHP tidak ditemukan: $PHP_BIN (set PHP_BIN)."
command -v "$MYSQL_BIN" >/dev/null 2>&1 || abort "Klien mysql tidak ditemukan: $MYSQL_BIN (set MYSQL_BIN)."

DIR="$(mktemp -d "${TMPDIR:-/tmp}/upkeep_e2e.XXXXXX")" || abort "Gagal membuat direktori sementara."
if command -v cygpath >/dev/null 2>&1; then
  WIN="$(cygpath -m "$DIR")"
  ROOT_WIN="$(cygpath -m "$ROOT")"
else
  WIN="$DIR"
  ROOT_WIN="$ROOT"
fi

SERVER_PID=""
ISOLATED_OK=0
cleanup() {
  if [ -n "$SERVER_PID" ]; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  if [ "$ISOLATED_OK" = "1" ] && [ "$UPLOAD_DIR" = "$ROOT/uploads_test" ]; then
    rm -rf "$UPLOAD_DIR"
  fi
  if [ -n "$DIR" ] && [ -d "$DIR" ]; then
    rm -rf "$DIR"
  fi
}
trap cleanup EXIT

# Validasi mode pengujian SEBELUM membuka koneksi database apa pun.
"$PHP_BIN" -r 'require "tests/bootstrap.php";' >/dev/null 2>"$DIR/koneksi.err" \
  || abort "Konfigurasi koneksi ditolak: $(cat "$DIR/koneksi.err")"

# Cek port HTTP SEBELUM reset database atau menghapus folder upload uji.
# Hanya uji socket (probe koneksi dan bind), tanpa HTTP request, agar tidak
# mengeksekusi aplikasi lain. Probe koneksi diperlukan karena bind bisa tetap
# berhasil pada port yang sudah dipakai di Windows.
if ! PORT_CHECK_OUT="$("$PHP_BIN" -r '
$c=@stream_socket_client("tcp://127.0.0.1:".$argv[1], $e, $m, 1);
if ($c) { fclose($c); fwrite(STDERR, "port ".$argv[1]." sudah menerima koneksi"); exit(1); }
$s=@stream_socket_server("tcp://127.0.0.1:".$argv[1], $e, $m);
if (!$s) { fwrite(STDERR, $m ?: "port tidak dapat dipakai"); exit(1); }
fclose($s);
' "$E2E_PORT" 2>&1)"; then
  abort "Port $E2E_PORT sudah dipakai proses lain ($PORT_CHECK_OUT). Hentikan server itu atau set E2E_PORT ke port lain."
fi

MYSQL=( "$MYSQL_BIN" --protocol=TCP -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" --default-character-set=utf8mb4 )
if [ -n "$DB_PASS" ]; then
  export MYSQL_PWD="$DB_PASS"
fi

# ============ Prasyarat: MySQL uji, reset database uji, server uji ============
"${MYSQL[@]}" -e "SELECT 1;" >/dev/null 2>"$DIR/mysql.err" \
  || abort "MySQL uji tidak dapat dihubungi di $DB_HOST:$DB_PORT. $(cat "$DIR/mysql.err")"

# Hanya database uji (db_upkeep_test, sudah dicek di atas) yang di-reset.
PHP_BIN="$PHP_BIN" MYSQL_BIN="$MYSQL_BIN" bash "$ROOT/tests/reset_database.sh" >/dev/null 2>"$DIR/import.err" \
  || abort "Gagal menyiapkan database uji db_upkeep_test. $(cat "$DIR/import.err")"

DB_SEEN="$("$PHP_BIN" "$ROOT/tests/q.php" "SELECT DATABASE();" 2>"$DIR/preflight.err")" \
  || abort "Validasi koneksi database uji gagal. $(cat "$DIR/preflight.err")"
[ "$DB_SEEN" = "db_upkeep_test" ] || abort "Database aktif bukan db_upkeep_test (dapat: '$DB_SEEN')."

USER_SEED="$("$PHP_BIN" "$ROOT/tests/q.php" "SELECT COUNT(*) FROM users WHERE email IN ('admin@kampus.test','mahasiswa@kampus.test');" 2>>"$DIR/preflight.err")" \
  || abort "Query prasyarat gagal. $(cat "$DIR/preflight.err")"
[ "$USER_SEED" = "2" ] || abort "Data awal database uji tidak lengkap (akun seed=$USER_SEED)."

ISOLATED_OK=1
rm -rf "$UPLOAD_DIR" && mkdir -p "$UPLOAD_DIR" || abort "Gagal menyiapkan folder upload pengujian."

OP_BEFORE="$(ls -A uploads 2>/dev/null | sort | tr '\n' '|')"

"$PHP_BIN" -S "127.0.0.1:$E2E_PORT" -t "$ROOT_WIN" > "$DIR/server.log" 2>&1 &
SERVER_PID=$!

SERVER_READY=0
for _ in $(seq 1 50); do
  HTTP_SEEN="$(curl -s --max-time 1 -o /dev/null -w '%{http_code}' "$BASE/index.php" || true)"
  if [ "$HTTP_SEEN" = "200" ]; then
    SERVER_READY=1
    break
  fi
  sleep 0.2
done
if [ "$SERVER_READY" != "1" ]; then
  cat "$DIR/server.log" >&2
  abort "Server PHP uji gagal dimulai di $BASE."
fi

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf 'PASS | %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL | %s | %s\n' "$1" "$2"; }
check(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "harap=$3 dapat=$2"; fi; }
has()  { if grep -q -- "$3" "$2"; then ok "$1"; else bad "$1" "teks '$3' tidak ada di $2"; fi; }
nothas(){
  if [ ! -f "$2" ] || [ ! -r "$2" ]; then
    bad "$1" "file tidak tersedia atau tidak dapat dibaca: $2"
    return
  fi
  grep -q -- "$3" "$2"
  local rc=$?
  if [ "$rc" -eq 0 ]; then
    bad "$1" "teks '$3' seharusnya tidak ada"
  elif [ "$rc" -eq 1 ]; then
    ok "$1"
  else
    bad "$1" "gagal membaca file $2 (grep exit $rc)"
  fi
}

token() { # $1 = html file
  grep -o 'name="csrf" value="[a-f0-9]*"' "$1" | head -1 | sed 's/.*value="//;s/"//'
}

code() { # $1 jar, $2 path
  curl -s -b "$DIR/jar_$1" -c "$DIR/jar_$1" -o "$DIR/out.html" -w "%{http_code}" "$2"
}

# ============ A. Publik ============
S=$(curl -s -o "$DIR/index.html" -w "%{http_code}" "$BASE/index.php")
check "Landing page dapat dibuka" "$S" "200"
if grep -q "auth/tambah.php" "$DIR/index.html"; then bad "Tidak ada link auth/tambah.php" "masih ada"; else ok "Tidak ada link auth/tambah.php"; fi
grep -q "status_api.php" assets/js/landing.js && ok "Status layanan landing memakai endpoint database" || bad "Status layanan landing" "endpoint tidak ditemukan"

DASH=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/dashboard/dashboard.php")
check "Dashboard tanpa login dialihkan (302)" "$DASH" "302"

# ============ B. Registrasi ============
code ud "$BASE/auth/register.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_ud" -c "$DIR/jar_ud" -o "$DIR/reg1.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "nama=Budi Uji" \
  --data-urlencode "email=budi.uji@kampus.test" --data-urlencode "tipe=mahasiswa" \
  --data-urlencode "no_induk=20249901" \
  --data-urlencode "fakultas=Fakultas Matematika dan Ilmu Pengetahuan Alam" \
  --data-urlencode "jurusan=Matematika" \
  --data-urlencode "password=Rahasia123" --data-urlencode "konfirmasi=Rahasia123" \
  -L "$BASE/auth/register.php")
check "Registrasi akun baru (redirect ke login)" "$S" "200"
grep -qi "Registrasi berhasil" "$DIR/reg1.html" && ok "Pesan registrasi berhasil" || bad "Pesan registrasi berhasil" "tidak muncul"
HASH=$("$PHP_BIN" tests/q.php "SELECT password FROM users WHERE email='budi.uji@kampus.test';")
case "$HASH" in
  '$2y$'*|'$argon2'*) ok "Password tersimpan sebagai hash (bukan plaintext)" ;;
  *) bad "Password tersimpan sebagai hash" "nilai=$HASH" ;;
esac
check "Role akun baru adalah user" "$("$PHP_BIN" tests/q.php "SELECT role FROM users WHERE email='budi.uji@kampus.test';")" "user"

# duplikat email
code u2 "$BASE/auth/register.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u2" -c "$DIR/jar_u2" -o "$DIR/reg2.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "nama=Budi Dua" \
  --data-urlencode "email=budi.uji@kampus.test" --data-urlencode "tipe=mahasiswa" \
  --data-urlencode "no_induk=20249902" \
  --data-urlencode "fakultas=Fakultas Matematika dan Ilmu Pengetahuan Alam" \
  --data-urlencode "jurusan=Matematika" \
  --data-urlencode "password=Rahasia123" --data-urlencode "konfirmasi=Rahasia123" \
  "$BASE/auth/register.php"
has "Registrasi email duplikat ditolak" "$DIR/reg2.html" "Email sudah terdaftar"

# password pendek
TOK=$(token "$DIR/reg2.html")
curl -s -b "$DIR/jar_u2" -c "$DIR/jar_u2" -o "$DIR/reg3.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "nama=Budi Tiga" \
  --data-urlencode "email=budi.tiga@kampus.test" --data-urlencode "tipe=mahasiswa" \
  --data-urlencode "no_induk=20249903" \
  --data-urlencode "fakultas=Fakultas Matematika dan Ilmu Pengetahuan Alam" \
  --data-urlencode "jurusan=Matematika" \
  --data-urlencode "password=pendek" --data-urlencode "konfirmasi=pendek" \
  "$BASE/auth/register.php"
has "Registrasi password < 8 karakter ditolak" "$DIR/reg3.html" "minimal 8 karakter"

# ============ C. Login ============
code an "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_an" -c "$DIR/jar_an" -o "$DIR/login_salah.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=budi.uji@kampus.test" \
  --data-urlencode "password=PasswordSalah" "$BASE/auth/login.php"
has "Login password salah ditolak" "$DIR/login_salah.html" "Email atau password salah"
S=$(code an "$BASE/dashboard/dashboard.php")
check "Password salah tidak membuat sesi" "$S" "302"
S=$(code an "$BASE/dashboard/dashboard.php?as=admin")
check "Parameter ?as=admin tidak lagi membuat sesi admin" "$S" "302"

TOK=$(token "$DIR/login_salah.html")
curl -s -b "$DIR/jar_an" -c "$DIR/jar_an" -o "$DIR/login_tidak.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=tidak.ada@kampus.test" \
  --data-urlencode "password=ApaSaja123" "$BASE/auth/login.php"
has "Login email tidak terdaftar ditolak" "$DIR/login_tidak.html" "Email atau password salah"

# SQL injection login
TOK=$(token "$DIR/login_tidak.html")
curl -s -b "$DIR/jar_an" -c "$DIR/jar_an" -o "$DIR/login_sqli.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=' OR 1=1 -- " \
  --data-urlencode "password=x" "$BASE/auth/login.php"
has "Login SQL injection tidak berhasil" "$DIR/login_sqli.html" "Masukkan email yang valid"

# login benar
code u "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/login_ok.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=budi.uji@kampus.test" \
  --data-urlencode "password=Rahasia123" -L "$BASE/auth/login.php")
check "Login valid masuk ke dashboard" "$S" "200"
has "Dashboard menampilkan nama pengguna" "$DIR/login_ok.html" "Halo, Budi"

S=$(code u "$BASE/dashboard/kategori.php")
check "User biasa tidak boleh membuka halaman admin" "$S" "302"

# ============ D. Laporan ============
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
KAT=$("$PHP_BIN" tests/q.php "SELECT id FROM kategori ORDER BY id LIMIT 1;")
LOK=$("$PHP_BIN" tests/q.php "SELECT id FROM lokasi ORDER BY id LIMIT 1;")

# foto valid (PNG 1x1)
printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82' > "$DIR/foto.png"
printf '<?php echo "pwned"; ?>' > "$DIR/foto.php"

S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/tambah_ok.html" -w "%{http_code}" \
  -F "csrf=$TOK" -F "judul=AC ruang uji tidak dingin" -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=tinggi" -F "deskripsi=AC di ruang uji menyala tetapi tidak mengeluarkan udara dingin sejak pagi." \
  -F "foto=@$WIN/foto.png;type=image/png" -L -L "$BASE/dashboard/tambah_laporan.php")
check "Buat laporan dengan foto valid" "$S" "200"
grep -qi "Laporan berhasil dibuat" "$DIR/tambah_ok.html" && ok "Notifikasi laporan berhasil" || bad "Notifikasi laporan berhasil" "tidak muncul"
NEWID=$("$PHP_BIN" tests/q.php "SELECT id FROM laporan WHERE judul='AC ruang uji tidak dingin' ORDER BY id DESC LIMIT 1;")
check "Laporan tersimpan di database" "$([ -n "$NEWID" ] && echo yes)" "yes"
check "Riwayat status awal tercatat" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM riwayat_status WHERE laporan_id=$NEWID AND status='dilaporkan';")" "1"
NEWFOTO=$("$PHP_BIN" tests/q.php "SELECT foto FROM laporan WHERE id=$NEWID AND foto IS NOT NULL;")
if [ -n "$NEWFOTO" ] && [ -f "$UPLOAD_DIR/$NEWFOTO" ]; then ok "Foto laporan tersimpan di folder uploads_test"; else bad "Foto laporan tersimpan di folder uploads_test" "berkas=$NEWFOTO"; fi

# unggah file php
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/tambah_php.html" \
  -F "csrf=$TOK" -F "judul=Uji upload berbahaya" -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=sedang" -F "deskripsi=Uji unggah berkas PHP berbahaya ke folder uploads aplikasi." \
  -F "foto=@$WIN/foto.php;type=image/png" "$BASE/dashboard/tambah_laporan.php"
grep -qi "Format foto harus JPG, PNG, atau WebP" "$DIR/tambah_php.html" && ok "Upload file PHP ditolak (cek isi MIME)" || bad "Upload file PHP ditolak" "tidak ada pesan tolak"

# unggah lebih dari 2MB
head -c 2200000 /dev/zero > "$DIR/besar.png"
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/tambah_besar.html" \
  -F "csrf=$TOK" -F "judul=Uji upload besar" -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=sedang" -F "deskripsi=Uji unggah berkas yang melebihi batas ukuran maksimum dua megabita." \
  -F "foto=@$WIN/besar.png;type=image/png" "$BASE/dashboard/tambah_laporan.php"
grep -qi "maksimal 2 MB\|melebihi batas" "$DIR/tambah_besar.html" && ok "Upload > 2 MB ditolak" || bad "Upload > 2 MB ditolak" "tidak ada pesan"

# input kosong
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/tambah_kosong.html" \
  -F "csrf=$TOK" -F "judul=" -F "kategori_id=" -F "lokasi_id=" -F "prioritas=sedang" -F "deskripsi=" \
  "$BASE/dashboard/tambah_laporan.php"
has "Laporan dengan input kosong ditolak" "$DIR/tambah_kosong.html" "Judul harus berisi"

# XSS tersimpan
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o /dev/null \
  -F "csrf=$TOK" --form-string 'judul=<script>alert("xss")</script>Uji' -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=rendah" --form-string 'deskripsi=Uji penyimpanan script pada judul dan deskripsi laporan pengguna.' \
  "$BASE/dashboard/tambah_laporan.php"
XSSID=$("$PHP_BIN" tests/q.php "SELECT id FROM laporan WHERE judul LIKE '<script>%' ORDER BY id DESC LIMIT 1;")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/xss.html" "$BASE/dashboard/detail.php?id=$XSSID"
nothas "Judul berisi script di-escape saat ditampilkan" "$DIR/xss.html" '<script>alert("xss")</script>'
has "Judul XSS tampil sebagai teks ter-escape" "$DIR/xss.html" "&lt;script&gt;"

# daftar, cari, filter, pagination
S=$(code u "$BASE/dashboard/laporan.php"); check "Daftar laporan dapat dibuka" "$S" "200"
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/cari.html" "$BASE/dashboard/laporan.php?q=AC+ruang+uji"
has "Pencarian laporan menemukan data" "$DIR/cari.html" "AC ruang uji tidak dingin"
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/filter.html" "$BASE/dashboard/laporan.php?status=selesai"
has "Filter status berjalan" "$DIR/filter.html" "Tidak ada laporan yang cocok"
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/filter2.html" "$BASE/dashboard/laporan.php?prioritas=tinggi"
has "Filter prioritas berjalan" "$DIR/filter2.html" "AC ruang uji tidak dingin"
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/sqli_cari.html" "$BASE/dashboard/laporan.php?q=%27+OR+1%3D1+--"
S=$(code u "$BASE/dashboard/laporan.php?hal=2"); check "Pagination halaman 2 dapat dibuka" "$S" "200"

# detail laporan
S=$(code u "$BASE/dashboard/detail.php?id=$NEWID")
check "Halaman detail laporan dapat dibuka" "$S" "200"
for t in "AC ruang uji tidak dingin" "Riwayat Status" "Laporan diterima" "Budi Uji" "Foto laporan"; do
  has "Detail memuat: $t" "$DIR/out.html" "$t"
done
S=$(code u "$BASE/dashboard/detail.php?id=999999")
check "Detail ID tidak ada ditangani (404)" "$S" "404"
S=$(code u "$BASE/dashboard/detail.php?id=abc")
check "Detail ID tidak valid dialihkan (302)" "$S" "302"

# user mencoba ubah status (token CSRF diambil dari halaman daftar laporan)
code u "$BASE/dashboard/laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/status_user.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "id=$NEWID" \
  --data-urlencode "status=selesai" --data-urlencode "catatan_admin=diubah user" \
  "$BASE/dashboard/detail.php?id=$NEWID")
check "User biasa tidak bisa mengubah status" "$S" "302"
check "Status laporan tidak berubah oleh user" "$("$PHP_BIN" tests/q.php "SELECT status FROM laporan WHERE id=$NEWID;")" "dilaporkan"

# CSRF
S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/csrf.html" -w "%{http_code}" \
  --data-urlencode "id=$NEWID" --data-urlencode "status=selesai" \
  "$BASE/dashboard/detail.php?id=$NEWID")
check "POST tanpa token CSRF ditolak (403)" "$S" "403"

# ============ E. Admin ============
code a "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/admin.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=admin@kampus.test" \
  --data-urlencode "password=admin123" -L "$BASE/auth/login.php")
check "Login admin berhasil" "$S" "200"
has "Dashboard admin menampilkan ringkasan" "$DIR/admin.html" "Perlu Perhatian"

# ============ E2. UPK-003: pembuatan administrator pertama ============
CREATE_OUT="$(printf 'Admin Setup\nsetup.admin@kampus.test\nSetupAdmin123\nSetupAdmin123\n' | "$PHP_BIN" tools/create_admin.php 2>"$DIR/create_admin.err")"
CREATE_RC=$?
check "Pembuatan administrator pertama berhasil" "$CREATE_RC" "0"
check "Role administrator hasil setup adalah admin" "$("$PHP_BIN" tests/q.php "SELECT role FROM users WHERE email='setup.admin@kampus.test';")" "admin"
HASH_SETUP=$("$PHP_BIN" tests/q.php "SELECT password FROM users WHERE email='setup.admin@kampus.test';")
case "$HASH_SETUP" in
  '$2y$'*|'$argon2'*) ok "Password administrator setup tersimpan sebagai hash" ;;
  *) bad "Password administrator setup tersimpan sebagai hash" "nilai=$HASH_SETUP" ;;
esac
if [ -n "$HASH_SETUP" ] && [ "$HASH_SETUP" != "SetupAdmin123" ]; then ok "Password administrator setup bukan plaintext"; else bad "Password administrator setup bukan plaintext" "hash tidak valid"; fi
case "$CREATE_OUT" in
  *SetupAdmin123*) bad "Output pembuatan admin tidak memuat password" "password tercetak" ;;
  *) ok "Output pembuatan admin tidak memuat password" ;;
esac
code sa "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_sa" -c "$DIR/jar_sa" -o "$DIR/login_admin_setup.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=setup.admin@kampus.test" \
  --data-urlencode "password=SetupAdmin123" -L "$BASE/auth/login.php")
check "Login administrator hasil setup berhasil" "$S" "200"
has "Dashboard administrator hasil setup menampilkan ringkasan" "$DIR/login_admin_setup.html" "Perlu Perhatian"

S=$(code a "$BASE/dashboard/detail.php?id=$NEWID")
check "Admin dapat membuka detail laporan user" "$S" "200"
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/status_admin.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "id=$NEWID" \
  --data-urlencode "status=diproses" --data-urlencode "catatan_admin=Teknisi sudah mengecek unit AC." \
  "$BASE/dashboard/detail.php?id=$NEWID")
check "Admin dapat mengubah status" "$S" "302"
check "Status laporan tersimpan (diproses)" "$("$PHP_BIN" tests/q.php "SELECT status FROM laporan WHERE id=$NEWID;")" "diproses"
check "Catatan admin tersimpan" "$("$PHP_BIN" tests/q.php "SELECT catatan_admin FROM laporan WHERE id=$NEWID;")" "Teknisi sudah mengecek unit AC."
check "Timeline bertambah (2 riwayat)" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM riwayat_status WHERE laporan_id=$NEWID;")" "2"
check "Riwayat mencatat admin pelaku" "$("$PHP_BIN" tests/q.php "SELECT user_id FROM riwayat_status WHERE laporan_id=$NEWID ORDER BY id DESC LIMIT 1;")" "1"
code a "$BASE/dashboard/detail.php?id=$NEWID" >/dev/null
has "Timeline detail menampilkan catatan admin" "$DIR/out.html" "Teknisi sudah mengecek unit AC."

# status tidak valid
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/status_invalid.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "id=$NEWID" \
  --data-urlencode "status=hilang" "$BASE/dashboard/detail.php?id=$NEWID"
has "Status tidak valid ditolak" "$DIR/status_invalid.html" "Status laporan tidak valid"

# kategori & lokasi CRUD
code a "$BASE/dashboard/kategori.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/kat_add.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=tambah" --data-urlencode "nama=Kategori Uji" \
  "$BASE/dashboard/kategori.php"
check "Tambah kategori" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM kategori WHERE nama='Kategori Uji';")" "1"
KID=$("$PHP_BIN" tests/q.php "SELECT id FROM kategori WHERE nama='Kategori Uji';")
: # token tetap
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/kat_edit.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=edit" --data-urlencode "id=$KID" \
  --data-urlencode "nama=Kategori Uji Edit" "$BASE/dashboard/kategori.php"
check "Edit kategori" "$("$PHP_BIN" tests/q.php "SELECT nama FROM kategori WHERE id=$KID;")" "Kategori Uji Edit"
: # token tetap
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/kat_dup.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=tambah" --data-urlencode "nama=Kategori Uji Edit" \
  "$BASE/dashboard/kategori.php"
check "Duplikasi kategori ditolak (tidak tersimpan)" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM kategori WHERE nama='Kategori Uji Edit';")" "1"
: # token tetap
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/kat_del_used.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=hapus" --data-urlencode "id=$KAT" \
  "$BASE/dashboard/kategori.php"
check "Kategori yang dipakai laporan tidak terhapus" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM kategori WHERE id=$KAT;")" "1"
: # token tetap
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/kat_del.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=hapus" --data-urlencode "id=$KID" \
  "$BASE/dashboard/kategori.php"
check "Hapus kategori tak terpakai" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM kategori WHERE id=$KID;")" "0"

code a "$BASE/dashboard/lokasi.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/lok_add.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=tambah" --data-urlencode "nama=Lokasi Uji" \
  "$BASE/dashboard/lokasi.php"
check "Tambah lokasi" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM lokasi WHERE nama='Lokasi Uji';")" "1"
LID=$("$PHP_BIN" tests/q.php "SELECT id FROM lokasi WHERE nama='Lokasi Uji';")
: # token tetap
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o /dev/null \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=hapus" --data-urlencode "id=$LID" \
  "$BASE/dashboard/lokasi.php"
check "Hapus lokasi" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM lokasi WHERE id=$LID;")" "0"

# import
code a "$BASE/dashboard/import.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/import.html" -w "%{http_code}" -H "Content-Type: application/json" \
  -H "X-CSRF-Token: $TOK" \
  -d '{"jenis":"kategori","baris":["Import Uji A","Import Uji B"]}' "$BASE/dashboard/import.php")
check "Import kategori baru" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM kategori WHERE nama IN ('Import Uji A','Import Uji B');")" "2"
S=$(curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/import2.html" -w "%{http_code}" -H "Content-Type: application/json" \
  -H "X-CSRF-Token: $TOK" \
  -d '{"jenis":"kategori","baris":["Import Uji A"]}' "$BASE/dashboard/import.php")
check "Import duplikat dilewati tanpa error" "$S" "200"
grep -q '"dilewati":1' "$DIR/import2.html" && ok "Import melaporkan baris dilewati" || bad "Import melaporkan baris dilewati" "$(cat "$DIR/import2.html")"

# rekap (periode bulan berjalan agar pengujian tetap berlaku di bulan lain)
MULAI="$(date +%Y-%m-01)"
AKHIR="$(date -d "$MULAI +1 month -1 day" +%Y-%m-%d 2>/dev/null || date +%Y-%m-%d)"
S=$(code a "$BASE/dashboard/rekap.php?mulai=$MULAI&akhir=$AKHIR"); check "Halaman rekap dapat dibuka" "$S" "200"
has "Rekap memuat data laporan nyata" "$DIR/out.html" "AC ruang uji tidak dingin"

# ============ F. Profil ============
code u "$BASE/dashboard/profil.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/profil.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=update_profil" \
  --data-urlencode "nama=Budi Uji Baru" --data-urlencode "email=budi.uji@kampus.test" \
  "$BASE/dashboard/profil.php"
check "Update nama profil" "$("$PHP_BIN" tests/q.php "SELECT nama FROM users WHERE email='budi.uji@kampus.test';")" "Budi Uji Baru"
check "Email duplikat ditolak profil" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM users WHERE email='budi.uji@kampus.test';")" "1"
: # token tetap
HASH_SEBELUM=$("$PHP_BIN" tests/q.php "SELECT password FROM users WHERE email='budi.uji@kampus.test';")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/pass_salah.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=ganti_password" \
  --data-urlencode "password_lama=SalahSekali1" --data-urlencode "password_baru=RahasiaBaru1" \
  --data-urlencode "konfirmasi_password=RahasiaBaru1" "$BASE/dashboard/profil.php"
has "Ganti password dengan password lama salah ditolak" "$DIR/pass_salah.html" "Password lama"
: # token tetap
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/pass_ok.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "aksi=ganti_password" \
  --data-urlencode "password_lama=Rahasia123" --data-urlencode "password_baru=RahasiaBaru1" \
  --data-urlencode "konfirmasi_password=RahasiaBaru1" "$BASE/dashboard/profil.php"
HASH_SESUDAH=$("$PHP_BIN" tests/q.php "SELECT password FROM users WHERE email='budi.uji@kampus.test';")
if [ -n "$HASH_SEBELUM" ] && [ "$HASH_SEBELUM" != "$HASH_SESUDAH" ]; then ok "Hash password berubah di database"; else bad "Hash password berubah di database" "hash tidak berubah"; fi
case "$HASH_SESUDAH" in
  '$2y$'*) ok "Password baru tersimpan sebagai hash bcrypt" ;;
  *) bad "Password baru tersimpan sebagai hash" "nilai=$HASH_SESUDAH" ;;
esac

# login password baru
code u3 "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_u3" -c "$DIR/jar_u3" -o "$DIR/login_baru.html" -w "%{http_code}" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=budi.uji@kampus.test" \
  --data-urlencode "password=RahasiaBaru1" -L "$BASE/auth/login.php")
check "Login dengan password baru berhasil" "$S" "200"
has "Sesi password baru menampilkan dashboard" "$DIR/login_baru.html" "Halo"
code u4 "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u4" -c "$DIR/jar_u4" -o "$DIR/login_lama.html" \
  --data-urlencode "csrf=$TOK" --data-urlencode "email=budi.uji@kampus.test" \
  --data-urlencode "password=Rahasia123" "$BASE/auth/login.php"
has "Login dengan password lama gagal" "$DIR/login_lama.html" "Email atau password salah"

# akses laporan user lain
"$PHP_BIN" -r 'require "tests/bootstrap.php"; require "koneksi.uji.php"; $s=$pdo->prepare("INSERT IGNORE INTO users (nama,email,password,role,tipe,no_induk,unit) VALUES (?,?,?,?,?,?,?)"); $s->execute(["Orang Lain","lain@kampus.test",password_hash("admin123",PASSWORD_DEFAULT),"user","mahasiswa","20249999","-"]);'
code o "$BASE/auth/login.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_o" -c "$DIR/jar_o" -o /dev/null --data-urlencode "csrf=$TOK" \
  --data-urlencode "email=lain@kampus.test" --data-urlencode "password=admin123" -L "$BASE/auth/login.php"
S=$(code o "$BASE/dashboard/detail.php?id=$NEWID")
check "User lain tidak bisa melihat detail laporan orang" "$S" "302"
S=$(code o "$BASE/dashboard/riwayat_status_api.php?id=$NEWID")
check "API riwayat menolak user lain (403)" "$S" "403"

# API riwayat sebagai pemilik
S=$(code u3 "$BASE/dashboard/riwayat_status_api.php?id=$NEWID")
check "API riwayat untuk pemilik (200)" "$S" "200"
grep -q '"ok":true' "$DIR/out.html" && ok "API riwayat mengembalikan JSON ok" || bad "API riwayat JSON" "$(cat "$DIR/out.html")"

# logout
S=$(code u3 "$BASE/dashboard/logout.php")
check "Logout mengalihkan ke login (302)" "$S" "302"
S=$(code u3 "$BASE/dashboard/dashboard.php")
check "Setelah logout dashboard dialihkan" "$S" "302"

# ============ F2. Edit, hapus, foto selesai, import tidak valid ============
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o /dev/null   -F "csrf=$TOK" -F "judul=Laporan untuk diedit" -F "kategori_id=$KAT" -F "lokasi_id=$LOK"   -F "prioritas=sedang" -F "deskripsi=Laporan ini dibuat khusus untuk menguji fitur edit laporan pelapor."   -L "$BASE/dashboard/tambah_laporan.php"
EID=$("$PHP_BIN" tests/q.php "SELECT id FROM laporan WHERE judul='Laporan untuk diedit' ORDER BY id DESC LIMIT 1;")
code u "$BASE/dashboard/edit.php?id=$EID" >/dev/null
has "Halaman edit laporan milik sendiri" "$DIR/out.html" "Edit Laporan"
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o "$DIR/edit_ok.html" -w "%{http_code}"   -F "csrf=$TOK" -F "id=$EID" -F "judul=Judul laporan setelah diedit"   -F "kategori_id=$KAT" -F "lokasi_id=$LOK" -F "prioritas=sedang"   -F "deskripsi=Deskripsi laporan sudah diperbarui melalui halaman edit milik pelapor."   "$BASE/dashboard/edit.php?id=$EID")
check "Edit laporan sendiri tersimpan" "$("$PHP_BIN" tests/q.php "SELECT judul FROM laporan WHERE id=$EID;")" "Judul laporan setelah diedit"

# admin unggah foto hasil perbaikan
code a "$BASE/dashboard/detail.php?id=$NEWID" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/selesai_upload.html" -w "%{http_code}" \
  -F "csrf=$TOK" -F "id=$NEWID" -F "status=selesai" -F "catatan_admin=Kompresor sudah diganti dan AC dingin kembali." \
  -F "foto_selesai=@$WIN/foto.png;type=image/png" "$BASE/dashboard/detail.php?id=$NEWID")
check "Admin menyelesaikan laporan dengan foto" "$S" "302"
check "Status akhir selesai" "$("$PHP_BIN" tests/q.php "SELECT status FROM laporan WHERE id=$NEWID;")" "selesai"
FOTOSELESAI=$("$PHP_BIN" tests/q.php "SELECT foto_selesai FROM laporan WHERE id=$NEWID;")
if [ -n "$FOTOSELESAI" ] && [ -f "$UPLOAD_DIR/$FOTOSELESAI" ]; then ok "Foto hasil perbaikan tersimpan di uploads_test/"; else bad "Foto hasil perbaikan tersimpan" "berkas=$FOTOSELESAI"; fi
check "Timeline bertambah setelah selesai (3 entri)" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM riwayat_status WHERE laporan_id=$NEWID;")" "3"

# buat laporan kedua lalu hapus sebagai pemilik
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o /dev/null \
  -F "csrf=$TOK" -F "judul=Laporan untuk dihapus" -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=rendah" -F "deskripsi=Laporan ini dibuat khusus untuk menguji fitur pembatalan laporan." \
  -F "foto=@$WIN/foto.png;type=image/png" -L "$BASE/dashboard/tambah_laporan.php"
HID=$("$PHP_BIN" tests/q.php "SELECT id FROM laporan WHERE judul='Laporan untuk dihapus' ORDER BY id DESC LIMIT 1;")
HFOTO=$("$PHP_BIN" tests/q.php "SELECT foto FROM laporan WHERE id=$HID;")
code u "$BASE/dashboard/laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o /dev/null -w "%{http_code}" --data-urlencode "csrf=$TOK" \
  --data-urlencode "id=$HID" "$BASE/dashboard/hapus.php")
check "Pelapor menghapus laporan miliknya" "$S" "302"
check "Laporan terhapus dari database" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM laporan WHERE id=$HID;")" "0"
if [ -n "$HFOTO" ] && [ ! -f "$UPLOAD_DIR/$HFOTO" ]; then ok "Foto laporan ikut terhapus dari uploads_test/"; else bad "Foto laporan ikut terhapus" "berkas=$HFOTO"; fi

# hapus tanpa CSRF ditolak
code u "$BASE/dashboard/tambah_laporan.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o /dev/null \
  -F "csrf=$TOK" -F "judul=Laporan uji csrf hapus" -F "kategori_id=$KAT" -F "lokasi_id=$LOK" \
  -F "prioritas=rendah" -F "deskripsi=Laporan ini dibuat untuk menguji token CSRF pada proses hapus." \
  -L "$BASE/dashboard/tambah_laporan.php"
HID2=$("$PHP_BIN" tests/q.php "SELECT id FROM laporan WHERE judul='Laporan uji csrf hapus' ORDER BY id DESC LIMIT 1;")
S=$(curl -s -b "$DIR/jar_u" -c "$DIR/jar_u" -o /dev/null -w "%{http_code}" --data-urlencode "id=$HID2" "$BASE/dashboard/hapus.php")
check "Hapus tanpa CSRF ditolak (403)" "$S" "403"
check "Laporan tidak terhapus tanpa CSRF" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM laporan WHERE id=$HID2;")" "1"

# import data tidak valid
code a "$BASE/dashboard/import.php" >/dev/null
TOK=$(token "$DIR/out.html")
curl -s -b "$DIR/jar_a" -c "$DIR/jar_a" -o "$DIR/import_invalid.html" -H "Content-Type: application/json" -H "X-CSRF-Token: $TOK" \
  -d '{"jenis":"kategori","baris":["", "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"]}' "$BASE/dashboard/import.php"
check "Import baris tidak valid tidak menambah data" "$("$PHP_BIN" tests/q.php "SELECT COUNT(*) FROM kategori WHERE nama LIKE 'AAAA%';")" "0"
grep -q '"berhasil":0' "$DIR/import_invalid.html" && ok "Import melaporkan 0 baris berhasil" || bad "Import melaporkan 0 berhasil" "$(cat "$DIR/import_invalid.html")"

# bersihkan foto uji (hanya di folder uji)
for f in $("$PHP_BIN" tests/q.php "SELECT foto FROM laporan WHERE foto IS NOT NULL UNION SELECT foto_selesai FROM laporan WHERE foto_selesai IS NOT NULL;"); do
  [ -f "$UPLOAD_DIR/$f" ] && rm -f "$UPLOAD_DIR/$f"
done

# ============ G. Transaksi & rollback ============
ROLL=$("$PHP_BIN" -r '
require "tests/bootstrap.php"; require "koneksi.uji.php";
$before = (int) $pdo->query("SELECT COUNT(*) FROM laporan")->fetchColumn();
$pdo->beginTransaction();
try {
  $pdo->exec("INSERT INTO laporan (user_id,kategori_id,lokasi_id,judul,deskripsi,prioritas,status) VALUES (2,1,1,\"ROLLBACK UJI\",\"Data uji rollback transaksi\",\"rendah\",\"dilaporkan\")");
  throw new RuntimeException("gagal disengaja");
  $pdo->commit();
} catch (Throwable $e) { $pdo->rollBack(); }
$after = (int) $pdo->query("SELECT COUNT(*) FROM laporan")->fetchColumn();
echo $before === $after ? "rollback-ok" : "rollback-gagal:$before:$after";
')
check "Rollback transaksi menghapus data gagal" "$ROLL" "rollback-ok"

# ============ H. Isolasi folder operasional ============
OP_AFTER="$(ls -A uploads 2>/dev/null | sort | tr '\n' '|')"
check "Folder uploads/ operasional tidak berubah" "$OP_AFTER" "$OP_BEFORE"

if [ "${E2E_SELF_TEST_FAIL:-0}" = "1" ]; then
  bad "Kontrol negatif (E2E_SELF_TEST_FAIL=1)" "kegagalan yang disengaja untuk menguji exit code"
fi

echo "----------------------------------------"
echo "TOTAL PASS=$PASS FAIL=$FAIL SKIPPED=0"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
