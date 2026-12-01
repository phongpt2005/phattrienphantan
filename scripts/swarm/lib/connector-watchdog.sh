#!/bin/sh
# Canh connector CDC (Debezium) của mọi phòng, chạy trong service connector-watchdog (image debezium có curl).
# Mỗi 10 giây, với từng connector outbox-<mã>:
#   1. Task FAILED -> khởi động lại.
#   2. Slot của phòng không có ai đọc (node báo slotActive=false) 3 lần liền (30 s) -> khởi động lại task
#      (socket cũ treo sau đứt mạng).
#   3. Đường đồng bộ KẸT, một trong các dấu hiệu:
#      - node báo slotBroken=true (đoạn WAL slot cần không còn);
#      - slot không ai đọc thêm 6 lần sau khi đã khởi động lại (tổng 90 s);
#      - phần tồn của slot >= 1 MB và không giảm suốt 6 lần đo (60 s) dù có người đọc.
#      Gặp ngày 2026-12-01 sau khi bản chính đổi máy (demo tắt máy 3): Debezium xin đoạn WAL của dòng thời gian cũ đã bị
#      xóa ("requested WAL segment ... has already been removed"), thử lại mãi, sự kiện của phòng không lên trung tâm.
#      Sửa: tạm dừng connector (nhả slot), gọi node POST /internal/cdc/repair (node chỉ bỏ slot khi không ai đọc; Patroni
#      tạo lại slot ở vị trí hiện tại), chạy lại connector, rồi /internal/resync để phát lại tài liệu của phòng (bù sự kiện
#      bị lỡ; bên nhận bỏ qua bản cũ hơn theo source_version). Báo nhầm thì chỉ tốn một lần phát lại, không mất dữ liệu.
# Cần INTERNAL_SERVICE_TOKEN (gọi điểm nội bộ của node). Không in token.

repair() { # $1 connector, $2 phòng, $3 worker, $4 lý do
  c=$1; d=$2; H=$3
  echo "$(date -u +%H:%M:%S) $c: đường đồng bộ kẹt ($4) -> tạm dừng, sửa slot, chạy lại, phát lại tài liệu"
  curl -s -m 5 -X PUT "http://$H:8083/connectors/$c/pause" > /dev/null
  i=0; while [ $i -lt 12 ]; do i=$((i+1)); sleep 5
    sa=$(curl -s -m 3 "http://dept-$d:3000/sync/status" | grep -o '"slotActive":[a-z]*' | cut -d: -f2)
    [ "$sa" = false ] && break; done
  echo "   sửa slot: $(curl -s -m 60 -X POST -H "x-service-token: $INTERNAL_SERVICE_TOKEN" "http://dept-$d:3000/internal/cdc/repair")"
  curl -s -m 5 -X PUT "http://$H:8083/connectors/$c/resume" > /dev/null
  curl -s -m 5 -X POST "http://$H:8083/connectors/$c/tasks/0/restart" > /dev/null
  sleep 20
  echo "   phát lại: $(curl -s -m 600 -X POST -H "x-service-token: $INTERNAL_SERVICE_TOKEN" "http://dept-$d:3000/internal/resync")"
  echo 0 > "/tmp/inactive_$c"; echo 0 > "/tmp/stuck_$c"; rm -f "/tmp/backlog_$c"
}

while true; do
  H=""; for w in debezium-1 debezium-2 debezium-3; do curl -s -m 3 -o /dev/null "http://$w:8083/" && { H=$w; break; }; done
  if [ -n "$H" ]; then
    for c in $(curl -s -m 5 "http://$H:8083/connectors" | tr -d '[]"' | tr ',' ' '); do
      d=${c#outbox-}
      st=$(curl -s -m 5 "http://$H:8083/connectors/$c/status")
      if echo "$st" | grep -q FAILED; then
        echo "$(date -u +%H:%M:%S) restart $c (task FAILED) qua $H"
        curl -s -m 5 -X POST "http://$H:8083/connectors/$c/restart?includeTasks=true&onlyFailed=true" > /dev/null
        continue
      fi
      echo "$st" | grep -q '"PAUSED"' && continue
      js=$(curl -s -m 5 "http://dept-$d:3000/sync/status")
      [ -n "$js" ] || continue
      sa=$(echo "$js" | grep -o '"slotActive":[a-z]*' | cut -d: -f2)
      sb=$(echo "$js" | grep -o '"slotBroken":[a-z]*' | cut -d: -f2)
      bl=$(echo "$js" | grep -o '"backlogBytes":[0-9]*' | cut -d: -f2)
      if [ "$sb" = true ]; then repair "$c" "$d" "$H" "slot trỏ vào WAL đã xóa"; continue; fi
      # Không ai đọc slot
      if [ "$sa" = false ]; then
        n=$(( $(cat "/tmp/inactive_$c" 2>/dev/null || echo 0) + 1 )); echo $n > "/tmp/inactive_$c"
        if [ $n -eq 3 ]; then
          echo "$(date -u +%H:%M:%S) restart task $c (slot không có ai đọc 30 s) qua $H"
          curl -s -m 5 -X POST "http://$H:8083/connectors/$c/tasks/0/restart" > /dev/null
        elif [ $n -ge 9 ]; then repair "$c" "$d" "$H" "slot vẫn không ai đọc sau khi khởi động lại"; fi
        continue
      fi
      echo 0 > "/tmp/inactive_$c"
      # Có người đọc nhưng phần tồn không giảm
      if [ -n "$bl" ] && [ "$bl" -ge 1048576 ]; then
        prev=$(cat "/tmp/backlog_$c" 2>/dev/null || echo 0)
        if [ "$bl" -ge "$prev" ] && [ "$prev" -gt 0 ]; then
          s=$(( $(cat "/tmp/stuck_$c" 2>/dev/null || echo 0) + 1 )); echo $s > "/tmp/stuck_$c"
          [ $s -ge 6 ] && { repair "$c" "$d" "$H" "phần tồn $bl byte không giảm 60 s"; continue; }
        else echo 0 > "/tmp/stuck_$c"; fi
        echo "$bl" > "/tmp/backlog_$c"
      else
        echo 0 > "/tmp/stuck_$c"; rm -f "/tmp/backlog_$c"
      fi
    done
  fi
  sleep 10
done
