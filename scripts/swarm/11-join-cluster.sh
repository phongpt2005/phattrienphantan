#!/usr/bin/env bash
# ============================================================
# BƯỚC 4 (chạy trên MÁY 2 và MÁY 3): tham gia cụm.
#   bash scripts/swarm/11-join-cluster.sh <TOKEN> <địa chỉ Tailscale máy 1>
# Lệnh đầy đủ (đã điền token và địa chỉ) nằm sẵn trong tệp hướng dẫn do 10-init-cluster.sh sinh ra ở máy 1.
# Máy 1 chưa bật thì script tự chờ (tối đa 30 phút). Tham gia xong tự gắn nhãn theo tên máy: dms-may-2 -> m2, dms-may-3 -> m3.
# ============================================================
set -euo pipefail
say() { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }
ok()  { printf '   \033[32mOK\033[0m %s\n' "$*"; }

TOKEN="${1:?thiếu token: dùng đúng lệnh trong tệp hướng dẫn}"
MANAGER="${2:?thiếu địa chỉ máy 1: dùng đúng lệnh trong tệp hướng dẫn}"
HOST=$(hostname)
case "$HOST" in
  *may-2*|*may2*) LABEL=m2 ;;
  *may-3*|*may3*) LABEL=m3 ;;
  *) echo "Tên máy là '$HOST'. Tên phải là dms-may-2 hoặc dms-may-3. Đổi bằng: sudo hostnamectl set-hostname dms-may-2 (hoặc dms-may-3), rồi chạy lại lệnh này."; exit 1 ;;
esac
TSIP=$(tailscale ip -4 | head -1)

if [ "$(docker info --format '{{.Swarm.LocalNodeState}}')" = active ]; then
  ok "máy này đã ở trong cụm"
else
  say "Chờ máy 1 ($MANAGER) sẵn sàng"
  for i in $(seq 1 360); do
    if timeout 3 bash -c "echo > /dev/tcp/$MANAGER/2377" 2>/dev/null; then break; fi
    [ $((i % 12)) -eq 1 ] && echo "   chưa thấy máy 1 (đã chờ $((i * 5 / 60)) phút): máy 1 cần đang bật"
    sleep 5
  done
  timeout 3 bash -c "echo > /dev/tcp/$MANAGER/2377" 2>/dev/null || { echo "Sau 30 phút vẫn chưa thấy máy 1. Kiểm tra: tailscale status"; exit 1; }
  ok "thấy máy 1"
  say "Tham gia cụm"
  docker swarm join --advertise-addr "$TSIP" --data-path-addr "$TSIP" --listen-addr "$TSIP:2377" --token "$TOKEN" "$MANAGER:2377"
fi

say "Gắn nhãn máy $LABEL"
for i in $(seq 1 20); do
  docker node update --label-add machine=$LABEL "$(docker info --format '{{.Swarm.NodeID}}')" >/dev/null 2>&1 && break
  sleep 3
done
ok "máy này là $LABEL"

say "Các máy trong cụm"
docker node ls --format '   {{.Hostname}}  {{.Status}}  {{.ManagerStatus}}'
echo
echo "XONG. Máy này đã ở trong cụm. Không cần làm gì thêm: hệ thống tự chạy phần của máy này khi được triển khai."
