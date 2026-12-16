#!/usr/bin/env bash
# Reset database pengujian db_upkeep_test ke kondisi awal:
#   skema dari database.sql + seed demo lewat tools/seed_demo.php.
#
# HANYA untuk lingkungan uji:
#   - Wajib UPKEEP_TESTING=1.
#   - Host wajib lokal (127.0.0.1, localhost, ::1).
#   - Nama database wajib db_upkeep_test.
# Database operasional tidak pernah disentuh.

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

abort() {
  printf 'ABORT | %s\n' "$1" >&2
  exit 2
}

[ "${UPKEEP_TESTING:-}" = "1" ] || abort "Reset database ditolak: wajib UPKEEP_TESTING=1."

case "$DB_HOST" in
  127.0.0.1|localhost|::1) ;;
  *) abort "Reset database ditolak: DB_HOST='$DB_HOST' bukan host lokal." ;;
esac

[ "$DB_NAME" = "db_upkeep_test" ] || abort "Reset database ditolak: DB_NAME='$DB_NAME', hanya db_upkeep_test yang boleh di-reset."

command -v "$PHP_BIN" >/dev/null 2>&1 || abort "PHP tidak ditemukan: $PHP_BIN (set PHP_BIN)."
command -v "$MYSQL_BIN" >/dev/null 2>&1 || abort "Klien mysql tidak ditemukan: $MYSQL_BIN (set MYSQL_BIN)."

MYSQL=( "$MYSQL_BIN" --protocol=TCP -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" --default-character-set=utf8mb4 )
if [ -n "$DB_PASS" ]; then
  export MYSQL_PWD="$DB_PASS"
fi

# Hanya database uji yang dibuat/di-reset.
"${MYSQL[@]}" -e "CREATE DATABASE IF NOT EXISTS db_upkeep_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;" >/dev/null 2>&1 \
  || abort "MySQL uji tidak dapat dihubungi atau database uji gagal disiapkan di $DB_HOST:$DB_PORT."

"${MYSQL[@]}" db_upkeep_test -e "SET FOREIGN_KEY_CHECKS=0; DROP TABLE IF EXISTS riwayat_status, laporan, lokasi, kategori, users, login_attempts; SET FOREIGN_KEY_CHECKS=1;" >/dev/null 2>&1 \
  || abort "Gagal membersihkan tabel database uji db_upkeep_test."

sed 's/db_upkeep/db_upkeep_test/g' "$ROOT/database.sql" | tr -d '\r' | "${MYSQL[@]}" >/dev/null 2>&1 \
  || abort "Gagal memuat skema database uji dari database.sql."

# Seed demo hanya lewat mekanisme yang memvalidasi target database uji.
DB_HOST="$DB_HOST" DB_PORT="$DB_PORT" DB_USER="$DB_USER" DB_PASS="$DB_PASS" \
  "$PHP_BIN" "$ROOT/tools/seed_demo.php" "--database=db_upkeep_test" >/dev/null 2>&1 \
  || abort "Gagal memuat seed demo pengujian lewat tools/seed_demo.php."

printf 'Database uji db_upkeep_test siap (skema + seed demo).\n'
