#!/usr/bin/env bash
# ============================================================
# BỘ TỰ CO GIÃN BACKEND PHÒNG BAN: đông thì thêm bản, thưa thì bớt, luôn giữ tối thiểu 1 bản mỗi máy (3 bản mỗi phòng).
#   sudo bash scripts/swarm/48-co-gian-phong.sh cai         # cài thành dịch vụ hệ thống trên máy này (tự chạy khi khởi động)
#   bash scripts/swarm/48-co-gian-phong.sh trang-thai       # số bản từng phòng theo máy, tải hiện tại
#   bash scripts/swarm/48-co-gian-phong.sh nhat-ky          # các lần thêm/bớt gần đây
#   sudo bash scripts/swarm/48-co-gian-phong.sh go          # gỡ dịch vụ (số bản giữ nguyên như lúc gỡ)
#   bash scripts/swarm/48-co-gian-phong.sh chay             # chạy trực tiếp ở cửa sổ này (thử nghiệm)
# Cài trên cả 3 máy điều khiển để không phụ thuộc một máy: chỉ máy có nhãn nhỏ nhất đang sống ra quyết định.
# Ngưỡng đổi bằng biến môi trường (xem lib/co_gian.py): UP_INFLIGHT, DOWN_AFTER, MAX_PER_MACHINE, MIN_FREE_MB...
# Không mount docker.sock vào container: bộ co giãn chạy trên máy, gọi lệnh docker của máy điều khiển cụm.
# Lưu ý: chạy lại 31-deploy-department.sh đưa số bản về 1 mỗi máy; bộ co giãn tự thêm lại nếu còn đông.
# ============================================================
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
PY="$DIR/lib/co_gian.py"
UNIT=/etc/systemd/system/dms-co-gian.service
case "${1:-}" in
  cai)
    [ "$(id -u)" = 0 ] || { echo "Cần sudo"; exit 1; }
    cat > "$UNIT" <<UNITEOF
[Unit]
Description=DMS: tự co giãn backend phòng ban
After=docker.service
Wants=docker.service

[Service]
ExecStart=/usr/bin/python3 -u $PY chay
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
UNITEOF
    systemctl daemon-reload; systemctl enable --now dms-co-gian.service
    sleep 3; systemctl --no-pager --lines=5 status dms-co-gian.service | sed -n '1,3p;/^$/,$p' ;;
  go)
    [ "$(id -u)" = 0 ] || { echo "Cần sudo"; exit 1; }
    systemctl disable --now dms-co-gian.service 2>/dev/null || true; rm -f "$UNIT"; systemctl daemon-reload
    docker rm -f dms-co-gian-prom >/dev/null 2>&1 || true; echo "đã gỡ bộ tự co giãn" ;;
  nhat-ky) journalctl -u dms-co-gian.service --no-pager -o cat -n "${2:-30}" ;;
  trang-thai) exec python3 "$PY" trang-thai ;;
  chay) exec python3 -u "$PY" chay ;;
  *) sed -n '3,12p' "$0" ;;
esac
