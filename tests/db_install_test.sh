#!/usr/bin/env bash
# Uji keamanan instalasi database (UPK-002, UPK-003, REV-009, REV-010):
#   - database.sql hanya skema, tanpa DROP dan tanpa akun demo.
#   - Instalasi pada database kosong berhasil.
#   - Instalasi ulang tidak menghapus data yang sudah ada.
#   - Seed demo hanya dimuat lewat tools/seed_demo.php ke database demo/uji
#     yang kosong, dan relasi data demo benar.
#   - Migration menjaga data lama.
#   - Reset database menolak lingkungan non-uji.
#
# HANYA memakai database uji db_upkeep_install_test pada MySQL lokal.
# Wajib UPKEEP_TESTING=1. Database operasional tidak pernah disentuh.

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

PHP_BIN="${PHP_BIN:-php}"
MYSQL_BIN="${MYSQL_BIN:-mysql}"
DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-3307}"
DB_USER="${DB_USER:-root}"
DB_PASS="${DB_PASS:-}"
INSTALL_DB="db_upkeep_install_test"

abort() {
  printf 'ABORT | %s\n' "$1" >&2
  exit 2
}

[ "${UPKEEP_TESTING:-}" = "1" ] || abort "Wajib UPKEEP_TESTING=1 untuk uji instalasi database."

case "$DB_HOST" in
  127.0.0.1|localhost|::1) ;;
  *) abort "DB_HOST='$DB_HOST' bukan host lokal. Uji hanya boleh memakai MySQL lokal." ;;
esac

command -v "$PHP_BIN" >/dev/null 2>&1 || abort "PHP tidak ditemukan: $PHP_BIN (set PHP_BIN)."
command -v "$MYSQL_BIN" >/dev/null 2>&1 || abort "Klien mysql tidak ditemukan: $MYSQL_BIN (set MYSQL_BIN)."

PASS=0
FAIL=0
ok()    { PASS=$((PASS+1)); printf 'PASS | %s\n' "$1"; }
bad()   { FAIL=$((FAIL+1)); printf 'FAIL | %s | %s\n' "$1" "$2"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "harap=$3 dapat=$2"; fi; }

MYSQL=( "$MYSQL_BIN" --protocol=TCP -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" --default-character-set=utf8mb4 )
if [ -n "$DB_PASS" ]; then
  export MYSQL_PWD="$DB_PASS"
fi

cleanup() {
  "${MYSQL[@]}" -e "DROP DATABASE IF EXISTS \`$INSTALL_DB\`;" >/dev/null 2>&1 || true
}
trap cleanup EXIT

"${MYSQL[@]}" -e "SELECT 1;" >/dev/null 2>&1 \
  || abort "MySQL uji tidak dapat dihubungi di $DB_HOST:$DB_PORT."

q() {
  "${MYSQL[@]}" -N -B "$INSTALL_DB" -e "$1" 2>/dev/null
}

run_schema() {
  sed "s/db_upkeep/$INSTALL_DB/g" "$ROOT/database.sql" | tr -d '\r' | "${MYSQL[@]}" >/dev/null 2>&1
}

run_seed() {
  DB_HOST="$DB_HOST" DB_PORT="$DB_PORT" DB_USER="$DB_USER" DB_PASS="$DB_PASS" \
    "$PHP_BIN" "$ROOT/tools/seed_demo.php" "--database=$INSTALL_DB" 2>&1
}

# ============ A. Pemeriksaan statis file skema dan seed ============
SKEMA_TANPA_KOMENTAR="$(sed 's/--.*$//' "$ROOT/database.sql")"
if printf '%s\n' "$SKEMA_TANPA_KOMENTAR" | grep -Eiq 'DROP[[:space:]]+(TABLE|DATABASE)'; then
  bad "database.sql tidak memuat DROP TABLE/DATABASE" "masih ada DROP"
else
  ok "database.sql tidak memuat DROP TABLE/DATABASE"
fi

if printf '%s\n' "$SKEMA_TANPA_KOMENTAR" | grep -Eiq 'INSERT[[:space:]]+INTO|admin@kampus\.test|mahasiswa@kampus\.test'; then
  bad "database.sql tidak memuat seed/akun demo" "masih ada data demo/seed"
else
  ok "database.sql tidak memuat seed/akun demo"
fi

if grep -Eiq '^[[:space:]]*USE[[:space:]]' "$ROOT/seeds/demo.sql"; then
  bad "seeds/demo.sql tidak memilih database sendiri (tanpa USE)" "masih ada USE hard-coded"
else
  ok "seeds/demo.sql tidak memilih database sendiri (tanpa USE)"
fi

if grep -Eq '\([[:space:]]*[0-9]+[[:space:]]*,[[:space:]]*[0-9]+[[:space:]]*,[[:space:]]*[0-9]+[[:space:]]*,' "$ROOT/seeds/demo.sql"; then
  bad "seeds/demo.sql tidak memuat ID laporan hard-coded" "masih ada tuple ID numerik"
else
  ok "seeds/demo.sql tidak memuat ID laporan hard-coded"
fi

if grep -q 'admin@kampus.test' "$ROOT/seeds/demo.sql" && grep -q 'mahasiswa@kampus.test' "$ROOT/seeds/demo.sql"; then
  ok "seeds/demo.sql memuat akun demo terpisah"
else
  bad "seeds/demo.sql memuat akun demo terpisah" "akun demo tidak ditemukan"
fi

# ============ B. Instalasi pada database kosong ============
"${MYSQL[@]}" -e "DROP DATABASE IF EXISTS \`$INSTALL_DB\`;" >/dev/null 2>&1
run_schema
if [ $? -eq 0 ]; then ok "Instalasi database kosong berhasil"; else bad "Instalasi database kosong berhasil" "import database.sql gagal"; fi

check "Instalasi membuat 6 tabel" "$(q "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='$INSTALL_DB';")" "6"
check "Instalasi produksi tidak membuat akun demo" "$(q "SELECT COUNT(*) FROM users;")" "0"
check "Instalasi produksi tidak membuat data laporan" "$(q "SELECT COUNT(*) FROM laporan;")" "0"

# ============ C. Instalasi ulang tidak menghapus data ============
HASH_LAMA="$("$PHP_BIN" -r 'echo password_hash("DataLama123", PASSWORD_DEFAULT);')"
"${MYSQL[@]}" "$INSTALL_DB" -e "INSERT INTO users (nama,email,password,role,tipe) VALUES ('Data Lama','lama@uji.test','$HASH_LAMA','user','tendik'); INSERT INTO kategori (nama) VALUES ('Data Lama'); INSERT INTO lokasi (nama) VALUES ('Lokasi Lama');" >/dev/null 2>&1
run_schema
if [ $? -eq 0 ]; then ok "Instalasi ulang dengan data yang sudah ada berhasil"; else bad "Instalasi ulang dengan data yang sudah ada berhasil" "import database.sql gagal"; fi
check "Data user lama tetap tersedia setelah instalasi ulang" "$(q "SELECT COUNT(*) FROM users WHERE email='lama@uji.test';")" "1"
check "Data kategori lama tetap tersedia setelah instalasi ulang" "$(q "SELECT COUNT(*) FROM kategori WHERE nama='Data Lama';")" "1"
check "Data lokasi lama tetap tersedia setelah instalasi ulang" "$(q "SELECT COUNT(*) FROM lokasi WHERE nama='Lokasi Lama';")" "1"

# ============ D. Seed demo terpisah dan tervalidasi ============
"${MYSQL[@]}" -e "DROP DATABASE IF EXISTS \`$INSTALL_DB\`;" >/dev/null 2>&1
run_schema
SEED_OUT="$(run_seed)"
SEED_RC=$?
check "Seed demo berhasil dimuat lewat tools/seed_demo.php" "$SEED_RC" "0"
check "Seed demo menyediakan 2 akun demo" "$(q "SELECT COUNT(*) FROM users WHERE email IN ('admin@kampus.test','mahasiswa@kampus.test');")" "2"
check "Seed demo menyediakan data laporan contoh" "$(q "SELECT COUNT(*) FROM laporan;")" "8"
check "Seed demo menyediakan riwayat status awal" "$(q "SELECT COUNT(*) FROM riwayat_status;")" "8"

check "Semua laporan demo terhubung ke pengguna mahasiswa demo" \
  "$(q "SELECT COUNT(*) FROM laporan l JOIN users u ON u.id=l.user_id WHERE u.email='mahasiswa@kampus.test';")" "8"
MAPPING_BENAR="$(q "SELECT COUNT(*) FROM laporan l
  JOIN users u ON u.id = l.user_id
  JOIN kategori k ON k.id = l.kategori_id
  JOIN lokasi o ON o.id = l.lokasi_id
  WHERE u.email = 'mahasiswa@kampus.test' AND (
    (l.judul='AC tidak dingin' AND k.nama='AC' AND o.nama='Gedung A - Ruang 201') OR
    (l.judul='Stop kontak lab mati' AND k.nama='Listrik' AND o.nama='Gedung B - Lab Komputer') OR
    (l.judul='Keran wastafel bocor' AND k.nama='Air & Sanitasi' AND o.nama='Toilet Lantai 1 Gedung A') OR
    (l.judul='WiFi perpustakaan putus' AND k.nama='Jaringan & WiFi' AND o.nama='Perpustakaan') OR
    (l.judul='Kursi patah' AND k.nama='Furnitur' AND o.nama='Gedung A - Ruang 101') OR
    (l.judul='Lampu ruangan berkedip' AND k.nama='Listrik' AND o.nama='Gedung A - Ruang 201') OR
    (l.judul='AC bocor menetes ke meja' AND k.nama='AC' AND o.nama='Gedung B - Lab Komputer') OR
    (l.judul='Tempat sampah penuh' AND k.nama='Kebersihan' AND o.nama='Kantin')
  );")"
check "Relasi pengguna, kategori, lokasi setiap laporan demo benar" "$MAPPING_BENAR" "8"
check "Riwayat status demo terhubung ke laporan yang valid" \
  "$(q "SELECT COUNT(*) FROM riwayat_status r JOIN laporan l ON l.id=r.laporan_id WHERE r.status='dilaporkan';")" "8"

SEED_LAGI_OUT="$(run_seed)"
SEED_LAGI_RC=$?
check "Seed demo ditolak pada database yang tidak kosong" "$SEED_LAGI_RC" "2"
check "Akun demo tidak berubah setelah seed ditolak" "$(q "SELECT COUNT(*) FROM users;")" "2"
check "Laporan demo tidak berubah setelah seed ditolak" "$(q "SELECT COUNT(*) FROM laporan;")" "8"

TARGET_OUT="$("$PHP_BIN" "$ROOT/tools/seed_demo.php" "--database=db_upkeep" 2>&1)"
TARGET_RC=$?
check "Seed demo menolak database operasional db_upkeep" "$TARGET_RC" "2"
case "$TARGET_OUT" in
  *Ditolak*) ok "Pesan penolakan target database operasional jelas" ;;
  *) bad "Pesan penolakan target database operasional jelas" "output=$TARGET_OUT" ;;
esac

HOST_OUT="$(DB_HOST=192.0.2.1 "$PHP_BIN" "$ROOT/tools/seed_demo.php" "--database=db_upkeep_test" 2>&1)"
HOST_RC=$?
check "Seed demo menolak host non-lokal" "$HOST_RC" "2"

# ============ E. Migration menjaga data lama ============
FK_NAME="$(q "SELECT CONSTRAINT_NAME FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA='$INSTALL_DB' AND TABLE_NAME='riwayat_status' AND COLUMN_NAME='user_id' AND REFERENCED_TABLE_NAME IS NOT NULL LIMIT 1;")"
if [ -n "$FK_NAME" ]; then
  "${MYSQL[@]}" "$INSTALL_DB" -e "ALTER TABLE riwayat_status DROP FOREIGN KEY \`$FK_NAME\`;" >/dev/null 2>&1
fi
"${MYSQL[@]}" "$INSTALL_DB" -e "ALTER TABLE riwayat_status DROP COLUMN user_id;" >/dev/null 2>&1
RIWAYAT_SEBELUM="$(q "SELECT COUNT(*) FROM riwayat_status;")"
"${MYSQL[@]}" "$INSTALL_DB" < "$ROOT/migrations/2026-12-06_riwayat_status_user_id.sql" >/dev/null 2>&1
if [ $? -eq 0 ]; then ok "Migration berhasil pada database lama"; else bad "Migration berhasil pada database lama" "mysql migration gagal"; fi
check "Migration menambah kembali kolom user_id" "$(q "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='$INSTALL_DB' AND TABLE_NAME='riwayat_status' AND COLUMN_NAME='user_id';")" "1"
check "Data riwayat lama tetap tersedia setelah migration" "$(q "SELECT COUNT(*) FROM riwayat_status;")" "$RIWAYAT_SEBELUM"
"${MYSQL[@]}" "$INSTALL_DB" < "$ROOT/migrations/2026-12-06_riwayat_status_user_id.sql" >/dev/null 2>&1 \
  && ok "Migration aman dijalankan ulang" || bad "Migration aman dijalankan ulang" "run kedua gagal"
check "Data riwayat tetap utuh setelah migration ulang" "$(q "SELECT COUNT(*) FROM riwayat_status;")" "$RIWAYAT_SEBELUM"

# Migration rate limiting login (UPK-005) pada database lama.
"${MYSQL[@]}" "$INSTALL_DB" -e "DROP TABLE IF EXISTS login_attempts;" >/dev/null 2>&1
"${MYSQL[@]}" "$INSTALL_DB" < "$ROOT/migrations/2026-12-16_login_attempts.sql" >/dev/null 2>&1 \
  && ok "Migration menambah tabel login_attempts" || bad "Migration menambah tabel login_attempts" "mysql migration gagal"
check "Tabel login_attempts tersedia" "$(q "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='$INSTALL_DB' AND TABLE_NAME='login_attempts';")" "1"
"${MYSQL[@]}" "$INSTALL_DB" < "$ROOT/migrations/2026-12-16_login_attempts.sql" >/dev/null 2>&1 \
  && ok "Migration login_attempts aman dijalankan ulang" || bad "Migration login_attempts aman dijalankan ulang" "run kedua gagal"
check "Data laporan tetap utuh setelah migration login_attempts" "$(q "SELECT COUNT(*) FROM laporan;")" "8"

# ============ F. Reset database hanya untuk lingkungan uji ============
OUT1="$(env -u UPKEEP_TESTING DB_NAME="$INSTALL_DB" DB_HOST="$DB_HOST" DB_PORT="$DB_PORT" PHP_BIN="$PHP_BIN" MYSQL_BIN="$MYSQL_BIN" bash "$ROOT/tests/reset_database.sh" 2>&1)"
RC1=$?
check "Reset ditolak tanpa UPKEEP_TESTING=1" "$RC1" "2"

OUT2="$(UPKEEP_TESTING=1 DB_NAME=db_upkeep DB_HOST="$DB_HOST" DB_PORT="$DB_PORT" PHP_BIN="$PHP_BIN" MYSQL_BIN="$MYSQL_BIN" bash "$ROOT/tests/reset_database.sh" 2>&1)"
RC2=$?
check "Reset ditolak untuk database db_upkeep (non-uji)" "$RC2" "2"

OUT3="$(UPKEEP_TESTING=1 DB_NAME=db_upkeep_test DB_HOST=192.0.2.1 DB_PORT="$DB_PORT" PHP_BIN="$PHP_BIN" MYSQL_BIN="$MYSQL_BIN" bash "$ROOT/tests/reset_database.sh" 2>&1)"
RC3=$?
check "Reset ditolak untuk host non-lokal" "$RC3" "2"

check "Database uji instalasi tidak berubah setelah reset ditolak" "$(q "SELECT COUNT(*) FROM laporan;")" "8"

echo "----------------------------------------"
echo "TOTAL PASS=$PASS FAIL=$FAIL SKIPPED=0"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
