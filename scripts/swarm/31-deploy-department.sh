#!/usr/bin/env bash
# ============================================================
# Triển khai (hoặc cập nhật) MỘT phòng ban lên cụm 3 máy thành stack riêng dms-<mã>.
#   bash scripts/swarm/31-deploy-department.sh HR
#   bash scripts/swarm/31-deploy-department.sh SALES
#   bash scripts/swarm/31-deploy-department.sh MKT "Phòng Marketing"     # phòng mới: tự sinh departments/mkt.env
# Thông tin phòng: HR, ACC lấy từ .env; phòng khác từ departments/<mã>.env (add-department.sh sinh ra, hoặc script này).
# Làm: tạo bucket và tài khoản kho tệp riêng của phòng, deploy stack, chờ CSDL có máy chính và node trả lời, đăng ký
# connector Debezium (CDC) và phát lại tài liệu hiện có. Không đụng stack lõi hay phòng khác (R3).
# Thường được 30-deploy.sh gọi; chạy riêng khi thêm phòng mới sau này.
# ============================================================
set -euo pipefail
cd "$(dirname "$0")/../.."
CODE=$(echo "${1:?thiếu mã phòng, vd HR}" | tr 'a-z' 'A-Z'); lc=$(echo "$CODE" | tr 'A-Z' 'a-z')
NAME_ARG="${2:-}"
say() { printf '\n\033[1;34m== [%s] %s\033[0m\n' "$CODE" "$*"; }
ok()  { printf '   \033[32mOK\033[0m %s\n' "$*"; }

set -a; . <(sed 's/\r$//' .env); [ -f deploy/swarm/cluster.env ] && . deploy/swarm/cluster.env; set +a
export REGISTRY=${REGISTRY:-127.0.0.1:5000} CFG_VER=${CFG_VER:-$(date +%Y%m%d%H%M%S)}

case "$CODE" in
  HR)  export DEPT_NAME="${NAME_ARG:-Phòng Nhân sự}" DEPT_DB_USER=$POSTGRES_HR_USER DEPT_DB_PASSWORD=$POSTGRES_HR_PASSWORD DEPT_DB_NAME=$POSTGRES_HR_DB \
            DEPT_MINIO_USER=$MINIO_HR_ROOT_USER DEPT_MINIO_PASSWORD=$MINIO_HR_ROOT_PASSWORD BUCKET=hr-documents ;;
  ACC) export DEPT_NAME="${NAME_ARG:-Phòng Kế toán}" DEPT_DB_USER=$POSTGRES_ACC_USER DEPT_DB_PASSWORD=$POSTGRES_ACC_PASSWORD DEPT_DB_NAME=$POSTGRES_ACC_DB \
            DEPT_MINIO_USER=$MINIO_ACC_ROOT_USER DEPT_MINIO_PASSWORD=$MINIO_ACC_ROOT_PASSWORD BUCKET=accounting-documents ;;
  *)
    F=departments/$lc.env
    if [ ! -f "$F" ]; then
      [ -n "$NAME_ARG" ] || { echo "Phòng mới cần tên: bash $0 $CODE \"Phòng ...\""; exit 1; }
      mkdir -p departments; umask 077
      cat > "$F" <<EOF
DEPT_CODE=$CODE
DEPT_LC=$lc
DEPT_NAME="$NAME_ARG"
DEPT_DB_USER=${lc}_admin
DEPT_DB_NAME=dms_${lc}
DEPT_DB_PASSWORD=$(openssl rand -hex 16)
DEPT_REPL_PASSWORD=$(openssl rand -hex 16)
DEPT_MINIO_USER=${lc}-minio
DEPT_MINIO_PASSWORD=$(openssl rand -hex 16)
EOF
      ok "đã sinh $F (mật khẩu ngẫu nhiên, không commit)"
    fi
    set -a; . <(sed 's/\r$//' "$F"); set +a
    export BUCKET=${lc}-documents
    [ -n "$NAME_ARG" ] && export DEPT_NAME="$NAME_ARG"
    ;;
esac
# Tài khoản replication (Debezium) dùng chung; phòng có mật khẩu replication riêng (vd SALES) thì dùng mật khẩu đó
export DEPT_REPL_USER=$POSTGRES_REPLICATION_USER
export DEPT_REPL_PASSWORD=${DEPT_REPL_PASSWORD:-$POSTGRES_REPLICATION_PASSWORD}

say "1. Kho tệp: bucket $BUCKET và tài khoản riêng của phòng"
# Kho tệp chưa sẵn sàng (vd MinIO lần đầu chờ đủ 3 máy để định dạng ổ) thì không chặn phòng ban: CSDL, node, CDC
# vẫn chạy, chỉ tải lên/tải về tệp báo lỗi. Chạy lại đúng script này khi kho tệp sẵn sàng để tạo bucket (idempotent).
OBJ=$(docker run --rm --network dms-net curlimages/curl:8.10.1 -s -m 3 -o /dev/null -w '%{http_code}' http://objstore:9000/minio/health/cluster 2>/dev/null || true)
if [ "$OBJ" != 200 ]; then
  printf '   \033[33mCHƯA\033[0m kho tệp chưa sẵn sàng (mã %s): bỏ qua bucket, chạy lại "bash %s %s" khi kho tệp sẵn sàng\n' "$OBJ" "$0" "$CODE"
else
POLICY=$(mktemp); cat > "$POLICY" <<EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:*"],"Resource":["arn:aws:s3:::$BUCKET","arn:aws:s3:::$BUCKET/*"]}]}
EOF
docker run --rm --network dms-net -v "$POLICY:/policy.json:ro" \
  -e MC_HOST_c="http://$MINIO_CLUSTER_ROOT_USER:$MINIO_CLUSTER_ROOT_PASSWORD@objstore:9000" \
  -e U="$DEPT_MINIO_USER" -e P="$DEPT_MINIO_PASSWORD" -e B="$BUCKET" -e N="dept-$lc" \
  --entrypoint sh "${REGISTRY:-127.0.0.1:5000}/dms/minio:1.0" -c '
    set -e
    for i in $(seq 1 60); do mc ready c >/dev/null 2>&1 && break; sleep 3; done
    mc mb --ignore-existing c/$B
    mc admin user add c "$U" "$P" >/dev/null
    mc admin policy create c "$N" /policy.json >/dev/null
    mc admin policy attach c "$N" --user "$U" >/dev/null 2>&1 || true
    echo "   bucket $B, tài khoản $U (chỉ thấy bucket này)"'
rm -f "$POLICY"
fi

say "2. Deploy stack dms-$lc"
mkdir -p deploy/swarm
OUT=deploy/swarm/.stack-$lc.yml
sed -e "s/__CODE__/$CODE/g" -e "s/__code__/$lc/g" -e "s/__BUCKET__/$BUCKET/g" deploy/swarm/stack-department.yml.tmpl > "$OUT"
docker stack deploy --resolve-image always -c "$OUT" "dms-$lc" >/dev/null
ok "đã gửi lệnh triển khai"

say "3. Chờ CSDL của phòng có máy chính (lần đầu: khởi tạo cụm và áp schema, 1-3 phút)"
for i in $(seq 1 90); do
  L=$(docker run --rm --network dms-net curlimages/curl:8.10.1 -s -m 3 -o /dev/null -w '%{http_code}' "http://$lc-db:8404/health" 2>/dev/null || true)
  P=""
  for n in 1 2 3; do
    c=$(docker run --rm --network dms-net curlimages/curl:8.10.1 -s -m 3 -o /dev/null -w '%{http_code}' "http://$lc-pg-$n:8008/primary" 2>/dev/null || true)
    [ "$c" = 200 ] && P=$lc-pg-$n
  done
  [ -n "$P" ] && break
  sleep 5
done
[ -n "$P" ] && ok "máy chính: $P" || { echo "   CSDL chưa có máy chính sau 7 phút: xem docker service logs dms-${lc}_${lc}-pg-1"; exit 1; }

say "4. Chờ node phòng ban trả lời"
for i in $(seq 1 60); do
  docker run --rm --network dms-net curlimages/curl:8.10.1 -fsS -m 3 "http://dept-$lc:3000/health" >/dev/null 2>&1 && break
  sleep 5
done
ok "dept-$lc trả lời"

say "5. Đăng ký connector Debezium (CDC) và phát lại tài liệu hiện có"
docker run --rm --network dms-net \
  -v "$PWD/infrastructure/debezium/register-connectors.sh:/register-connectors.sh:ro" \
  -v "$PWD/infrastructure/debezium/connector-template.json:/connector-template.json:ro" \
  -e CONNECT_URL=http://debezium-1:8083 -e REPL_USER="$DEPT_REPL_USER" -e REPL_PASSWORD="$DEPT_REPL_PASSWORD" \
  -e INTERNAL_SERVICE_TOKEN="$INTERNAL_SERVICE_TOKEN" -e RESYNC_AFTER_REGISTER=true \
  -e CONNECTORS="$CODE:$lc-db:$DEPT_DB_NAME" \
  --entrypoint /bin/sh quay.io/debezium/connect:2.7 /register-connectors.sh
ok "phòng $CODE đã chạy trên cụm"
