#!/usr/bin/env bash
# Các cảnh B1–B4 của 55-kich-ban-nghiep-vu.sh (nạp bởi script đó; dùng chung login_all, hr_probe, pct, ok/bad/note, CLEAN).
# Mỗi cảnh dùng đúng tài khoản và đúng quyền của vai trò (AGENTS.md mục 3).

# ---------------------------------------------------------------- công cụ cho cảnh có nhiều người dùng
# Chạy một nhóm "người dùng" (mỗi người một container, địa chỉ riêng) trong mạng nội bộ của cụm, gọi qua gateway như
# người dùng thật (gọi thẳng tasks.gateway: qua địa chỉ ảo gateway:80, Swarm đổi địa chỉ nguồn của mọi container trên
# một máy thành một địa chỉ chung, nên giới hạn tốc độ theo người của nginx sẽ áp cho cả nhóm). Mỗi container biết số thứ tự qua SLOT. Nhật ký thao tác dạng "OP <loại> <mã> <giây> ...".
# Kết quả gom qua "hộp thu" (container dms-hop-thu trên máy này, trong mạng dms-net): mỗi người dùng xong việc thì gửi
# nhật ký của mình lên đó. Không dùng "docker service logs": với job có container ở máy khác, lệnh này kéo nhật ký
# từ xa rất chậm và không tự kết thúc (đo ngày 2026-11-30: 120 giây mới về khoảng 60% số dòng).
HOP_THU_DIR=/tmp/dms-hop-thu
hop_thu_mo() {
  docker rm -f dms-hop-thu >/dev/null 2>&1; rm -rf "$HOP_THU_DIR"; mkdir -p "$HOP_THU_DIR"
  docker run -d --name dms-hop-thu --user 0 --network dms-net -v "$HOP_THU_DIR:/out" --entrypoint python3 "${REGISTRY:-127.0.0.1:5000}/dms/patroni:16-4.0.6-r2" -c '
import http.server, os, re
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("content-length", 0)); body = self.rfile.read(n)
        name = re.sub(r"[^A-Za-z0-9_.-]", "_", self.path.strip("/"))[:80] or "x"
        tmp = os.path.join("/out", "." + name); open(tmp, "wb").write(body); os.replace(tmp, os.path.join("/out", name))
        self.send_response(200); self.end_headers()
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("0.0.0.0", 8099), H).serve_forever()' >/dev/null; }
hop_thu_dong() { docker rm -f dms-hop-thu >/dev/null 2>&1; rm -rf "$HOP_THU_DIR"; }
nhom_chay() { # <tên job> <số người> <kịch bản sh> [tham số docker -e ...]
  local name=$1 n=$2 body=$3; shift 3
  docker service rm "$name" >/dev/null 2>&1
  hop_thu_mo
  local wrapped="( $body
) > /tmp/log 2>&1
echo END >> /tmp/log
i=0; while [ \$i -lt 10 ]; do i=\$((i+1)); curl -s -m 30 -o /dev/null --data-binary @/tmp/log http://dms-hop-thu:8099/\$SLOT-\$(hostname) && break; sleep 3; done
exit 0"
  docker service create -d -q --name "$name" --mode replicated-job --replicas "$n" --max-concurrent "$n" \
    --restart-condition none --network dms-net -e 'SLOT={{.Task.Slot}}' "$@" curlimages/curl:8.10.1 sh -c "$wrapped" >/dev/null; }
# Đủ kết quả thì XÓA job ngay: job của Swarm có thể khởi động thêm container thay cho container nó coi là hỏng, và
# container thêm đó vẫn tạo tải (đã gặp ngày 2026-11-30: P1 tạo thêm khoảng 100 chứng từ sau khi đủ 30 kết quả).
nhom_cho() { # <tên job> <số người> <giây tối đa>: chờ đủ nhật ký gửi về hộp thu, rồi xóa job
  local t0; t0=$(date +%s)
  while [ "$(ls "$HOP_THU_DIR" 2>/dev/null | wc -l)" -lt "$2" ]; do
    [ $(( $(date +%s)-t0 )) -gt "$3" ] && { note "chỉ $(ls "$HOP_THU_DIR" | wc -l)/$2 người gửi được kết quả về"; break; }; sleep 5; done
  docker service rm "$1" >/dev/null 2>&1; }
nhom_so_task() { docker service ps -q "$1" 2>/dev/null | wc -l; }   # số container job đã khởi động (kiểm có chạy thêm không)
nhom_nhat_ky() { cat "$HOP_THU_DIR"/* 2>/dev/null; }   # gộp nhật ký của cả nhóm
# Đoạn đăng nhập trong container: đặt T (token) của tài khoản $U ở phòng $D, mật khẩu $P
SH_LOGIN='G=http://tasks.gateway:80
T=$(curl -s -m 30 -X POST $G/api/dept/$D/auth/login -H "content-type: application/json" -d "{\"username\":\"$U\",\"password\":\"$P\"}" | sed -n "s/.*\"access_\{0,1\}[tT]oken\":\"\([^\"]*\)\".*/\1/p")
[ -n "$T" ] || { echo "LOGIN_FAIL $D"; exit 0; }
# kq <loại> "<mã> <giây>" <mã thoát curl> [thêm]: curl không nhận đủ (hết giờ, đứt giữa chừng) thì ghi mã ERR<n>, tính là lỗi
kq() { set -- "$1" $2 "$3" "$4"; c=$2; [ "$4" != 0 ] && c="ERR$4"; echo "OP $1 $c $3 $5"; }'
op_stats() { # <tệp nhật ký> <loại> -> "số_lượt thành_công lỗi_5xx p50_ms p95_ms"
  local t; t=$(mktemp)
  awk -v k="$2" '$1=="OP" && $2==k {print $4*1000}' "$1" > "$t"
  awk -v k="$2" '$1=="OP" && $2==k {n++; if($3~/^2/)o++; if($3~/^5/)e++} END{printf "%d %d %d ", n, o, e}' "$1"
  echo "$(pct 50 < "$t") $(pct 95 < "$t")"; rm -f "$t"; }
so_ban() { local t=0 n r; for n in 1 2 3; do r=$(docker service inspect "dms-$1_dept-$1-$n" --format '{{.Spec.Mode.Replicated.Replicas}}' 2>/dev/null); t=$((t+${r:-0})); done; echo $t; }
ban_theo_may() { local n out=""; for n in 1 2 3; do out="$out m$n:$(docker service inspect "dms-$1_dept-$1-$n" --format '{{.Spec.Mode.Replicated.Replicas}}' 2>/dev/null)"; done; echo "${out# }"; }
cac_task_phong_cu() { local s; for s in $(docker service ls --format '{{.Name}}' | grep -E '^dms-(hr|acc|sales)_(hr|acc|sales)-'); do
  docker service ps -q --filter desired-state=running "$s"; done | sort | md5sum; }

# Chờ cụm ổn định trước khi dồn tải: đủ máy (MAY_TOI_THIEU, mặc định 3), mạng nối thẳng, mọi CSDL có bản chính và mọi
# bản sao đang streaming (không còn chép bù hay dựng lại). Dồn tải lúc một máy vừa quay lại cụm làm nghẽn đường mạng
# giữa các nhà (đã gặp ngày 2026-11-30: etcd mất liên lạc, bản chính CSDL Kế toán tự hạ vai 4 phút).
cho_on_dinh() {
  need_spare || return 1
  local i st n m; m=$(ready_machines | wc -w)
  for i in $(seq 1 30); do
    st=$(ctool status 2>/dev/null)
    n=$(echo "$st" | grep -oE 'sao[^ ]*/streaming' | wc -l)
    if [ "$(echo "$st" | grep -c CHÍNH)" -ge 4 ] && [ "$n" -ge $(( 4 * (m - 1) )) ]; then
      note "cụm ổn định: $m máy, 4 CSDL có bản chính, $n bản sao đang đồng bộ"; return 0; fi
    [ "$i" = 1 ] && note "chờ cụm ổn định (bản sao còn đang chép bù: $n/$(( 4 * (m - 1) )))"; sleep 10
  done
  bad "cụm chưa ổn định sau 5 phút, không dồn tải:"; echo "$st" | sed 's/^/      /'; return 1; }

# ---------------------------------------------------------------- B1
ca_doc_dong_thoi() {
  local N=${NGUOI_DOC:-45} DUR=${THOI_GIAN_DOC:-60}
  say "B1. Đọc đồng thời lớn: $N nhân viên của 3 phòng cùng tìm, xem danh sách và mở tài liệu trong ${DUR}s"
  cho_on_dinh || return 0
  note "Đúng quyền: mỗi nhân viên chỉ mở tài liệu phòng mình; ai cũng tìm thấy thông báo Toàn doanh nghiệp; tài liệu nội bộ phòng khác không lộ."
  login_all
  local HRDOC ACDOC SADOC HRIN
  HRDOC=$(docid_by_title hr "$HRS" "Dieu khoan thanh toan luong thuong"); ACDOC=$(docid_by_title acc "$ACS" "Bao cao tai chinh quy 3")
  SADOC=$(docid_by_title sales "$SAS" "Bang gia san pham 2026"); HRIN=$(docid_by_title hr "$HRM" "Hop dong lao dong 2026 - mau chuan")
  [ -n "$HRDOC" ] && [ -n "$ACDOC" ] && [ -n "$SADOC" ] && [ -n "$HRIN" ] || { bad "thiếu tài liệu mẫu (chạy 46-du-lieu-mau.sh)"; return; }
  local before; before="HR $(so_ban hr), ACC $(so_ban acc), SALES $(so_ban sales)"
  nhom_chay dms-doc "$N" '
case $((SLOT % 3)) in 0) D=hr; DOC=$HRDOC;; 1) D=acc; DOC=$ACDOC;; *) D=sales; DOC=$SADOC;; esac; U=${D}_staff
'"$SH_LOGIN"'
end=$(( $(date +%s) + DUR ))
while [ $(date +%s) -lt $end ]; do
  r=$(curl -s -m 30 -o /tmp/s -w "%{http_code} %{time_total}" -G $G/api/search -H "Authorization: Bearer $T" --data-urlencode "q=quy che lam viec"); kq tim "$r" $? "$D $(grep -c "Thong bao quy che lam viec 2026" /tmp/s)"
  r=$(curl -s -m 30 -o /dev/null -w "%{http_code} %{time_total}" -H "Authorization: Bearer $T" "$G/api/dept/$D/documents?limit=20"); kq ds "$r" $? "$D"
  r=$(curl -s -m 60 -o /dev/null -w "%{http_code} %{time_total}" -H "Authorization: Bearer $T" "$G/api/dept/$D/documents/$DOC/download"); kq mo "$r" $? "$D"
  sleep 1
done' -e P="$DEMO_STAFF_PASSWORD" -e DUR="$DUR" -e HRDOC="$HRDOC" -e ACDOC="$ACDOC" -e SADOC="$SADOC"
  note "đã cho $N nhân viên bắt đầu (lúc $(date +%T)); trong lúc đó kiểm quy tắc quyền"
  sleep 15
  co_tieu_de "$ACS" "hop dong lao dong 2026" "Hop dong lao dong 2026 - mau chuan" && bad "LỘ: nhân viên Kế toán thấy hợp đồng nội bộ HR khi chưa được cấp" \
    || ok "đang tải cao: nhân viên Kế toán vẫn KHÔNG thấy hợp đồng nội bộ của HR (chưa được cấp quyền)"
  local dc; dc=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $ACS" "$B/api/search/documents/HR/$HRIN/download")
  [ "$dc" = 403 ] && ok "đang tải cao: nhân viên Kế toán tải thẳng hợp đồng nội bộ HR bị chặn (HTTP 403)" || bad "tải thẳng tài liệu nội bộ HR trả HTTP $dc (mong đợi 403)"
  nhom_cho dms-doc "$N" $((DUR+120))
  local L; L=$(mktemp); nhom_nhat_ky > "$L"; hop_thu_dong; cp "$L" "/tmp/doc-dong-thoi-$(date +%H%M%S).log"
  local ve lf; ve=$(grep -c '^END' "$L"); lf=$(grep -c LOGIN_FAIL "$L")
  [ "$ve" -ge "$N" ] || { bad "chỉ nhận được kết quả của $ve/$N nhân viên: không đủ số liệu để kết luận"; docker service rm dms-doc >/dev/null 2>&1; rm -f "$L"; return; }
  [ "$lf" -eq 0 ] && ok "$N/$N nhân viên đăng nhập được khi cả nhóm cùng vào" || bad "$lf nhân viên không đăng nhập được"
  local k n o e p50 p95 tot5=0 slow=""
  for k in "tim:tìm kiếm hợp nhất" "ds:xem danh sách tài liệu phòng mình" "mo:mở (tải) tài liệu phòng mình"; do
    read -r n o e p50 p95 < <(op_stats "$L" "${k%%:*}")
    echo "   ${k#*:}: $n lượt, thành công $o, lỗi 5xx $e, p50=${p50%.*} ms, p95=${p95%.*} ms"
    tot5=$((tot5+e)); awk -v d="${p95:-0}" 'BEGIN{exit !(d > 2000)}' && slow="$slow ${k#*:};"
  done
  local all ok2; all=$(grep -c '^OP ' "$L"); ok2=$(grep -cE '^OP [a-z]+ 2' "$L")
  echo "   tổng: $all thao tác đọc trong ${DUR}s (khoảng $(( all / DUR )) thao tác/giây)"
  [ "$tot5" -eq 0 ] && ok "không có lỗi máy chủ (5xx) nào khi $N người cùng đọc" || bad "$tot5 lỗi máy chủ khi dồn đọc"
  [ "$all" -gt 0 ] && [ "$ok2" -eq "$all" ] && ok "mọi thao tác đọc đều thành công ($ok2/$all)" || bad "$((all-ok2)) thao tác đọc không thành công (xem /tmp/doc-dong-thoi-*.log)"
  [ -z "$slow" ] && ok "95% thao tác mỗi loại xong dưới 2 giây" || bad "chậm quá 2 giây (p95):$slow"
  local miss; miss=$(awk '$1=="OP" && $2=="tim" && $3~/^2/ && $6=="0"' "$L" | wc -l)
  [ "$miss" -eq 0 ] && ok "mọi lượt tìm của cả 3 phòng đều thấy thông báo Toàn doanh nghiệp của Ban Giám đốc" || bad "$miss lượt tìm không thấy thông báo Toàn doanh nghiệp"
  note "số bản backend: trước $before | sau HR $(so_ban hr), ACC $(so_ban acc), SALES $(so_ban sales)"
  docker service rm dms-doc >/dev/null 2>&1; rm -f "$L"
}

# ---------------------------------------------------------------- B2
ca_co_gian() {
  local N=${NGUOI_CO_GIAN:-36} DUR=${THOI_GIAN_TAI:-150}
  say "B2. Tự co giãn backend: phòng Kế toán đông thì thêm bản, thưa thì bớt, luôn giữ tối thiểu 1 bản mỗi máy"
  cho_on_dinh || return 0
  systemctl is-active --quiet dms-co-gian.service || { bad "bộ tự co giãn chưa chạy: sudo bash scripts/swarm/48-co-gian-phong.sh cai"; return; }
  login_all
  local base; base=$(so_ban acc)
  note "phòng Kế toán đang có $base bản ($(ban_theo_may acc)); HR $(so_ban hr), SALES $(so_ban sales)"
  # Chứng từ mẫu nhỏ của phòng (46-du-lieu-mau.sh): cảnh này kiểm khả năng co giãn, không đo băng thông Internet giữa
  # các nhà (tệp lớn làm đầy đường mạng thì thêm bản backend cũng không nhanh hơn; P1 đo riêng phần đó)
  local BIG; BIG=$(docid_by_title acc "$ACS" "Bao cao tai chinh quy 3")
  [ -n "$BIG" ] || { bad "thiếu chứng từ mẫu của Kế toán (chạy 46-du-lieu-mau.sh)"; return; }
  note "cao điểm đối soát: $N nhân viên Kế toán cùng mở chứng từ và xem danh sách chứng từ nội bộ phòng trong ${DUR}s (nghỉ 1 giây giữa hai thao tác)"
  nhom_chay dms-co-gian-tai "$N" '
D=acc; U=acc_staff
'"$SH_LOGIN"'
end=$(( $(date +%s) + DUR ))
while [ $(date +%s) -lt $end ]; do
  r=$(curl -s -m 120 -o /dev/null -w "%{http_code} %{time_total}" -H "Authorization: Bearer $T" "$G/api/dept/acc/documents/$BIG/download"); kq mo "$r" $?
  r=$(curl -s -m 30 -o /dev/null -w "%{http_code} %{time_total}" -H "Authorization: Bearer $T" "$G/api/dept/acc/documents?limit=20"); kq ds "$r" $?
  sleep 1   # thời gian người dùng đọc màn hình giữa hai thao tác
done' -e P="$DEMO_STAFF_PASSWORD" -e DUR="$DUR" -e BIG="$BIG"
  local t0 hr maxb minb b last="" probe
  t0=$(date +%s); hr=$(mktemp); maxb=$base; minb=$base
  ( hr_probe "$hr" $((DUR+20)) ) & probe=$!
  while [ $(( $(date +%s)-t0 )) -lt $((DUR+20)) ]; do
    b=$(so_ban acc); [ "$b" -gt "$maxb" ] && maxb=$b; [ "$b" -lt "$minb" ] && minb=$b
    [ "$b" != "$last" ] && note "giây $(( $(date +%s)-t0 )): Kế toán $b bản ($(ban_theo_may acc))"; last=$b; sleep 5; done
  wait $probe 2>/dev/null
  nhom_cho dms-co-gian-tai "$N" 180
  local L; L=$(mktemp); nhom_nhat_ky > "$L"; hop_thu_dong; cp "$L" "/tmp/co-gian-$(date +%H%M%S).log"
  local ve; ve=$(grep -c '^END' "$L"); [ "$ve" -ge "$N" ] || bad "chỉ nhận được kết quả của $ve/$N nhân viên Kế toán"
  local n o e p50 p95; read -r n o e p50 p95 < <(op_stats "$L" mo)
  echo "   mở chứng từ: $n lượt, thành công $o, lỗi 5xx $e, p50=${p50%.*} ms, p95=${p95%.*} ms"
  local all ok2 e5; all=$(grep -c '^OP ' "$L"); ok2=$(grep -cE '^OP [a-z]+ 2' "$L"); e5=$(grep -cE '^OP [a-z]+ 5' "$L")
  [ "$maxb" -gt "$base" ] && ok "khi đông, bộ co giãn tự thêm bản: $base -> $maxb bản" || bad "không thêm bản nào trong lúc đông (xem: bash scripts/swarm/48-co-gian-phong.sh nhat-ky)"
  [ "$all" -gt 0 ] && [ "$e5" -eq 0 ] && ok "không có lỗi máy chủ (5xx) khi thêm và bớt bản trong lúc đang phục vụ" || bad "$e5 lỗi máy chủ trong lúc co giãn"
  [ "$all" -gt 0 ] && [ "$ok2" -eq "$all" ] && ok "mọi thao tác của nhân viên Kế toán đều trọn vẹn ($ok2/$all, tệp nhận đủ)" || bad "$((all-ok2))/$all thao tác không trọn vẹn (hết giờ hoặc đứt giữa chừng: $(grep -c '^OP [a-z]* ERR' "$L"))"
  local derr h95; derr=$(awk '$2!="200"{n++} END{print n+0}' "$hr"); h95=$(awk '{print $1}' "$hr" | pct 95)
  [ "$derr" -eq 0 ] && ok "nhân viên HR không gặp lỗi nào trong lúc Kế toán cao điểm" || bad "nhân viên HR gặp $derr lỗi"
  awk -v d="$h95" 'BEGIN{exit !(d <= 2000)}' && ok "nhân viên HR vẫn mượt: 95% thao tác dưới 2 giây (p95 $h95 ms)" || bad "nhân viên HR bị chậm: p95 $h95 ms (vượt 2 giây)"
  note "hết cao điểm (lúc $(date +%T)): chờ bộ co giãn bớt bản thừa (tối đa 5 phút)"
  local t1; t1=$(date +%s)
  while [ "$(so_ban acc)" -gt 3 ] && [ $(( $(date +%s)-t1 )) -lt 300 ]; do
    b=$(so_ban acc); [ "$b" -lt "$minb" ] && minb=$b
    [ "$b" != "$last" ] && note "sau $(( $(date +%s)-t1 ))s: Kế toán $b bản ($(ban_theo_may acc))"; last=$b; sleep 10; done
  b=$(so_ban acc); [ "$b" -lt "$minb" ] && minb=$b
  [ "$b" -le 3 ] && ok "khi thưa, bộ co giãn tự bớt bản thừa sau $(( $(date +%s)-t1 ))s: còn $b bản ($(ban_theo_may acc))" || bad "sau 5 phút vẫn còn $b bản"
  local m1 m2 m3; read -r m1 m2 m3 < <(for n in 1 2 3; do docker service inspect "dms-acc_dept-acc-$n" --format '{{.Spec.Mode.Replicated.Replicas}}'; done | xargs)
  [ "$minb" -ge 3 ] && [ "$m1" -ge 1 ] && [ "$m2" -ge 1 ] && [ "$m3" -ge 1 ] && ok "không lúc nào dưới 3 bản, mỗi máy luôn có ít nhất 1 bản" || bad "có lúc dưới mức tối thiểu (thấp nhất $minb bản; hiện m1:$m1 m2:$m2 m3:$m3)"
  note "nhật ký bộ co giãn:"; journalctl -u dms-co-gian.service --no-pager -o cat --since "@$t0" 2>/dev/null | grep -E 'ĐÔNG|THƯA|không máy' | sed 's/^/      /' | tail -12
  docker service rm dms-co-gian-tai >/dev/null 2>&1; rm -f "$L" "$hr"
  cleanup_docs
}

# ---------------------------------------------------------------- B3
ca_mo_phong() {
  local CODE=${MA_PHONG:-MKT} TEN=${TEN_PHONG:-Phòng Marketing} lc
  lc=$(echo "$CODE" | tr 'A-Z' 'a-z')
  say "B3. Mở rộng: mở $TEN ($CODE) trong lúc các phòng khác đang làm việc"
  cho_on_dinh || return 0
  login_all
  local co_san=0; docker service inspect "dms-${lc}_dept-${lc}-1" >/dev/null 2>&1 && { co_san=1; note "$CODE đã có trên cụm: chỉ kiểm lại, không triển khai lần nữa"; }
  local tasks0 hr probe t0; tasks0=$(cac_task_phong_cu); hr=$(mktemp)
  ( hr_probe "$hr" 100000 ) & probe=$!
  t0=$(date +%s)
  if [ "$co_san" = 0 ]; then
    SEED_DEMO_USERS=true bash "$SWARM_DIR/31-deploy-department.sh" "$CODE" "$TEN" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -E '^== |OK|CHƯA|[Ll]ỗi' | sed 's/^/   /'
  fi
  local i; for i in $(seq 1 36); do curl -s -m 10 "$B/api/registry/departments/public" | grep -q "\"code\":\"$CODE\",\"name\":\"[^\"]*\",\"available\":true" && break; sleep 5; done
  kill $probe 2>/dev/null; wait $probe 2>/dev/null
  curl -s -m 10 "$B/api/registry/departments/public" | grep -q "\"code\":\"$CODE\",\"name\":\"[^\"]*\",\"available\":true" \
    && ok "$TEN tự đăng ký vào Registry và sẵn sàng sau $(( $(date +%s)-t0 ))s, không sửa cấu hình phòng nào" || bad "$CODE chưa sẵn sàng sau $(( $(date +%s)-t0 ))s"
  local derr; derr=$(awk '$2!="200"{n++} END{print n+0}' "$hr")
  [ "$derr" -eq 0 ] && ok "nhân viên HR làm việc suốt lúc mở phòng mới: 0 lỗi trên $(wc -l < "$hr") thao tác (p95 $(awk '{print $1}' "$hr" | pct 95) ms)" || bad "nhân viên HR gặp $derr lỗi trong lúc mở phòng mới"
  [ "$tasks0" = "$(cac_task_phong_cu)" ] && ok "không CSDL nào của HR, Kế toán, Kinh doanh bị khởi động lại" || bad "có thành phần của phòng cũ bị khởi động lại trong lúc mở phòng mới"
  local MKM MKS EXM; MKM=$(tok "$lc" "${lc}_manager" "$DEMO_MANAGER_PASSWORD"); MKS=$(tok "$lc" "${lc}_staff" "$DEMO_STAFF_PASSWORD"); EXM=$(tok "$lc" admin "$DEMO_ADMIN_PASSWORD")
  [ -n "$MKM" ] && [ -n "$MKS" ] && [ -n "$EXM" ] && ok "đăng nhập được ở phòng mới: nhân viên, trưởng phòng, Ban Giám đốc" || { bad "không đăng nhập được ở $CODE"; rm -f "$hr"; return; }
  local tag c id MKDOC EXDOC; tag=$(date +%H%M%S)
  read -r c MKDOC < <(upload "$lc" "$MKM" "Ke hoach chien dich quy 1 $tag" "Noi bo phong Marketing" DEPARTMENT <(echo "Ke hoach chien dich $tag") text/plain)
  [ "$c" = 201 ] && ok "trưởng phòng $CODE tạo tài liệu nội bộ phòng (HTTP 201)" || bad "trưởng phòng $CODE tạo tài liệu trả $c"
  c=$(curl -s -m 30 -o /dev/null -w '%{http_code}' -X POST "$B/api/dept/$lc/documents" -H "Authorization: Bearer $MKS" -F "title=Thu pham vi sai" -F "accessLevel=COMPANY" -F "file=@/etc/hostname;type=text/plain")
  [ "$c" = 403 ] && ok "nhân viên $CODE đặt phạm vi Toàn doanh nghiệp bị từ chối (403): phòng mới theo đúng quy tắc vai trò" || bad "nhân viên $CODE đặt Toàn doanh nghiệp trả $c"
  read -r c EXDOC < <(upload "$lc" "$EXM" "Bo nhan dien thuong hieu $tag" "Ban Giam doc ban hanh toan cong ty" COMPANY <(echo "Bo nhan dien $tag") text/plain)
  local t1 j; t1=$(ms); for j in $(seq 1 60); do co_tieu_de "$ACS" "Bo nhan dien thuong hieu $tag" "Bo nhan dien thuong hieu $tag" && break; sleep 0.5; done
  co_tieu_de "$ACS" "Bo nhan dien thuong hieu $tag" "Bo nhan dien thuong hieu $tag" && ok "tìm kiếm hợp nhất tự có phòng mới: nhân viên Kế toán thấy tài liệu Toàn doanh nghiệp của $CODE sau $(( $(ms)-t1 )) ms" || bad "nhân viên Kế toán không thấy tài liệu Toàn doanh nghiệp của $CODE"
  co_tieu_de "$ACS" "Ke hoach chien dich quy 1 $tag" "Ke hoach chien dich quy 1 $tag" && bad "LỘ tài liệu nội bộ của $CODE" || ok "tài liệu nội bộ của $CODE không lộ sang phòng khác"
  for id in $MKDOC $EXDOC; do curl -s -m 20 -o /dev/null -X DELETE "$B/api/dept/$lc/documents/$id" -H "Authorization: Bearer $EXM"; done
  note "đã dọn tài liệu thử; $TEN giữ lại trên cụm"
  rm -f "$hr"
}

# ---------------------------------------------------------------- B4
ca_thu_hoi() {
  say "B4. Thu hồi quyền có hiệu lực ngay: Kế toán xin hợp đồng HR, trưởng phòng HR cấp rồi thu hồi"
  login_all
  local HRDOC; HRDOC=$(docid_by_title hr "$HRM" "Hop dong lao dong 2026 - mau chuan")
  [ -n "$HRDOC" ] || { bad "thiếu tài liệu mẫu HR (chạy 46-du-lieu-mau.sh)"; return; }
  dl() { curl -s -m 20 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $ACS" "$B/api/search/documents/HR/$HRDOC/download"; }
  thay() { search "$ACS" "hop dong lao dong 2026" | python3 -I -c "import json,sys; d=json.load(sys.stdin)
r=[x for x in d.get('data',[]) if x.get('title')=='Hop dong lao dong 2026 - mau chuan']; print((r[0].get('share_permission') or 'CO') if r else 'KHONG')" 2>/dev/null; }
  xin() { curl -s -m 20 -X POST "$B/api/search/shares/requests" -H "Authorization: Bearer $ACS" -H 'content-type: application/json' \
    -d "{\"sourceDocId\":$HRDOC,\"targetDept\":\"HR\",\"requesterDept\":\"ACC\",\"requesterUsername\":\"acc_staff\",\"requestedDays\":1,\"requestedPermission\":\"DOWNLOAD\",\"reason\":\"$1\"}" | J request.request_id; }
  duyet() { curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST "$B/api/search/shares/requests/$1/approve" -H "Authorization: Bearer $HRM" -H 'content-type: application/json' -d "{\"permission\":\"$2\"}"; }
  chia_se() { curl -s -m 20 "$B/api/dept/hr/shares" -H "Authorization: Bearer $HRM" | python3 -I -c "import json,sys; print(' '.join(str(x['share_id']) for x in json.load(sys.stdin) if str(x.get('source_doc_id'))=='$HRDOC' and x.get('shared_with_dept')=='ACC'))" 2>/dev/null; }
  thu_hoi_het() { local s; for s in $(chia_se); do curl -s -m 20 -o /dev/null -X DELETE "$B/api/dept/hr/shares/$s" -H "Authorization: Bearer $HRM"; done; }
  thu_hoi_het; sleep 1   # bắt đầu từ trạng thái chưa cấp
  [ "$(thay)" = KHONG ] && [ "$(dl)" = 403 ] && ok "chưa được cấp: nhân viên Kế toán không thấy và không tải được hợp đồng nội bộ HR (403)" || bad "chưa được cấp mà nhân viên Kế toán vẫn thấy hoặc tải được"
  local R p c sid
  R=$(xin "Can hop dong lao dong de tinh luong thang 12")
  [ -n "$R" ] && [ "$(duyet "$R" VIEW)" = 201 ] && ok "nhân viên Kế toán xin quyền tải; trưởng phòng HR chỉ cấp CHỈ XEM" || bad "xin hoặc duyệt quyền lỗi (yêu cầu '$R')"
  sleep 1
  p=$(thay); [ "$p" = VIEW ] && ok "nhân viên Kế toán thấy hợp đồng trong tìm kiếm với quyền CHỈ XEM" || bad "kết quả tìm kiếm: $p (mong đợi VIEW)"
  [ "$(dl)" = 403 ] && ok "CHỈ XEM - DLP: tải về bị chặn (403)" || bad "quyền CHỈ XEM mà vẫn tải được"
  sid=$(chia_se | awk '{print $1}')
  c=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X DELETE "$B/api/dept/hr/shares/${sid:-0}" -H "Authorization: Bearer $HRS")
  [ "$c" = 403 ] && ok "nhân viên HR không thu hồi được chia sẻ (403): chỉ trưởng phòng trở lên" || bad "nhân viên HR thu hồi chia sẻ trả $c"
  R=$(xin "Quyet toan thue cuoi nam can ban goc")
  [ -n "$R" ] && [ "$(duyet "$R" DOWNLOAD)" = 201 ] && ok "yêu cầu quyết toán: trưởng phòng HR nâng quyền lên XEM VÀ TẢI" || bad "nâng quyền lỗi (yêu cầu '$R')"
  sleep 1
  local f hdr want got; f=$(mktemp); hdr=$(mktemp)
  c=$(curl -s -m 20 -D "$hdr" -o "$f" -w '%{http_code}' -H "Authorization: Bearer $ACS" "$B/api/search/documents/HR/$HRDOC/download")
  want=$(grep -i '^x-checksum-sha256:' "$hdr" | awk '{print $2}' | tr -d '\r'); got=$(sha256sum "$f" | awk '{print $1}')
  [ "$c" = 200 ] && [ -n "$want" ] && [ "$want" = "$got" ] && ok "nhân viên Kế toán tải được, tệp khớp mã băm SHA-256 lưu lúc tải lên" || bad "tải sau khi cấp: HTTP $c, mã băm '${want:0:12}' / '${got:0:12}'"
  rm -f "$f" "$hdr"
  local t0 first i; t0=$(ms)
  thu_hoi_het
  first=$(dl)
  [ "$first" = 403 ] && ok "thu hồi có hiệu lực ngay: lần tải đầu tiên sau khi thu hồi đã bị chặn (403, $(( $(ms)-t0 )) ms tính từ lúc bấm)" || bad "lần tải ngay sau thu hồi trả $first"
  for i in $(seq 1 50); do [ "$(thay)" = KHONG ] && break; sleep 0.2; done
  [ "$(thay)" = KHONG ] && ok "tìm kiếm không còn hiện hợp đồng sau $(( $(ms)-t0 )) ms (bộ nhớ đệm tìm kiếm được xóa khi thu hồi)" || bad "tìm kiếm vẫn hiện hợp đồng sau 10 giây"
}
