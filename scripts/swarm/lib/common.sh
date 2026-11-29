#!/usr/bin/env bash
# Hàm dùng chung cho các script cụm 3 máy (chạy trên máy 1, manager). Nạp bằng:  . scripts/swarm/lib/common.sh
cd "$(dirname "${BASH_SOURCE[0]}")/../../.."
set -a; . <(sed 's/\r$//' .env); [ -f deploy/swarm/cluster.env ] && . deploy/swarm/cluster.env; set +a
REGISTRY=${REGISTRY:-127.0.0.1:5000}
TOOL_IMG="$REGISTRY/dms/patroni:16-4.0.6"
CURL_IMG=curlimages/curl:8.10.1
GW=${GW:-http://127.0.0.1:8000}

say()  { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }
ok()   { printf '   \033[32mĐẠT\033[0m %s\n' "$*"; PASS=$((${PASS:-0}+1)); }
bad()  { printf '   \033[31mKHÔNG ĐẠT\033[0m %s\n' "$*"; FAIL=$((${FAIL:-0}+1)); }
note() { printf '   %s\n' "$*"; }

# Mật khẩu CSDL của một phòng ngoài HR/ACC nằm trong departments/<mã>.env
dept_env() { local f="departments/$1.env"; [ -f "$f" ] && (set -a; . <(sed 's/\r$//' "$f"); echo "$DEPT_DB_USER $DEPT_DB_PASSWORD $DEPT_DB_NAME"); }

# Chạy scripts/swarm/lib/cluster_tool.py trong mạng dms-net. Mật khẩu đi qua biến môi trường của container, không qua dòng lệnh.
ctool() {
  local s=($(dept_env sales 2>/dev/null))
  PG_CENTRAL_USER=$POSTGRES_CENTRAL_USER PG_CENTRAL_PASSWORD=$POSTGRES_CENTRAL_PASSWORD PG_CENTRAL_DB=$POSTGRES_CENTRAL_DB \
  PG_HR_USER=$POSTGRES_HR_USER PG_HR_PASSWORD=$POSTGRES_HR_PASSWORD PG_HR_DB=$POSTGRES_HR_DB \
  PG_ACC_USER=$POSTGRES_ACC_USER PG_ACC_PASSWORD=$POSTGRES_ACC_PASSWORD PG_ACC_DB=$POSTGRES_ACC_DB \
  PG_SALES_USER=${s[0]:-} PG_SALES_PASSWORD=${s[1]:-} PG_SALES_DB=${s[2]:-} \
  docker run --rm -i --network dms-net -v "$PWD/scripts/swarm/lib:/dms-lib:ro" \
    -e PG_CENTRAL_USER -e PG_CENTRAL_PASSWORD -e PG_CENTRAL_DB -e PG_HR_USER -e PG_HR_PASSWORD -e PG_HR_DB \
    -e PG_ACC_USER -e PG_ACC_PASSWORD -e PG_ACC_DB -e PG_SALES_USER -e PG_SALES_PASSWORD -e PG_SALES_DB \
    -e DMS_SCOPES="${DMS_SCOPES:-central hr acc sales}" -e PREFERRED="${PREFERRED:-}" -e PATRONI_API_PASSWORD="${INTERNAL_SERVICE_TOKEN:-}" \
    --entrypoint python3 "$TOOL_IMG" /dms-lib/cluster_tool.py "$@"
}

# Mã HTTP của một URL bên trong mạng dms-net
probe() { docker run --rm --network dms-net $CURL_IMG -s -m 3 -o /dev/null -w '%{http_code}' "$1" 2>/dev/null || echo 000; }

# Máy (nhãn machine) đang Ready
ready_machines() { for n in $(docker node ls -q); do docker node inspect "$n" --format '{{.Status.State}} {{index .Spec.Labels "machine"}}'; done | awk '$1=="ready"{print $2}' | sort | tr '\n' ' '; }
# need_machines N: ca cần ít nhất N máy sẵn sàng và mạng giữa các máy đủ nhanh.
need_machines() {
  local want=${1:-3} r; r=$(ready_machines)
  if [ "$(echo $r | wc -w)" -lt "$want" ]; then
    echo "   Ca này cần ít nhất $want máy (đang sẵn sàng: ${r:-không máy nào}). Bật máy còn thiếu rồi chạy lại."; return 1
  fi
  [ "$(echo $r | wc -w)" -lt 3 ] && note "chạy với $(echo $r | wc -w)/3 máy ($r): mỗi hệ thống bỏ phiếu chỉ còn vừa đủ đa số"
  net_check || [ "${ALLOW_RELAY:-0}" = 1 ] || { echo "   Mạng giữa các máy đi vòng qua trạm công cộng hoặc quá chậm: số đo RTO sẽ sai. Dựng trạm riêng (docs/16b) hoặc ngồi chung LAN (ALLOW_RELAY=1 để vẫn chạy)."; return 1; }
}
need_three() { need_machines 3; }
# Ca chịu được khi đang thiếu một máy (còn bản dự phòng ở máy khác). MAY_TOI_THIEU=2 để chạy khi mới có 2 máy.
need_spare() { need_machines "${MAY_TOI_THIEU:-3}"; }

# Mạng giữa các máy: Tailscale nối thẳng (LAN hoặc UDP xuyên NAT), qua trạm chuyển tiếp riêng của nhóm
# (peer relay, docs/16b) hay đi vòng qua trạm công cộng DERP (hàng trăm ms, vài chục KB/s: CSDL đồng bộ, etcd và
# Kafka đều chậm theo). Trả 1 nếu có cặp máy đi vòng DERP hoặc chậm hơn NET_MAX_MS (mặc định 150 ms).
net_check() {
  command -v tailscale >/dev/null || return 0
  local bad=0 ip line ms
  # Dòng đầu của tailscale status là chính máy này; các dòng sau là máy khác (bỏ máy đang offline)
  # Bỏ qua trạm chuyển tiếp (thiết bị có nhãn, cột chủ sở hữu là tagged-devices): chỉ đo giữa các máy của cụm
  for ip in $(tailscale status 2>/dev/null | awk 'NR>1 && $1 ~ /^100\./ && !/offline/ && !/tagged-devices/ {print $1}'); do
    line=$(timeout 10 tailscale ping -c 1 "$ip" 2>&1 | grep pong | tail -1)
    ms=$(echo "$line" | grep -o 'in [0-9.]*ms' | grep -o '[0-9]*' | head -1)
    case "$line" in
      *DERP*)       note "mạng tới $ip: đi vòng qua trạm công cộng ($line)"; bad=1;;
      *peer-relay*) if [ "${ms:-9999}" -le "${NET_MAX_MS:-150}" ]; then note "mạng tới $ip: qua trạm chuyển tiếp riêng, ${ms} ms"
                    else note "mạng tới $ip: qua trạm riêng nhưng chậm (${ms} ms > ${NET_MAX_MS:-150})"; bad=1; fi;;
      *pong*)       note "mạng tới $ip: nối thẳng, ${ms} ms";;
      *)            note "mạng tới $ip: không trả lời"; bad=1;;
    esac
  done
  return $bad
}

# Tắt / bật lại một service (mô phỏng tiến trình hoặc container chết; Swarm không tự đặt lại vì replicas=0)
svc_down() { docker service scale -d "$1=0" >/dev/null && note "đã tắt $1 lúc $(date +%T)"; }
svc_up()   { docker service scale -d "$1=1" >/dev/null && note "đã bật lại $1 lúc $(date +%T)"; }
running()  { docker service ls --filter "name=$1" --format '{{.Name}} {{.Replicas}}' | awk -v n="$1" '$1==n{split($2,a,"/"); print a[1]}'; }
