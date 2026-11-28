#!/usr/bin/env bash
# ============================================================
# BƯỚC 5b (máy 1): triển khai toàn bộ hệ thống lên cụm 3 máy.
#   bash scripts/swarm/30-deploy.sh                       # lõi + 3 phòng HR, ACC, SALES
#   bash scripts/swarm/30-deploy.sh --core                # chỉ cập nhật stack lõi
#   LAN_VIP=192.168.1.250 LAN_PEERS=192.168.1.11,192.168.1.12,192.168.1.13 bash scripts/swarm/30-deploy.sh --core
#                                                         # ngày demo: bật địa chỉ ảo trên Wi-Fi chung
# Chạy lại bao nhiêu lần cũng được: Swarm chỉ thay phần đã đổi (cập nhật cuốn chiếu, không dừng cả hệ thống).
# Cần: .env (và departments/*.env nếu có phòng khác HR, ACC) chép từ máy đang chạy hệ thống; 20-build-push.sh đã chạy.
# ============================================================
set -euo pipefail
cd "$(dirname "$0")/../.."
MODE="${1:-all}"
say() { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }
ok()  { printf '   \033[32mOK\033[0m %s\n' "$*"; }

[ -f .env ] || { echo "Thiếu .env: chép từ máy đang chạy hệ thống (xem docs/16 bước 5)"; exit 1; }
[ "$(docker info --format '{{.Swarm.ControlAvailable}}')" = true ] || { echo "Máy này không phải manager của cụm"; exit 1; }
N=$(docker node ls --format '{{.Hostname}}' | wc -l)
[ "$N" -ge 3 ] || echo "   CHÚ Ý: cụm mới có $N máy. Thành phần ghim vào máy chưa có sẽ ở trạng thái Pending cho tới khi máy đó tham gia."

say "1. Bí mật của cụm (sinh một lần, lưu deploy/swarm/cluster.env, không commit)"
mkdir -p deploy/swarm
if [ ! -f deploy/swarm/cluster.env ]; then
  umask 077
  printf 'MINIO_CLUSTER_ROOT_USER=dms-root\nMINIO_CLUSTER_ROOT_PASSWORD=%s\n' "$(openssl rand -hex 20)" > deploy/swarm/cluster.env
  ok "đã sinh mật khẩu quản trị kho tệp"
fi
set -a; . <(sed 's/\r$//' .env); . deploy/swarm/cluster.env; set +a
export REGISTRY=127.0.0.1:5000 CFG_VER=$(date +%Y%m%d%H%M%S) LAN_VIP="${LAN_VIP:-}" LAN_PEERS="${LAN_PEERS:-}"

# Danh sách phòng: HR, ACC và mọi departments/<mã>.env
# Danh sách phòng triển khai: mặc định HR ACC SALES (departments/ còn tệp của phòng đã gỡ, vd LEGAL, nên không tự quét).
# Thêm phòng: CLUSTER_DEPTS="HR ACC SALES MKT" bash scripts/swarm/30-deploy.sh, hoặc chạy riêng 31-deploy-department.sh MKT "Tên".
DEPTS="${CLUSTER_DEPTS:-HR ACC SALES}"

say "2. Bản đồ cụm cho trang Theo dõi chuyển đổi"
mach() { docker node ls -q | while read -r id; do docker node inspect "$id" --format '{{.Spec.Labels.machine}} {{.Description.Hostname}}'; done | awk -v m="$1" '$1==m {print $2}'; }
export CLUSTER_MACHINES="m1|Máy 1 ($(mach m1))|node-exporter-1;m2|Máy 2 ($(mach m2))|node-exporter-2;m3|Máy 3 ($(mach m3))|node-exporter-3"
P1="etcd-1,central-pg-1,kafka-1,debezium-1,redis-1,redis-sentinel-1,minio-1,search-1"
P2="etcd-2,central-pg-2,kafka-2,debezium-2,redis-2,redis-sentinel-2,minio-2,search-2"
P3="etcd-3,central-pg-3,kafka-3,debezium-3,redis-3,redis-sentinel-3,minio-3,search-3"
PATRONI="Trung tâm=central-pg-1:8008,central-pg-2:8008,central-pg-3:8008"
HTTP="Search Gateway=search-1:3003,search-2:3003,search-3:3003"
for d in $DEPTS; do
  l=$(echo "$d" | tr 'A-Z' 'a-z')
  P1="$P1,$l-pg-1,dept-$l-1"; P2="$P2,$l-pg-2,dept-$l-2"; P3="$P3,$l-pg-3,dept-$l-3"
  PATRONI="$PATRONI;Phòng $d=$l-pg-1:8008,$l-pg-2:8008,$l-pg-3:8008"
  HTTP="$HTTP;Node $d=dept-$l-1:3000,dept-$l-2:3000,dept-$l-3:3000"
done
export CLUSTER_PLACEMENT="m1=$P1;m2=$P2;m3=$P3" CLUSTER_PATRONI="$PATRONI" CLUSTER_HTTP="$HTTP"
ok "phòng ban: $DEPTS"

say "3. Triển khai stack lõi (etcd, CSDL trung tâm, Kafka, Debezium, Redis, kho tệp, tìm kiếm, gateway, giám sát)"
docker stack deploy --resolve-image always -c deploy/swarm/stack-core.yml dms >/dev/null
ok "đã gửi lệnh triển khai"

say "4. Chờ lõi sẵn sàng (lần đầu 3-6 phút: kéo image, khởi tạo cụm)"
probe() { docker run --rm --network dms-net curlimages/curl:8.10.1 -s -m 3 -o /dev/null -w '%{http_code}' "$1" 2>/dev/null || true; }
for i in $(seq 1 120); do
  E=0; for n in 1 2 3; do [ "$(probe http://etcd-$n:2379/health)" = 200 ] && E=$((E+1)); done
  P=0; for n in 1 2 3; do [ "$(probe http://central-pg-$n:8008/primary)" = 200 ] && P=$((P+1)); done
  M=$(probe http://objstore:9000/minio/health/cluster)
  S=$(probe http://search-engine-service:3003/health)
  printf '\r   etcd %s/3 | CSDL trung tâm có máy chính: %s | kho tệp: %s | tìm kiếm: %s   ' "$E" "$([ $P -eq 1 ] && echo có || echo chưa)" "$M" "$S"
  # Kho tệp không chặn: lần đầu MinIO cần đủ 3 máy để định dạng ổ; 31-deploy-department.sh tự bỏ qua bucket khi chưa có
  [ "$E" -ge 2 ] && [ "$P" -eq 1 ] && [ "$S" = 200 ] && { [ "$M" = 200 ] || [ "$i" -ge 24 ]; } && break
  sleep 5
done
echo
[ "$S" = 200 ] && ok "lõi đã sẵn sàng" || { echo "   Lõi chưa sẵn sàng sau 10 phút. Xem: docker service ls  và  docker service ps dms_<tên> --no-trunc"; exit 1; }

if [ "$MODE" != "--core" ]; then
  for d in $DEPTS; do bash scripts/swarm/31-deploy-department.sh "$d"; done
fi

say "XONG"
TSIP=$(tailscale ip -4 2>/dev/null | head -1 || true)
echo "   Giao diện:  http://${TSIP:-<địa-chỉ-máy-bất-kỳ>}:8000   (máy nào trong cụm cũng vào được)"
[ -n "$LAN_VIP" ] && echo "   Địa chỉ ảo LAN (demo): http://$LAN_VIP:8000"
echo "   Trạng thái: docker service ls   |   Theo dõi chuyển đổi: đăng nhập Ban Giám đốc, mục Theo dõi chuyển đổi"
echo "   Giám sát (Grafana, Prometheus, Jaeger): bash scripts/swarm/open-monitoring.sh"
