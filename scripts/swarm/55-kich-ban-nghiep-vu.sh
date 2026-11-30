#!/usr/bin/env bash
# ============================================================
# KỊCH BẢN NGHIỆP VỤ cho các bài toán gốc (chạy trên máy 1, cần đủ 3 máy hoặc ít nhất 2):
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh tai-nang        # P1: cao điểm cuối tháng, nhiều nhân viên Kế toán cùng tải chứng từ nặng
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh phong-sap       # P2: máy chủ phòng Kinh doanh sập, phòng khác vẫn làm việc
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh trung-tam-sap   # P5: đồng bộ phòng -> trung tâm; trung tâm sập rồi đồng bộ bù
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh doc-dong-thoi   # B1: nhiều nhân viên 3 phòng cùng tìm, xem, mở tài liệu
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh co-gian         # B2: đông thì thêm bản backend, thưa thì bớt (cần 48 cai)
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh mo-phong        # B3: mở phòng Marketing trong lúc phòng khác làm việc
#   bash scripts/swarm/55-kich-ban-nghiep-vu.sh thu-hoi         # B4: cấp CHỈ XEM, nâng XEM VÀ TẢI, thu hồi có hiệu lực ngay
# Mỗi cảnh dùng đúng tài khoản và đúng quyền của vai trò (AGENTS.md mục 3), in ĐẠT / KHÔNG ĐẠT kèm số đo, và luôn
# khôi phục thành phần đã tắt (kể cả khi Ctrl+C). Dữ liệu thử do cảnh tạo ra được dọn ở cuối.
# Chạy 46-du-lieu-mau.sh trước (tài liệu mẫu đúng vai trò).
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/api.sh"
SWARM_DIR=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0; DOWN=(); CLEAN=()
restore() { local s; for s in "${DOWN[@]:-}"; do [ -n "$s" ] && docker service scale -d "$s=1" >/dev/null 2>&1; done; DOWN=()
  docker service rm dms-tai-nang dms-doc dms-co-gian-tai >/dev/null 2>&1; docker rm -f dms-hop-thu >/dev/null 2>&1; }
trap 'restore; exit' INT TERM
trap 'restore' EXIT
stop() { local s; for s in "$@"; do DOWN+=("$s"); docker service scale -d "$s=0" >/dev/null 2>&1; done; note "đã tắt: $* (lúc $(date +%T))"; }
start() { local s; for s in "$@"; do docker service scale -d "$s=1" >/dev/null 2>&1; done; DOWN=(); note "đã bật lại: $* (lúc $(date +%T))"; }
ms() { echo $(( $(date +%s%N) / 1000000 )); }
pct() { sort -n | awk -v p="$1" '{a[NR]=$1} END{if(!NR){print "-";exit} i=int(NR*p/100); if(i<1)i=1; print a[i]}'; }

login_all() {
  HRS=$(tok hr hr_staff "$DEMO_STAFF_PASSWORD"); HRM=$(tok hr hr_manager "$DEMO_MANAGER_PASSWORD")
  ACS=$(tok acc acc_staff "$DEMO_STAFF_PASSWORD"); ACM=$(tok acc acc_manager "$DEMO_MANAGER_PASSWORD")
  SAS=$(tok sales sales_staff "$DEMO_STAFF_PASSWORD"); EXH=$(tok hr admin "$DEMO_ADMIN_PASSWORD")
  local v; for v in HRS HRM ACS ACM SAS EXH; do [ -n "${!v}" ] || { bad "không đăng nhập được ($v): chạy 45-san-sang-demo.sh trước"; exit 1; }; done
}
# Thăm dò công việc của một nhân viên HR: xem danh sách tài liệu của phòng và tìm kiếm, ghi "thời_gian_ms mã" mỗi giây
hr_probe() { local out=$1 secs=$2 end=$(( $(date +%s)+$2 )); : > "$out"
  while [ "$(date +%s)" -lt "$end" ]; do
    local t0=$(ms); local c=$(curl -s -m 15 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $HRS" "$B/api/dept/hr/documents?limit=20")
    echo "$(( $(ms)-t0 )) $c" >> "$out"
    t0=$(ms); c=$(curl -s -m 15 -o /dev/null -w '%{http_code}' -G -H "Authorization: Bearer $HRS" "$B/api/search" --data-urlencode "q=ho so")
    echo "$(( $(ms)-t0 )) $c" >> "$out"; sleep 1
  done; }

# ---------------------------------------------------------------- P1
ca_tai_nang() {
  # Mặc định vừa với đường mạng Internet gia đình giữa 3 máy (đo được khoảng 1,6 MB/s tổng khi dồn 4 MB x 60 tệp).
  # Trong LAN có thể tăng: NHAN_VIEN=30 TEP_MOI_NGUOI=2 CO_TEP_MB=4
  local N=${NHAN_VIEN:-30} K=${TEP_MOI_NGUOI:-1} MB=${CO_TEP_MB:-2}
  say "P1. Cao điểm cuối tháng: $N nhân viên Kế toán cùng tải chứng từ ${MB} MB (mỗi người $K tệp, phạm vi Nội bộ phòng ban)"
  note "Mỗi nhân viên là một container riêng (địa chỉ riêng, như $N người ở $N máy). Cùng lúc một nhân viên HR làm việc bình thường."
  login_all
  local base=$(mktemp) during=$(mktemp)
  note "đo công việc của nhân viên HR khi hệ thống bình thường (20 giây)"; hr_probe "$base" 20
  nhom_chay dms-tai-nang "$N" '
      G=http://tasks.gateway:80   # thẳng tới bản gateway: giữ địa chỉ riêng của từng người (xem lib/canh-mo-rong.sh)
      T=$(curl -s -m 30 -X POST $G/api/dept/acc/auth/login -H "content-type: application/json" -d "{\"username\":\"acc_staff\",\"password\":\"$P\"}" | sed -n "s/.*\"access_\{0,1\}[tT]oken\":\"\([^\"]*\)\".*/\1/p")
      [ -n "$T" ] || { echo "LOGIN_FAIL"; exit 0; }
      head -c $((MB*1000000)) /dev/urandom > /tmp/f.pdf
      # Như người dùng thật trên giao diện: mỗi tệp một khóa chống ghi trùng (Idempotency-Key); gặp lỗi tạm thời
      # (429 giới hạn tốc độ, 502/503/504) thì chờ rồi bấm tải lại VỚI CÙNG KHÓA, hệ thống không tạo bản trùng.
      i=0; while [ $i -lt $K ]; do i=$((i+1)); a=0; KEY="tai-nang-$(hostname)-$i-$$"
        s0=$(date +%s); while :; do a=$((a+1))
          r=$(curl -s -m 180 -o /dev/null -w "%{http_code} %{time_total}" -X POST $G/api/dept/acc/documents -H "Authorization: Bearer $T" \
              -H "Idempotency-Key: $KEY" \
              -F "title=Chung tu cuoi thang tai cao diem $(hostname)-$i" -F "description=Chung tu noi bo phong Ke toan" -F accessLevel=DEPARTMENT \
              -F "file=@/tmp/f.pdf;type=application/pdf")
          rc=$?; set -- $r; [ $rc -ne 0 ] && set -- "ERR$rc" "$2"
          # Như giao diện: gặp 503 (máy chủ đang nhận nhiều tệp), 429, 502, 504 thì chờ rồi gửi lại với cùng khóa
          case "$1" in 429|502|503|504|ERR*) if [ $a -lt 30 ]; then echo "RETRY $1 $2"; sleep 3; continue; fi;; esac
          echo "UP $1 $2 $a $(( $(date +%s) - s0 )) $(hostname)-$i"; break
        done
      done' -e P="$DEMO_STAFF_PASSWORD" -e K="$K" -e MB="$MB"
  local t0=$(date +%s)
  note "đã cho $N nhân viên Kế toán bắt đầu tải (lúc $(date +%T)); đo công việc của nhân viên HR trong lúc đó"
  hr_probe "$during" 15
  while [ "$(ls "$HOP_THU_DIR" 2>/dev/null | wc -l)" -lt "$N" ] && [ $(( $(date +%s)-t0 )) -lt 600 ]; do
    hr_probe "$during.more" 5; cat "$during.more" >> "$during"
  done
  docker service rm dms-tai-nang >/dev/null 2>&1   # đủ kết quả: dừng job ngay (xem nhom_cho)
  local dur=$(( $(date +%s)-t0 ))
  local L=$(mktemp); nhom_nhat_ky > "$L"; hop_thu_dong
  cp "$L" /tmp/tai-nang-$(date +%H%M%S).log
  [ "$(grep -c '^END' "$L")" -ge "$N" ] || bad "chỉ nhận được kết quả của $(grep -c '^END' "$L")/$N nhân viên"
  grep -E '^UP [^2]' "$L" | awk '{print "   lỗi: HTTP "$2" sau "$3" s (lần thử "$4")"}' | sort | uniq -c | head -5
  local tot ok5 e5 e4 retr p50 p95
  tot=$(grep -c '^UP ' "$L"); ok5=$(grep -cE '^UP 20[01] ' "$L"); e5=$(grep -cE '^UP 5[0-9][0-9] ' "$L"); e4=$(grep -E '^UP 4' "$L" | grep -vc '^UP 429 ' )
  retr=$(awk '$1=="UP" && $4>1{n++} END{print n+0}' "$L")
  grep '^RETRY ' "$L" | awk '{print "   lỗi tạm thời rồi bấm tải lại: HTTP "$2}' | sort | uniq -c | head -5
  # Thời gian mỗi tệp: từ lần bấm đầu tiên đến khi xong (gồm cả lúc chờ tải lại), như người dùng cảm nhận
  p50=$(awk '$1=="UP"&&$2~/^20/{print $5*1000}' "$L" | pct 50); p95=$(awk '$1=="UP"&&$2~/^20/{print $5*1000}' "$L" | pct 95)
  echo "   Kế toán: $ok5/$((N*K)) tệp tải thành công trong ${dur}s; mỗi tệp từ lần bấm đầu đến khi xong p50=${p50%.*} ms, p95=${p95%.*} ms; $retr tệp phải tải lại ($(grep -c '^RETRY 503' "$L") lần máy chủ báo đang nhận nhiều tệp); lỗi 5xx cuối cùng: $e5"
  [ "$ok5" -eq $((N*K)) ] && ok "mọi chứng từ của Kế toán đều tải thành công" || bad "chỉ $ok5/$((N*K)) chứng từ tải thành công (đăng nhập lỗi: $(grep -c LOGIN_FAIL "$L"))"
  [ "$e5" -eq 0 ] && ok "không có lỗi máy chủ (5xx) khi dồn tải: hệ thống không đơ" || bad "$e5 lỗi máy chủ khi dồn tải"
  local b50 b95 d50 d95 derr
  b50=$(awk '{print $1}' "$base" | pct 50); b95=$(awk '{print $1}' "$base" | pct 95)
  d50=$(awk '{print $1}' "$during" | pct 50); d95=$(awk '{print $1}' "$during" | pct 95); derr=$(awk '$2!="200"{n++} END{print n+0}' "$during")
  echo "   Nhân viên HR: bình thường p50=${b50} ms p95=${b95} ms | trong lúc Kế toán dồn tải p50=${d50} ms p95=${d95} ms, lỗi $derr/$(wc -l < "$during")"
  [ "$derr" -eq 0 ] && ok "nhân viên HR không gặp lỗi nào trong lúc phòng Kế toán dồn tải" || bad "nhân viên HR gặp $derr lỗi"
  # Ngưỡng trải nghiệm: 95% thao tác của nhân viên HR xong dưới 2 giây (người dùng vẫn thấy mượt)
  awk -v d="$d95" 'BEGIN{exit !(d <= 2000)}' && ok "nhân viên HR vẫn mượt: 95% thao tác dưới 2 giây (p95 ${b95} -> ${d95} ms, tăng $(awk -v d="$d95" -v b="$b95" 'BEGIN{printf "%.1f", d/(b>0?b:1)}') lần)" \
    || bad "nhân viên HR bị chậm: p95 ${b95} -> ${d95} ms (vượt 2 giây)"
  # Không tạo trùng: mỗi nhân viên (tiêu đề riêng) đúng MỘT chứng từ dù đã bấm tải lại nhiều lần với cùng khóa.
  # Chỉ xét những nhân viên có trong nhật ký lượt này; chứng từ cùng tiền tố còn sót từ lượt trước thì chỉ dọn.
  sleep 3
  local NG; NG=$(mktemp); awk '$1=="UP"{print "Chung tu cuoi thang tai cao diem "$6}' "$L" | sort -u > "$NG"
  local nguoi mot trung khong
  read -r nguoi mot trung khong < <(docs acc "$ACM" | python3 -I -c "import json,sys,collections
d=json.load(sys.stdin); rows=d.get('data', d) if isinstance(d, dict) else d
mine=set(l.strip() for l in open(sys.argv[1]) if l.strip())
c=collections.Counter(r.get('title') for r in rows if r.get('title') in mine and r.get('status')!='DELETED')
print(len(mine), sum(1 for t in mine if c[t]==1), sum(1 for t in mine if c[t]>1), sum(1 for t in mine if c[t]==0))" "$NG" 2>/dev/null)
  [ "${trung:-1}" -eq 0 ] && [ "${mot:-0}" -eq "$ok5" ] && ok "không chứng từ nào bị tạo trùng: $mot nhân viên tải thành công, mỗi người đúng 1 chứng từ dù có lần tải lại (khóa chống ghi trùng)" \
    || bad "kiểm trùng: $nguoi nhân viên, $mot người có đúng 1 chứng từ, $trung người có hơn 1, $khong người không có (tải thành công: $ok5)"
  rm -f "$NG"
  # Dọn mọi chứng từ thử còn lại (trưởng phòng Kế toán xóa mềm), lặp tới khi hết
  local n=0 id pass ids
  for pass in 1 2 3; do
    ids=$(docs acc "$ACM" | python3 -I -c "import json,sys
d=json.load(sys.stdin); rows=d.get('data', d) if isinstance(d, dict) else d
print(' '.join(str(r.get('docId') or r.get('doc_id')) for r in rows if str(r.get('title','')).startswith('Chung tu cuoi thang tai cao diem') and r.get('status')!='DELETED'))" 2>/dev/null)
    [ -z "$ids" ] && break
    for id in $ids; do curl -s -m 20 -o /dev/null -X DELETE "$B/api/dept/acc/documents/$id" -H "Authorization: Bearer $ACM"; n=$((n+1)); sleep 0.2; done
  done
  note "đã dọn $n chứng từ thử"; rm -f "$base" "$during" "$during.more" "$L"
}

# ---------------------------------------------------------------- P2
ca_phong_sap() {
  say "P2. Máy chủ phòng Kinh doanh (SALES) sập: phòng Nhân sự và Kế toán vẫn làm việc"
  need_spare || return 0
  login_all
  local HRDOC; HRDOC=$(docid_by_title hr "$HRM" "Hop dong lao dong 2026 - mau chuan")
  [ -n "$HRDOC" ] || { bad "thiếu tài liệu mẫu HR (chạy 46-du-lieu-mau.sh)"; return; }
  local SV="dms-sales_dept-sales-1 dms-sales_dept-sales-2 dms-sales_dept-sales-3"
  stop $SV; sleep 20
  local avail; avail=$(curl -s -m 10 "$B/api/registry/departments/public" | python3 -I -c "import json,sys; print({d['code']:d['available'] for d in json.load(sys.stdin)}.get('SALES'))")
  [ "$avail" = False ] && ok "Ban Giám đốc thấy phòng Kinh doanh ngừng phục vụ (Registry: SALES không sẵn sàng)" || bad "Registry vẫn báo SALES sẵn sàng ($avail)"
  read -r c id < <(upload hr "$HRS" "Ho so tao trong luc SALES su co" "Nhan vien HR van lam viec" DEPARTMENT <(echo x) text/plain); CLEAN+=("hr:$id")
  [ "$c" = 201 ] && ok "nhân viên HR vẫn tạo hồ sơ của phòng mình (HTTP 201)" || bad "nhân viên HR tạo hồ sơ trả $c"
  local RQ RQID AP
  RQ=$(curl -s -m 20 -X POST "$B/api/search/shares/requests" -H "Authorization: Bearer $ACS" -H 'content-type: application/json' \
    -d "{\"sourceDocId\":$HRDOC,\"targetDept\":\"HR\",\"requesterDept\":\"ACC\",\"requesterUsername\":\"acc_staff\",\"requestedDays\":1,\"requestedPermission\":\"VIEW\",\"reason\":\"Can hop dong lao dong de tinh luong\"}")
  RQID=$(echo "$RQ" | J request.request_id)
  [ -n "$RQID" ] && ok "nhân viên Kế toán vẫn gửi được yêu cầu xin quyền hồ sơ HR" || bad "gửi yêu cầu xin quyền lỗi: $(echo "$RQ" | head -c 120)"
  AP=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST "$B/api/search/shares/requests/$RQID/approve" -H "Authorization: Bearer $HRM" -H 'content-type: application/json' -d '{"permission":"VIEW"}')
  [ "$AP" = 201 ] && ok "trưởng phòng HR vẫn duyệt được (CHỈ XEM)" || bad "trưởng phòng HR duyệt trả $AP"
  local R; R=$(search "$ACS" "chinh sach ban hang")
  echo "$R" | grep -q '"Chinh sach ban hang toan cong ty"' && ok "tìm kiếm vẫn ra tài liệu Toàn doanh nghiệp của phòng Kinh doanh (từ chỉ mục trung tâm)" || bad "không tìm thấy tài liệu Toàn doanh nghiệp của SALES"
  echo "$R" | python3 -I -c "import json,sys; d=json.load(sys.stdin); s=[n for n in d.get('nodes',[]) if n.get('code')=='SALES']; print('FB' if s and s[0].get('status')=='FALLBACK' else 'X')" | grep -q FB \
    && ok "kết quả của SALES được gắn nhãn dữ liệu dự phòng (partial)" || bad "kết quả SALES không gắn nhãn dự phòng"
  co_tieu_de "$ACS" "bang gia san pham" "Bang gia san pham 2026" && bad "LỘ tài liệu nội bộ của SALES qua chỉ mục trung tâm" || ok "tài liệu nội bộ của SALES không bị lộ khi phòng đó sập"
  local sid t0 dc; sid=$(echo "$R" | J data.0.source_doc_id); t0=$(ms)
  dc=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $ACS" "$B/api/search/documents/SALES/$sid/download")
  [ "$dc" != 200 ] && [ $(( $(ms)-t0 )) -lt 15000 ] && ok "tải tệp của SALES báo lỗi rõ ràng sau $(( $(ms)-t0 )) ms (HTTP $dc), không treo" || bad "tải tệp SALES: HTTP $dc sau $(( $(ms)-t0 )) ms"
  start $SV
  local i; for i in $(seq 1 24); do sleep 5
    curl -s -m 10 "$B/api/registry/departments/public" | grep -q '"code":"SALES","name":"[^"]*","available":true' && break; done
  curl -s -m 10 "$B/api/registry/departments/public" | grep -q '"code":"SALES","name":"[^"]*","available":true' && ok "phòng Kinh doanh tự đăng ký lại, phục vụ trở lại sau $((i*5))s" || bad "SALES chưa sẵn sàng sau 120s"
  # Dọn: thu hồi chia sẻ vừa duyệt, xóa hồ sơ thử
  for sh in $(curl -s -m 20 "$B/api/dept/hr/shares" -H "Authorization: Bearer $HRM" | python3 -I -c "import json,sys; print(' '.join(str(x['share_id']) for x in json.load(sys.stdin) if str(x.get('source_doc_id'))=='$HRDOC'))" 2>/dev/null); do
    curl -s -m 20 -o /dev/null -X DELETE "$B/api/dept/hr/shares/$sh" -H "Authorization: Bearer $HRM"; done
  cleanup_docs
}

# ---------------------------------------------------------------- P5
ca_trung_tam_sap() {
  say "P5. Đồng bộ phòng ban -> trung tâm; trung tâm sập thì phòng vẫn làm việc, bật lại thì đồng bộ bù"
  need_spare || return 0
  login_all
  local tag; tag=$(date +%H%M%S)
  # 1. Đồng bộ bình thường: Ban Giám đốc ban hành thông báo Toàn doanh nghiệp
  read -r c id < <(upload hr "$EXH" "Thong bao khan $tag" "Ban Giam doc ban hanh toan cong ty" COMPANY <(echo "Thong bao khan $tag") text/plain); CLEAN+=("hr:$id")
  local t0=$(ms) i; for i in $(seq 1 60); do co_tieu_de "$ACS" "Thong bao khan $tag" "Thong bao khan $tag" && break; sleep 0.5; done
  co_tieu_de "$ACS" "Thong bao khan $tag" "Thong bao khan $tag" && ok "thông báo của Ban Giám đốc đến nhân viên Kế toán sau $(( $(ms)-t0 )) ms (phòng -> trung tâm qua CDC)" || bad "nhân viên Kế toán chưa thấy thông báo sau 30s"
  # 2. Trung tâm sập
  local SV="dms_central-pg-1 dms_central-pg-2 dms_central-pg-3"
  stop $SV; sleep 15
  local n=0 k
  for k in 1 2 3; do read -r c id < <(upload hr "$HRM" "Quyet dinh tuyen dung $tag-$k" "Tao trong luc trung tam su co" DEPARTMENT <(echo "Quyet dinh $tag $k") text/plain)
    CLEAN+=("hr:$id"); [ "$c" = 201 ] && n=$((n+1)); sleep 1; done
  [ "$n" = 3 ] && ok "trung tâm sập: phòng HR vẫn tạo được 3/3 hồ sơ (phòng tự trị)" || bad "trung tâm sập: HR chỉ tạo được $n/3 hồ sơ"
  c=$(curl -s -m 15 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $HRS" "$B/api/dept/hr/documents?limit=10")
  [ "$c" = 200 ] && ok "nhân viên HR vẫn xem danh sách hồ sơ của phòng" || bad "nhân viên HR xem danh sách trả $c"
  t0=$(ms); c=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST "$B/api/search/shares/requests" -H "Authorization: Bearer $ACS" -H 'content-type: application/json' \
    -d '{"sourceDocId":1,"targetDept":"HR","requesterDept":"ACC","requesterUsername":"acc_staff","requestedDays":1,"requestedPermission":"VIEW","reason":"thu"}')
  [ "$c" = 503 ] && [ $(( $(ms)-t0 )) -lt 15000 ] && ok "xin quyền liên phòng (cần trung tâm) báo tạm ngừng rõ ràng sau $(( $(ms)-t0 )) ms (HTTP 503, kèm thời gian thử lại), không treo" \
    || bad "xin quyền liên phòng khi trung tâm sập trả HTTP $c sau $(( $(ms)-t0 )) ms (mong đợi 503)"
  # 3. Trung tâm bật lại: đồng bộ bù
  start $SV
  for i in $(seq 1 40); do sleep 5; [ -n "$(ctool leader central)" ] && break; done
  note "CSDL trung tâm có máy chính trở lại: $(ctool leader central)"
  t0=$(ms); local got=0
  for i in $(seq 1 60); do got=0
    for k in 1 2 3; do search "$HRM" "Quyet dinh tuyen dung $tag-$k" | python3 -I -c "import json,sys; d=json.load(sys.stdin); print('Y' if any(r.get('central_doc_id') for r in d.get('data',[]) if r.get('title')==sys.argv[1]) else 'N')" "Quyet dinh tuyen dung $tag-$k" | grep -q Y && got=$((got+1)); done
    [ "$got" = 3 ] && break; sleep 3; done
  [ "$got" = 3 ] && ok "3/3 hồ sơ tạo trong lúc sập đã đồng bộ lên trung tâm sau $(( $(ms)-t0 )) ms, không mất sự kiện nào" || bad "chỉ $got/3 hồ sơ đồng bộ lên trung tâm"
  cleanup_docs
}

. "$SWARM_DIR/lib/canh-mo-rong.sh"   # các cảnh B1-B4

cleanup_docs() { local x d id
  for x in "${CLEAN[@]:-}"; do [ -n "$x" ] || continue; d=${x%%:*}; id=${x#*:}; [ -n "$id" ] || continue
    local t; t=$([ "$d" = hr ] && echo "$HRM" || echo "$ACM")
    curl -s -m 20 -o /dev/null -X DELETE "$B/api/dept/$d/documents/$id" -H "Authorization: Bearer $t"; sleep 0.5; done
  CLEAN=(); note "đã dọn dữ liệu thử của cảnh"; }

case "${1:-}" in
  tai-nang)      ca_tai_nang ;;
  phong-sap)     ca_phong_sap ;;
  trung-tam-sap) ca_trung_tam_sap ;;
  doc-dong-thoi) ca_doc_dong_thoi ;;
  co-gian)       ca_co_gian ;;
  mo-phong)      ca_mo_phong ;;
  thu-hoi)       ca_thu_hoi ;;
  tat-ca)        ca_tai_nang; ca_phong_sap; ca_trung_tam_sap; ca_doc_dong_thoi; ca_thu_hoi; ca_co_gian ;;
  *) echo "Cảnh: tai-nang | phong-sap | trung-tam-sap | doc-dong-thoi | co-gian | mo-phong | thu-hoi | tat-ca"; exit 0 ;;
esac
say "Tổng: $PASS đạt, $FAIL không đạt"
[ "$FAIL" -eq 0 ]
