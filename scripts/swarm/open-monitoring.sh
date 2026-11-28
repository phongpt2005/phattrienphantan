#!/usr/bin/env bash
# ============================================================
# Mở tạm giao diện giám sát của cụm trên MÁY NÀY (chỉ 127.0.0.1, không mở ra mạng: hệ thống chỉ công bố 8000 và 3001).
#   bash scripts/swarm/open-monitoring.sh
#   Grafana http://127.0.0.1:3000 | Prometheus http://127.0.0.1:9090 | Jaeger http://127.0.0.1:16686
# Xem từ Windows: mở PowerShell mới, chạy  ssh -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 16686:127.0.0.1:16686 <tài-khoản>@<địa-chỉ-máy-ảo>
# rồi mở trình duyệt Windows vào các địa chỉ trên. Nhấn Ctrl+C ở cửa sổ này để đóng.
# ============================================================
set -euo pipefail
cleanup() { docker rm -f dms-mon-grafana dms-mon-prom dms-mon-jaeger >/dev/null 2>&1 || true; }
trap cleanup EXIT INT TERM
cleanup
for x in "grafana 3000 grafana:3000" "prom 9090 prometheus:9090" "jaeger 16686 jaeger:16686"; do
  set -- $x
  docker run -d --rm --name "dms-mon-$1" --network dms-net -p "127.0.0.1:$2:$2" alpine/socat:1.8.0.0 \
    "tcp-listen:$2,fork,reuseaddr" "tcp:$3" >/dev/null
done
echo "Grafana    http://127.0.0.1:3000   (tài khoản admin, mật khẩu GRAFANA_ADMIN_PASSWORD trong .env)"
echo "Prometheus http://127.0.0.1:9090"
echo "Jaeger     http://127.0.0.1:16686"
echo "Nhấn Ctrl+C để đóng."
while true; do sleep 3600; done
