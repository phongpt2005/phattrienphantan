#!/usr/bin/env bash
# ============================================================
# DIỄN TẬP KHÔI PHỤC bản sao lưu của cụm (một bản sao lưu chưa khôi phục thử thì coi như chưa có).
#   bash scripts/swarm/61-restore-test.sh                 # bản mới nhất trong BACKUP_DIR (mặc định OneDrive)
#   bash scripts/swarm/61-restore-test.sh /duong/dan/cluster_YYYYMMDD_HHMMSS
# Với từng CSDL: kiểm SHA-256 tệp mã hóa, giải mã, nạp vào một PostgreSQL 16 TẠM (container riêng, không nối cụm,
# xóa khi xong), rồi so số dòng từng bảng với manifest. Với kho tệp: giải mã và liệt kê được tar.
# Không động vào dữ liệu đang chạy.
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
KEY="$(printf '%s' "${BACKUP_ENCRYPTION_KEY:-}" | tr -d '\r')"; export BACKUP_KEY_CLEAN="$KEY"
DEC() { openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:BACKUP_KEY_CLEAN; }
if [ -n "${1:-}" ]; then SRC=$1; else
  [ -n "${BACKUP_DIR:-}" ] || for d in /mnt/c/Users/*/OneDrive; do case "$d" in */Default*|*/Public/*|*"/All Users/"*) continue;; esac; [ -d "$d" ] && mkdir -p "$d/dms_backups" 2>/dev/null && BACKUP_DIR="$d/dms_backups" && break; done
  SRC=$(ls -d "${BACKUP_DIR:-/nonexistent}"/cluster_* 2>/dev/null | sort | tail -1)
fi
[ -f "${SRC:-}/manifest.txt" ] || { echo "Không thấy bản sao lưu (manifest.txt)"; exit 1; }
say "Diễn tập khôi phục: $SRC"
PASS=0; FAIL=0
PG=dms-restore-test
trap 'docker rm -f $PG >/dev/null 2>&1' EXIT

grep '^db ' "$SRC/manifest.txt" | grep -v LỖI | while read -r _ scope file hash _rest; do echo "$scope $file $hash"; done > /tmp/dms-rt-list
while read -r scope file hash; do
  say "CSDL $scope"
  [ "$(sha256sum "$SRC/$file" | awk '{print $1}')" = "$hash" ] && ok "SHA-256 tệp mã hóa khớp manifest" || { bad "SHA-256 không khớp: tệp hỏng hoặc bị sửa"; continue; }
  docker rm -f $PG >/dev/null 2>&1
  docker run -d --name $PG -e POSTGRES_PASSWORD=restore -e POSTGRES_DB=r postgres:16-alpine >/dev/null
  # Ảnh postgres khởi động hai lần (lần đầu chỉ nghe socket để khởi tạo). Chờ qua TCP: chỉ máy chủ thật mới nghe TCP.
  for i in $(seq 1 60); do docker exec $PG pg_isready -h 127.0.0.1 -U postgres -d r >/dev/null 2>&1 && break; sleep 1; done
  if DEC < "$SRC/$file" | gunzip -c | docker exec -i $PG psql -h 127.0.0.1 -q -U postgres -d r -v ON_ERROR_STOP=0 >/tmp/dms-rt-log 2>&1; then
    ok "giải mã và nạp xong ($(grep -c ERROR /tmp/dms-rt-log) dòng ERROR, thường là vai trò/quyền không có ở máy tạm)"
  else bad "không nạp được: $(grep -m1 -iE 'error|fatal|bad decrypt|unexpected' /tmp/dms-rt-log | cut -c1-160)"; continue; fi
  miss=0; tot=0
  while read -r _ _ t n; do tot=$((tot+1))
    got=$(docker exec $PG psql -U postgres -d r -tAc "select count(*) from \"$t\"" 2>/dev/null)
    [ "$got" = "$n" ] || { miss=$((miss+1)); note "bảng $t: sao lưu $n dòng, khôi phục ${got:-lỗi}"; }
  done < <(grep "^rows $scope " "$SRC/manifest.txt")
  [ "$tot" -gt 0 ] && [ "$miss" -eq 0 ] && ok "$tot bảng, số dòng khớp manifest" || bad "$miss/$tot bảng lệch số dòng"
done < /tmp/dms-rt-list
rm -f /tmp/dms-rt-list /tmp/dms-rt-log

for f in "$SRC"/files_*.tar.gz.enc; do [ -f "$f" ] || continue
  n=$(DEC < "$f" | tar -tzf - 2>/dev/null | grep -vc '/$')
  [ -n "$n" ] && ok "$(basename "$f"): giải mã và đọc được, $n tệp" || bad "$(basename "$f"): không giải mã/đọc được"
done
grep -q '^files BỎ QUA' "$SRC/manifest.txt" && note "bản này không có kho tệp (kho tệp chưa sẵn sàng lúc sao lưu)"
say "Tổng: $PASS đạt, $FAIL không đạt"
[ "$FAIL" -eq 0 ]
