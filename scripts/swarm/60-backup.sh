#!/usr/bin/env bash
# ============================================================
# SAO LƯU CỤM 3 MÁY (tương đương backup-offsite.sh của bản một máy): CSDL trung tâm, CSDL từng phòng, kho tệp từng phòng.
#   bash scripts/swarm/60-backup.sh                       # đích mặc định: thư mục OneDrive của Windows (nếu thấy)
#   BACKUP_DIR=/duong/dan bash scripts/swarm/60-backup.sh
# - Đọc từ máy chính hiện tại của từng cụm CSDL (hỏi Patroni), nên vẫn chạy được khi một máy đã chết.
# - Mọi tệp dữ liệu MÃ HÓA AES-256-CBC (PBKDF2 200000 vòng) bằng BACKUP_ENCRYPTION_KEY trong .env; thiếu khóa thì DỪNG.
# - manifest.txt: SHA-256 của tệp đã mã hóa và số dòng từng bảng lúc sao lưu (61-restore-test.sh đối chiếu).
# - Kho tệp chưa sẵn sàng thì bỏ qua phần tệp và ghi rõ trong manifest (không báo thành công giả).
# - Không xóa bản sao lưu cũ.
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
KEY="$(printf '%s' "${BACKUP_ENCRYPTION_KEY:-}" | tr -d '\r')"
[ "${#KEY}" -ge 32 ] || { echo "Thiếu hoặc quá ngắn BACKUP_ENCRYPTION_KEY trong .env (cần >= 32 ký tự). DỪNG: không sao lưu chưa mã hóa."; exit 1; }
export BACKUP_KEY_CLEAN="$KEY"
ENC() { openssl enc -aes-256-cbc -salt -pbkdf2 -iter 200000 -pass env:BACKUP_KEY_CLEAN; }

if [ -z "${BACKUP_DIR:-}" ]; then
  for d in /mnt/c/Users/*/OneDrive; do case "$d" in */Default*|*/Public/*|*"/All Users/"*) continue;; esac; [ -d "$d" ] && mkdir -p "$d/dms_backups" 2>/dev/null && BACKUP_DIR="$d/dms_backups" && break; done
fi
[ -n "${BACKUP_DIR:-}" ] || { echo "Không thấy thư mục OneDrive; đặt BACKUP_DIR=<thư mục ngoài máy hoặc ổ khác>."; exit 1; }
STAMP=$(date +%Y%m%d_%H%M%S); DEST="$BACKUP_DIR/cluster_$STAMP"; mkdir -p "$DEST" || exit 1
MAN="$DEST/manifest.txt"; echo "# DMS cụm 3 máy, sao lưu $STAMP (aes-256-cbc, pbkdf2, iter 200000)" > "$MAN"
sha() { sha256sum "$1" | awk '{print $1}'; }
rec() { echo "$1" >> "$MAN"; note "$1"; }
FAILN=0

# Thông tin đăng nhập theo cụm: user mật-khẩu tên-CSDL
creds() { case "$1" in
  central) echo "$POSTGRES_CENTRAL_USER $POSTGRES_CENTRAL_PASSWORD $POSTGRES_CENTRAL_DB";;
  hr)      echo "$POSTGRES_HR_USER $POSTGRES_HR_PASSWORD $POSTGRES_HR_DB";;
  acc)     echo "$POSTGRES_ACC_USER $POSTGRES_ACC_PASSWORD $POSTGRES_ACC_DB";;
  *)       dept_env "$1";;
esac; }
# Chạy lệnh postgres-client trong mạng dms-net với mật khẩu qua biến môi trường
pgrun() { local scope=$1; shift; local c=($(creds "$scope"))
  docker run --rm -i --network dms-net -e PGPASSWORD="${c[1]}" -e U="${c[0]}" -e D="${c[2]}" --entrypoint sh "$TOOL_IMG" -c "$*"; }

SCOPES="central ${DEPTS:-hr acc sales}"
say "1. CSDL (đọc từ máy chính hiện tại của từng cụm)"
for s in $SCOPES; do
  L=$(ctool leader "$s"); [ -n "$L" ] || { rec "db $s LỖI không có máy chính"; FAILN=$((FAILN+1)); continue; }
  f="$DEST/db_$s.sql.gz.enc"
  if pgrun "$s" "pg_dump -h $L -U \"\$U\" -d \"\$D\" --no-owner" | gzip -c | ENC > "$f" && [ -s "$f" ]; then
    rec "db $s $(basename "$f") $(sha "$f") $(stat -c %s "$f") (từ $L)"
    # số dòng từng bảng tại thời điểm sao lưu, để kiểm khôi phục
    pgrun "$s" "psql -h $L -U \"\$U\" -d \"\$D\" -tA -F' ' -f -" <<SQL | sed "s/^/rows $s /" >> "$MAN"
select table_name, (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', table_schema, table_name), false, true, '')))[1]::text
from information_schema.tables where table_schema = 'public' and table_type = 'BASE TABLE' order by 1;
SQL
  else rec "db $s LỖI pg_dump từ $L"; FAILN=$((FAILN+1)); fi
done

say "2. Kho tệp từng phòng"
if [ "$(probe http://objstore:9000/minio/health/cluster)" = 200 ]; then
  for d in ${DEPTS:-hr acc sales}; do
    b=$([ "$d" = acc ] && echo accounting-documents || echo "$d-documents"); f="$DEST/files_$d.tar.gz.enc"
    if docker run --rm --network dms-net -e MC_HOST_c="http://$MINIO_CLUSTER_ROOT_USER:$MINIO_CLUSTER_ROOT_PASSWORD@objstore:9000" \
         --entrypoint sh "$REGISTRY/dms/minio:1.0" -c "mkdir -p /tmp/m && mc mirror -q c/$b /tmp/m >/dev/null && tar -C /tmp/m -czf - ." | ENC > "$f" && [ -s "$f" ]; then
      rec "files $d $(basename "$f") $(sha "$f") $(stat -c %s "$f")"
    else rec "files $d LỖI mirror bucket $b"; FAILN=$((FAILN+1)); fi
  done
else rec "files BỎ QUA: kho tệp chưa sẵn sàng (cần đủ 3 máy lần đầu)"; fi

say "Xong: $DEST ($FAILN lỗi)"
[ "$FAILN" -eq 0 ]
