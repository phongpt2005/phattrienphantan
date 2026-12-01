#!/usr/bin/env bash
# ============================================================
# DEMO SỰ CỐ trên cụm 3 máy: mỗi ca gây một sự cố thật, đo hệ thống tự xử lý, rồi khôi phục.
# Mở song song tab "Theo dõi chuyển đổi" (Ban Giám Đốc) và Grafana "DMS - Chuyển đổi" để xem quá trình.
#   bash scripts/swarm/50-demo-su-co.sh             # danh sách ca
#   bash scripts/swarm/50-demo-su-co.sh csdl-trung-tam
#   bash scripts/swarm/50-demo-su-co.sh tat-ca      # chạy mọi ca tự động lần lượt (khoảng 20 phút)
# Mỗi ca kết thúc bằng ĐẠT / KHÔNG ĐẠT kèm số đo. Mọi service bị tắt luôn được bật lại, kể cả khi ca lỗi (trap).
# Kịch bản, ý nghĩa và cách đọc kết quả: docs/17-kich-ban-demo-su-co.md
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
PASS=0; FAIL=0; DOWN=()
restore_all() { local s; for s in "${DOWN[@]:-}"; do [ -n "$s" ] && docker service scale -d "$s=1" >/dev/null 2>&1; done; DOWN=(); }
trap 'restore_all; docker rm -f dms-demo-writer >/dev/null 2>&1; exit' INT TERM
trap 'restore_all; docker rm -f dms-demo-writer >/dev/null 2>&1' EXIT
kill_svc() { DOWN+=("$1"); svc_down "$1"; }
revive()   { svc_up "$1"; local a=(); local s; for s in "${DOWN[@]}"; do [ "$s" != "$1" ] && a+=("$s"); done; DOWN=("${a[@]:-}"); }

RTO_MAX=${RTO_MAX:-30}

# ---------------------------------------------------------------- tiện ích đo
# Thăm dò HTTP từ máy 1 qua cổng 8000 (như người dùng thật), $2 lần/giây trong $3 giây, ghi mã vào tệp $4
http_loop() { local url=$1 hz=$2 secs=$3 out=$4 end=$(( $(date +%s)+$3 ))
  : > "$out"; while [ "$(date +%s)" -lt "$end" ]; do
    echo "$(date +%s) $(curl -s -m 3 -o /dev/null -w '%{http_code}' "$url" || echo 000)" >> "$out"; sleep "$(awk "BEGIN{print 1/$hz}")"
  done; }
http_report() { # tệp -> "tổng lỗi thời_gian_gián_đoạn"
  awk '{n++} $2!="200"{e++; if(!f)f=$1; l=$1} END{printf "%d %d %d\n", n, e+0, (f?l-f+1:0)}' "$1"; }

writer_start() { docker rm -f dms-demo-writer >/dev/null 2>&1
  local s=($(dept_env sales 2>/dev/null))
  PG_CENTRAL_USER=$POSTGRES_CENTRAL_USER PG_CENTRAL_PASSWORD=$POSTGRES_CENTRAL_PASSWORD PG_CENTRAL_DB=$POSTGRES_CENTRAL_DB \
  PG_HR_USER=$POSTGRES_HR_USER PG_HR_PASSWORD=$POSTGRES_HR_PASSWORD PG_HR_DB=$POSTGRES_HR_DB \
  PG_ACC_USER=$POSTGRES_ACC_USER PG_ACC_PASSWORD=$POSTGRES_ACC_PASSWORD PG_ACC_DB=$POSTGRES_ACC_DB \
  PG_SALES_USER=${s[0]:-} PG_SALES_PASSWORD=${s[1]:-} PG_SALES_DB=${s[2]:-} \
  docker run -d --name dms-demo-writer --network dms-net -v "$PWD/scripts/swarm/lib:/dms-lib:ro" \
    -e PG_CENTRAL_USER -e PG_CENTRAL_PASSWORD -e PG_CENTRAL_DB -e PG_HR_USER -e PG_HR_PASSWORD -e PG_HR_DB \
    -e PG_ACC_USER -e PG_ACC_PASSWORD -e PG_ACC_DB -e PG_SALES_USER -e PG_SALES_PASSWORD -e PG_SALES_DB \
    --entrypoint python3 "$TOOL_IMG" /dms-lib/cluster_tool.py writer --scope "$1" --seconds "$2" >/dev/null
  note "đang ghi liên tục vào CSDL $1 (${2}s), mỗi lần ghi là một giao dịch đã commit"; }
# In mỗi 2 giây số lần ghi đã được xác nhận và số lần lỗi, để người xem thấy lúc ghi bị gián đoạn rồi chạy lại
writer_ticker() { local t0 a e pa=0 L; t0=$(date +%s)
  while docker inspect -f '{{.State.Running}}' dms-demo-writer 2>/dev/null | grep -q true; do
    sleep 2; L=$(docker logs dms-demo-writer 2>&1); a=$(echo "$L" | grep -c '^ack'); e=$(echo "$L" | grep -c '^err')
    printf '   giây %3d: đã ghi xong %3d lần (+%d), lỗi %d%s\n' $(( $(date +%s)-t0 )) "$a" $(( a-pa )) "$e" "$([ $(( a-pa )) -eq 0 ] && echo '   <- đang chờ máy chính mới')"
    pa=$a; done; }
writer_wait() { docker wait dms-demo-writer >/dev/null 2>&1; docker logs dms-demo-writer 2>&1 | grep '^KẾT QUẢ' | tail -1; docker rm -f dms-demo-writer >/dev/null 2>&1; }
# Chờ tới khi tiến trình ghi đã có lỗi rồi ghi được trở lại (tối đa $1 giây)
writer_recovered() { local t0=$(date +%s); while [ $(( $(date +%s)-t0 )) -lt "$1" ]; do
  docker logs dms-demo-writer 2>&1 | awk '$1=="err"{e=NR} $1=="ack"&&e&&NR>e{ok=1} END{exit !ok}' && return 0; sleep 1; done; return 1; }
judge_writer() { # dòng KẾT QUẢ
  local r=$1 rto lost; echo "   $r"
  rto=$(echo "$r" | grep -o 'RTO=[0-9.]*' | cut -d= -f2); lost=$(echo "$r" | grep -o 'mất_dòng_đã_xác_nhận=[0-9]*' | cut -d= -f2)
  [ "$lost" = 0 ] && ok "RPO = 0: không mất dòng nào đã xác nhận ghi" || bad "RPO: mất ${lost:-?} dòng đã xác nhận"
  awk -v r="${rto:-999}" -v m=$RTO_MAX 'BEGIN{exit !(r<=m)}' && ok "RTO ${rto}s (<= ${RTO_MAX}s)" || bad "RTO ${rto:-?}s vượt ${RTO_MAX}s"; }

# ---------------------------------------------------------------- các ca
ca_csdl() { # $1 = scope (central | hr | acc | sales), $2 = tiền tố stack
  local scope=$1 stack=$2 L L2
  say "CSDL $scope: máy chính chết đột ngột -> tự bầu máy chính mới, không mất dữ liệu đã xác nhận"
  need_spare || return 0
  ctool status | grep "^$scope "
  L=$(ctool leader "$scope"); [ -n "$L" ] || { bad "cụm $scope không có máy chính lúc bắt đầu"; return; }
  writer_start "$scope" 75
  writer_ticker & local tick=$!
  sleep 10
  kill_svc "${stack}_$L"
  writer_recovered 60 && note "ghi lại được lúc $(date +%T)" || note "chưa ghi lại được sau 60 giây"
  L2=$(ctool leader "$scope"); [ -n "$L2" ] && [ "$L2" != "$L" ] && ok "máy chính mới: $L2 (cũ: $L)" || bad "không có máy chính mới (đang: '${L2}')"
  local r; r=$(writer_wait); kill $tick 2>/dev/null; wait $tick 2>/dev/null
  judge_writer "$r"
  revive "${stack}_$L"; note "chờ $L quay lại làm bản sao (pg_rewind nếu cần)..."
  local t0=$(date +%s); while [ $(( $(date +%s)-t0 )) -lt 120 ]; do ctool status | grep "^$scope " | grep -q "$L:sao[^ ]*/streaming" && break; sleep 3; done
  ctool status | grep "^$scope " | grep -q "$L:sao[^ ]*/streaming" && ok "$L quay lại làm bản sao, đang streaming (không có hai máy chính)" || bad "$L chưa quay lại làm bản sao sau 120 giây"
}

ca_etcd() {
  say "etcd: mất 1/3 nút (bộ đồng thuận của Patroni) -> còn đa số, máy chính CSDL không đổi, ghi không gián đoạn"
  need_three || { note "(mất thêm 1 nút etcd khi chỉ còn 2/3 thì mất đa số)"; return 0; }
  local L=$(ctool leader central)
  writer_start central 40; sleep 5
  kill_svc dms_etcd-1; sleep 25
  local L2=$(ctool leader central); [ "$L2" = "$L" ] && ok "máy chính trung tâm giữ nguyên ($L)" || bad "máy chính đổi $L -> $L2"
  local r=$(writer_wait); echo "   $r"; echo "$r" | grep -q ' lỗi=0 ' && ok "không lần ghi nào lỗi khi mất 1 nút etcd" || bad "có lần ghi lỗi"
  revive dms_etcd-1
}

redis_master() { docker run --rm --network dms-net redis:7-alpine redis-cli -h redis-sentinel-${1:-1} -p 26379 -a "$REDIS_PASSWORD" --no-auth-warning \
  SENTINEL get-master-addr-by-name dms-redis 2>/dev/null | head -1; }
ca_redis() {
  say "Redis: bản chính chết -> Sentinel (3 bản, cần 2 đồng ý) chọn bản chính mới; ứng dụng tự theo"
  need_spare || return 0
  local M M2 t0 s
  M=$(redis_master 1); [ -n "$M" ] || M=$(redis_master 2); note "bản chính hiện tại: $M"
  t0=$(date +%s); kill_svc "dms_$M"
  for i in $(seq 1 60); do for s in 1 2 3; do M2=$(redis_master $s); [ -n "$M2" ] && [ "$M2" != "$M" ] && break 2; done; sleep 1; done
  [ -n "$M2" ] && [ "$M2" != "$M" ] && ok "Sentinel chọn $M2 sau $(( $(date +%s)-t0 ))s (phát hiện sau 5s + bầu)" || bad "chưa có bản chính mới sau 60s"
  local c; c=$(curl -s -m 5 -o /dev/null -w '%{http_code}' "$GW/api/dept/hr/health"); [ "$c" = 200 ] && ok "hệ thống vẫn trả lời qua cổng 8000 (HTTP $c)" || bad "cổng 8000 trả $c"
  revive "dms_$M"; sleep 15
  local role; role=$(docker run --rm --network dms-net redis:7-alpine redis-cli -h "$M" -a "$REDIS_PASSWORD" --no-auth-warning ROLE 2>/dev/null | head -1)
  [ "$role" = slave ] && ok "$M quay lại làm bản sao của $M2 (không có hai bản chính)" || bad "$M quay lại với vai '$role'"
}

kafka() { docker run --rm -i --network dms-net --entrypoint "/opt/kafka/bin/$1" apache/kafka:3.7.0 --bootstrap-server kafka-1:9092,kafka-2:9092,kafka-3:9092 "${@:2}" 2>/dev/null; }
ca_kafka() {
  say "Kafka: mất 1/3 broker -> ghi acks=all vẫn được (min.insync.replicas=2), không mất tin, CDC vẫn chạy"
  need_three || { note "(mất thêm 1 broker khi chỉ còn 2/3 thì dưới min.insync.replicas=2, Kafka cố ý từ chối ghi)"; return 0; }
  kafka kafka-topics.sh --create --if-not-exists --topic dms-demo-ha --partitions 3 --replication-factor 3 --config min.insync.replicas=2 >/dev/null
  kill_svc dms_kafka-2; sleep 15
  local n=50; seq 1 $n | sed 's/^/demo-/' | kafka kafka-console-producer.sh --topic dms-demo-ha --producer-property acks=all --producer-property delivery.timeout.ms=30000 >/dev/null
  local got; got=$(kafka kafka-console-consumer.sh --topic dms-demo-ha --from-beginning --timeout-ms 20000 | grep -c '^demo-')
  [ "$got" -ge $n ] && ok "gửi $n tin với acks=all khi thiếu 1 broker, đọc lại đủ $got" || bad "chỉ đọc lại $got/$n tin"
  local st; st=$(docker run --rm --network dms-net $CURL_IMG -s -m 5 http://debezium-1:8083/connectors/outbox-hr/status | grep -o '"state":"[A-Z]*"' | sort | uniq -c | tr -s ' ')
  echo "$st" | grep -q FAILED && bad "connector outbox-hr có task FAILED: $st" || ok "connector CDC outbox-hr: $st"
  revive dms_kafka-2; sleep 20
  local urp; urp=$(kafka kafka-topics.sh --describe --under-replicated-partitions | grep -c Topic)
  [ "$urp" = 0 ] && ok "broker quay lại, không còn partition thiếu bản sao" || note "còn $urp partition đang chép bù (bình thường trong vài phút)"
  kafka kafka-topics.sh --delete --topic dms-demo-ha >/dev/null
}

ca_debezium() {
  say "Debezium: worker đang chạy connector chết -> connector chuyển sang worker khác, sự kiện không mất (offset ở Kafka)"
  need_spare || return 0
  local w w2 t0
  w=$(docker run --rm --network dms-net $CURL_IMG -s -m 5 http://debezium-1:8083/connectors/outbox-hr/status | grep -o '"worker_id":"[^"]*"' | head -1 | cut -d'"' -f4 | cut -d: -f1)
  [ -n "$w" ] || { bad "không đọc được connector outbox-hr"; return; }
  note "outbox-hr đang chạy trên $w"; t0=$(date +%s); kill_svc "dms_$w"
  for i in $(seq 1 90); do
    for h in debezium-1 debezium-2 debezium-3; do [ "$h" = "$w" ] && continue
      w2=$(docker run --rm --network dms-net $CURL_IMG -s -m 3 http://$h:8083/connectors/outbox-hr/status 2>/dev/null | grep -o '"worker_id":"[^"]*","state":"RUNNING"' | head -1 | cut -d'"' -f4 | cut -d: -f1)
      [ -n "$w2" ] && [ "$w2" != "$w" ] && break 2
    done; sleep 2; done
  [ -n "$w2" ] && [ "$w2" != "$w" ] && ok "outbox-hr chạy lại trên $w2 sau $(( $(date +%s)-t0 ))s" || bad "connector chưa chuyển worker sau 180s"
  revive "dms_$w"
}

ca_http() { # $1 tên, $2 service bị tắt, $3 URL thăm dò
  say "$1: một bản chết -> yêu cầu của người dùng vẫn được phục vụ bởi bản còn lại"
  need_spare || return 0
  # $2 là danh sách bản ứng viên: tắt bản đầu tiên đang chạy (bản ở máy đang tắt thì bỏ qua)
  local victim="" s; for s in $2; do [ "$(running "$s")" = 1 ] && { victim=$s; break; }; done
  [ -n "$victim" ] || { bad "không có bản nào trong '$2' đang chạy để tắt"; return; }
  local f=$(mktemp); http_loop "$3" 4 40 "$f" & local hp=$!
  sleep 8; kill_svc "$victim"; wait $hp
  read -r n e gap < <(http_report "$f"); rm -f "$f"
  [ "$e" -eq 0 ] && ok "$n yêu cầu, 0 lỗi" || { [ "$gap" -le 5 ] && ok "$n yêu cầu, $e lỗi trong ${gap}s (trước khi DNS bỏ bản chết)" || bad "$n yêu cầu, $e lỗi, gián đoạn ${gap}s"; }
  revive "$victim"
}

ca_minio() {
  say "Kho tệp MinIO: mất 1/3 máy (2/6 ổ) -> vẫn đọc và ghi được, tệp không hỏng (erasure code)"
  need_three || { note "(MinIO cần đủ 3 máy để khởi tạo; mất thêm 1 máy khi chỉ còn 2/3 thì dưới ngưỡng ghi)"; return 0; }
  local mc=(docker run --rm --network dms-net -e MC_HOST_c="http://$MINIO_CLUSTER_ROOT_USER:$MINIO_CLUSTER_ROOT_PASSWORD@objstore:9000" --entrypoint sh "$REGISTRY/dms/minio:1.0" -c)
  "${mc[@]}" 'mc mb --ignore-existing c/demo-ha >/dev/null; head -c 2000000 /dev/urandom > /tmp/a; sha256sum /tmp/a | cut -c1-64 > /tmp/h; mc cp -q /tmp/a c/demo-ha/truoc >/dev/null; cat /tmp/h' > /tmp/demo-minio-h
  kill_svc dms_minio-2; sleep 15
  local r; r=$("${mc[@]}" 'mc cat c/demo-ha/truoc | sha256sum | cut -c1-64; head -c 1000000 /dev/urandom > /tmp/b; mc cp -q /tmp/b c/demo-ha/trong-su-co >/dev/null && echo ghi-ok' 2>&1)
  [ "$(echo "$r" | head -1)" = "$(cat /tmp/demo-minio-h)" ] && ok "đọc tệp cũ đúng SHA-256 khi thiếu 1 máy" || bad "đọc tệp cũ sai hoặc lỗi"
  echo "$r" | grep -q ghi-ok && ok "ghi tệp mới khi thiếu 1 máy" || bad "không ghi được khi thiếu 1 máy"
  revive dms_minio-2; sleep 30
  "${mc[@]}" 'mc rm -r --force c/demo-ha >/dev/null; mc rb c/demo-ha >/dev/null' 2>/dev/null; rm -f /tmp/demo-minio-h
}

ca_may() {
  say "MÁY CHẾT (làm tay): tắt hẳn một máy hoặc rút mạng"
  cat <<'EOF'
   1. Mở tab "Theo dõi chuyển đổi". Chọn máy để tắt: máy 2 (đang giữ máy chính HR, ACC sau 40-rebalance.sh).
   2. Trên máy đó: tắt nguồn (hoặc  sudo tailscale down  để mô phỏng đứt mạng).
   3. Quan sát (khoảng 20-40 giây): máy chuyển "mất liên lạc"; máy chính HR, ACC chuyển sang máy khác; Redis/Kafka/etcd
      còn 2/3; kho tệp còn 4/6 ổ; mọi dịch vụ còn bản ở máy 1, 3 tiếp tục trả lời. Script này in trạng thái mỗi 5 giây.
   4. Bật lại máy (hoặc  sudo tailscale up). Các bản trên máy đó tự vào lại làm bản sao; chạy 40-rebalance.sh để đưa
      máy chính về chỗ cũ. Ctrl+C để dừng theo dõi.
EOF
  while true; do printf '\n%s  máy sẵn sàng: %s\n' "$(date +%T)" "$(ready_machines)"; ctool status; sleep 5; done
}

danh_sach() { cat <<'EOF'
Các ca (mặc định cần đủ 3 máy; MAY_TOI_THIEU=2 để chạy các ca chịu được khi đang thiếu một máy: csdl, redis, debezium, tim-kiem, node-phong):
  csdl-trung-tam   máy chính CSDL trung tâm chết          -> RTO, RPO = 0, máy cũ quay lại làm bản sao
  csdl-phong       máy chính CSDL phòng HR chết           -> như trên, cho CSDL riêng của phòng
  etcd             mất 1/3 nút etcd                        -> máy chính không đổi, ghi không gián đoạn
  redis            bản chính Redis chết                    -> Sentinel bầu lại, không có hai bản chính
  kafka            mất 1/3 broker                          -> acks=all vẫn ghi, không mất tin, CDC chạy
  debezium         worker Debezium chết                    -> connector chuyển worker khác
  tim-kiem         một bản dịch vụ tìm kiếm chết           -> người dùng không thấy lỗi
  node-phong       một bản node phòng HR chết              -> người dùng không thấy lỗi
  kho-tep          mất 1/3 máy MinIO                       -> đọc đúng SHA-256 và ghi tiếp được
  may              tắt hẳn một máy (làm tay, có theo dõi)  -> mọi thành phần chuyển sang 2 máy còn lại
  tat-ca           chạy lần lượt mọi ca tự động (trừ "may")
EOF
}

case "${1:-}" in
  csdl-trung-tam) ca_csdl central dms ;;
  csdl-phong)     ca_csdl "${2:-hr}" "dms-${2:-hr}" ;;
  etcd)           ca_etcd ;;
  redis)          ca_redis ;;
  kafka)          ca_kafka ;;
  debezium)       ca_debezium ;;
  tim-kiem)       ca_http "Tìm kiếm" "dms_search-3 dms_search-2 dms_search-1" "${SEARCH_PROBE:-$GW/api/registry/departments/public}" ;;
  node-phong)     ca_http "Node phòng HR" "dms-hr_dept-hr-3 dms-hr_dept-hr-2 dms-hr_dept-hr-1" "${DEPT_PROBE:-$GW/api/dept/hr/health}" ;;
  kho-tep)        ca_minio ;;
  may)            ca_may ;;
  tat-ca)
    need_spare || exit 1
    ca_csdl central dms; ca_csdl hr dms-hr; ca_etcd; ca_redis; ca_kafka; ca_debezium
    ca_http "Tìm kiếm" "dms_search-3 dms_search-2 dms_search-1" "${SEARCH_PROBE:-$GW/api/registry/departments/public}"
    ca_http "Node phòng HR" "dms-hr_dept-hr-3 dms-hr_dept-hr-2 dms-hr_dept-hr-1" "${DEPT_PROBE:-$GW/api/dept/hr/health}"
    ca_minio ;;
  *) danh_sach; exit 0 ;;
esac
say "Tổng: $PASS đạt, $FAIL không đạt"
[ "$FAIL" -eq 0 ]
