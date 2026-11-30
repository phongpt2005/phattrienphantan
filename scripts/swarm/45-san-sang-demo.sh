#!/usr/bin/env bash
# ============================================================
# KIỂM TRA SẴN SÀNG TRƯỚC BUỔI DEMO (chạy trên máy 1, khoảng 1–3 phút). Tự sửa các lỗi đã gặp, rồi in kết luận.
#   bash scripts/swarm/45-san-sang-demo.sh
# Tự sửa (an toàn, không đụng dữ liệu):
#   - service đứng 0/N dù máy đích đang sống (Swarm không tự xếp lại) -> ép xếp lại;
#   - cổng 127.0.0.1:8080 cho trình duyệt trên máy 1 (Tailscale chạy trong máy ảo nên trình duyệt không đi được 100.x).
# Chỉ báo (cần người): máy tắt, mạng đi vòng, etcd mất đa số, CSDL thiếu máy chính.
# ============================================================
#   bash scripts/swarm/45-san-sang-demo.sh m3   # thêm: đưa mọi bản chính CSDL về máy 3 trước (để demo tắt máy 3)
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
PASS=0; FAIL=0; WARN=0
if [ -n "${1:-}" ]; then
  say "0. Đưa bản chính mọi CSDL về máy ${1#m} (để demo tắt máy đó)"
  bash "$(dirname "$0")/47-dua-chinh-ve-may.sh" "$1" 2>&1 | sed -n '/Cân bằng/,/Sau/p' | grep -vE '^== (Cân bằng|Sau)' | sed 's/^/   /'
  # Bản sao vừa đổi dòng thời gian có thể đứng lại: đợi, nếu vẫn không streaming thì dựng lại từ máy chính
  sleep 30
  for node in $(ctool status | grep -oE '[a-z]+-pg-[123]:sao[^ ]*/(stopped|start failed|starting)' | cut -d: -f1); do
    note "bản sao $node chưa chạy lại sau khi đổi máy chính: dựng lại"; ctool reinit "$node" | sed 's/^/   /'
  done
  for i in $(seq 1 30); do [ "$(ctool status | grep -oE 'sao[^ ]*/streaming' | wc -l)" -ge 8 ] && break; sleep 10; done
fi
warn() { printf '   \033[33mCHÚ Ý\033[0m %s\n' "$*"; WARN=$((WARN+1)); }

say "1. Ba máy"
r=$(ready_machines); n=$(echo $r | wc -w)
[ "$n" -ge 3 ] && ok "3/3 máy sẵn sàng ($r)" || bad "chỉ $n/3 máy sẵn sàng ($r): bật máy còn thiếu, mở Ubuntu"

say "2. Mạng giữa các máy"
net_check && ok "mọi máy nối thẳng hoặc qua trạm riêng, dưới ${NET_MAX_MS:-150} ms" || bad "có máy đi vòng hoặc quá chậm (xem dòng trên; docs/16b)"

say "3. Service đủ bản (tự ép xếp lại nếu kẹt)"
stuck=0
for s in $(docker service ls --format '{{.Name}} {{.Replicas}}' | awk '{split($2,a,"/"); if (a[1]+0 < a[2]+0) print $1}'); do
  m=$(docker service inspect "$s" --format '{{range .Spec.TaskTemplate.Placement.Constraints}}{{.}} {{end}}' | grep -oE 'm[123]' | head -1)
  if [ -z "$m" ] || echo "$r" | grep -qw "$m"; then docker service update -d -q --force "$s" >/dev/null 2>&1 && stuck=$((stuck+1)); fi
done
[ "$stuck" -gt 0 ] && { note "đã ép xếp lại $stuck service, chờ 60 giây"; sleep 60; }
miss=$(docker service ls --format '{{.Name}} {{.Replicas}}' | awk '{split($2,a,"/"); if (a[1]+0 < a[2]+0) print $1}' | grep -v content-worker)
[ -z "$miss" ] && ok "mọi service đủ bản" || warn "còn thiếu bản: $(echo $miss | tr '\n' ' ')"

say "4. Bộ đồng thuận etcd"
c=$(docker ps -q -f name=dms_etcd-1 | head -1)
h=$(docker exec "$c" etcdctl --endpoints=http://127.0.0.1:2379 --command-timeout=10s endpoint health --cluster 2>&1 | grep -c "is healthy")
[ "$h" -ge 3 ] && ok "etcd 3/3 khỏe" || { [ "$h" -ge 2 ] && warn "etcd $h/3 khỏe: còn đa số nhưng tắt thêm máy sẽ mất đa số" || bad "etcd $h/3: mất đa số, CSDL không chuyển máy chính được"; }

say "5. CSDL: mỗi cụm có một máy chính và bản sao đồng bộ"
st=$(ctool status)
echo "$st" | sed 's/^/   /'
for sc in central hr acc sales; do
  line=$(echo "$st" | grep "^$sc ")
  nchinh=$(echo "$line" | grep -o "CHÍNH" | wc -l); nsao=$(echo "$line" | grep -oE "sao[^ ]*/streaming" | wc -l)
  if [ "$nchinh" = 1 ] && [ "$nsao" -ge 2 ]; then ok "$sc: 1 máy chính, $nsao bản sao streaming"
  elif [ "$nchinh" = 1 ] && [ "$nsao" -ge 1 ]; then warn "$sc: 1 máy chính, chỉ $nsao bản sao streaming"
  else bad "$sc: $nchinh máy chính, $nsao bản sao streaming"; fi
done

say "6. Kho tệp"
[ "$(probe http://objstore:9000/minio/health/cluster)" = 200 ] && ok "kho tệp đọc và ghi được" || bad "kho tệp chưa sẵn sàng (cần ít nhất 2/3 máy MinIO)"

say "7. Cổng vào và đăng nhập"
if ! curl -s -m 5 -o /dev/null http://127.0.0.1:8080/health; then
  if docker service inspect dms_ui-local >/dev/null 2>&1; then docker service update -d -q --force dms_ui-local >/dev/null
  else docker service create -d -q --name dms_ui-local --mode global --network host --restart-condition any alpine/socat:1.8.0.0 \
    tcp-listen:8080,bind=127.0.0.1,fork,reuseaddr tcp:127.0.0.1:8000 >/dev/null; fi
  note "đã mở lại cổng 127.0.0.1:8080 trên mọi máy"; sleep 15
fi
mgr=$(docker node ls --format '{{.ManagerStatus}}' | grep -cE 'Leader|Reachable')
[ "$mgr" -ge 3 ] && ok "3 máy điều khiển cụm: tắt máy nào cụm vẫn tự xếp lại" || warn "chỉ $mgr máy điều khiển cụm: tắt máy điều khiển thì cụm không xếp lại được container"
[ "$(curl -s -m 5 -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/health)" = 200 ] && ok "giao diện: http://127.0.0.1:8080 (trình duyệt trên máy 1)" || bad "cổng 8080 không trả lời"
lg=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:8000/api/dept/acc/auth/login -H 'content-type: application/json' \
  -d "{\"username\":\"admin\",\"password\":\"$DEMO_ADMIN_PASSWORD\"}")
[ "$lg" = 201 ] || [ "$lg" = 200 ] && ok "đăng nhập Ban Giám đốc được" || bad "đăng nhập Ban Giám đốc trả HTTP $lg"

say "Kết luận"
if [ "$FAIL" -eq 0 ]; then
  printf '   \033[1;32mSẴN SÀNG DEMO\033[0m (%s đạt, %s chú ý)\n' "$PASS" "$WARN"
else
  printf '   \033[1;31mCHƯA SẴN SÀNG\033[0m: %s mục không đạt, xem các dòng KHÔNG ĐẠT ở trên\n' "$FAIL"
fi
[ "$FAIL" -eq 0 ]
