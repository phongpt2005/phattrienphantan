#!/usr/bin/env bash
# ============================================================
# DỮ LIỆU MẪU ĐÚNG NGHIỆP VỤ cho buổi demo (chạy lại không tạo trùng).
#   bash scripts/swarm/46-du-lieu-mau.sh
# Quy tắc (AGENTS.md mục 3):
#   - Nhân viên và trưởng phòng chỉ tạo tài liệu phạm vi NỘI BỘ PHÒNG BAN của phòng mình.
#   - Chỉ Ban Giám đốc tạo tài liệu TOÀN DOANH NGHIỆP (mọi phòng tìm và xem được).
#   - Phòng khác muốn xem tài liệu nội bộ: xin quyền, trưởng phòng sở hữu duyệt (CHỈ XEM hoặc ĐƯỢC TẢI VỀ).
# Gỡ (xóa mềm) các tài liệu mẫu phiên bản cũ đã tạo sai phạm vi (trưởng phòng đặt Toàn doanh nghiệp).
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/api.sh"
PASS=0; FAIL=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
txt() { printf '%s\n' "$2" > "$T/$1"; echo "$T/$1"; }
put() { # phòng token tiêu-đề mô-tả phạm-vi tệp kiểu
  if [ -n "$(docid_by_title "$1" "$2" "$3")" ]; then note "đã có: [$1] $3"; return; fi
  sleep 1; read -r code id < <(upload "$@")
  case "$code" in 200|201) ok "[$1] $3 ($5, mã $id)";; *) bad "[$1] $3: HTTP $code";; esac
}
gone() { # phòng token tiêu-đề: xóa mềm tài liệu mẫu cũ sai phạm vi
  local id; id=$(docid_by_title "$1" "$2" "$3"); [ -z "$id" ] && return
  local c; c=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X DELETE "$B/api/dept/$1/documents/$id" -H "Authorization: Bearer $2")
  note "gỡ tài liệu mẫu cũ sai phạm vi: [$1] $3 (HTTP $c)"
}

say "Đăng nhập theo vai trò"
HRS=$(tok hr hr_staff "$DEMO_STAFF_PASSWORD"); HRM=$(tok hr hr_manager "$DEMO_MANAGER_PASSWORD")
ACS=$(tok acc acc_staff "$DEMO_STAFF_PASSWORD"); ACM=$(tok acc acc_manager "$DEMO_MANAGER_PASSWORD")
SAS=$(tok sales sales_staff "$DEMO_STAFF_PASSWORD")
EXH=$(tok hr admin "$DEMO_ADMIN_PASSWORD"); EXS=$(tok sales admin "$DEMO_ADMIN_PASSWORD")
for v in HRS HRM ACS ACM SAS EXH EXS; do [ -n "${!v}" ] || { echo "Không đăng nhập được ($v). Chạy 45-san-sang-demo.sh trước."; exit 1; }; done
ok "đăng nhập đủ: nhân viên và trưởng phòng HR, ACC; nhân viên SALES; Ban Giám đốc"

say "Gỡ dữ liệu mẫu phiên bản cũ (đặt sai phạm vi Toàn doanh nghiệp bằng tài khoản trưởng phòng)"
gone hr "$HRM" "Hop dong lao dong mau 2026"; gone hr "$HRM" "Dieu khoan thanh toan nha cung cap"
gone acc "$ACM" "Hop dong dich vu kiem toan"
# Tài liệu SALES cũ do nhân viên tạo sai phạm vi: nhân viên không có quyền xóa nên Ban Giám đốc gỡ (chỉ khi còn ở Toàn doanh nghiệp)
if docs sales "$SAS" | python3 -I -c "
import json,sys
d=json.load(sys.stdin); rows=d.get('data', d) if isinstance(d, dict) else d
sys.exit(0 if any(r.get('title')=='Hop dong mua ban khach hang lon' and (r.get('accessLevel') or r.get('access_level'))=='PUBLIC' for r in rows) else 1)"; then
  gone sales "$EXS" "Hop dong mua ban khach hang lon"
fi

PDF=infrastructure/scripts/fixtures/sample.pdf
say "Phòng Nhân sự (nội bộ phòng)"
put hr "$HRS" "Ho so nhan vien Nguyen Van A" "Ho so ca nhan, chi phong Nhan su" DEPARTMENT "$(txt h1.txt 'Ho so nhan vien: thong tin ca nhan, qua trinh cong tac.')" text/plain
put hr "$HRM" "Hop dong lao dong 2026 - mau chuan" "Phong Ke toan can de tinh luong: xin quyen de xem" DEPARTMENT "$(txt h2.txt 'Hop dong lao dong: thoi han, tien luong, bao hiem, dieu khoan cham dut.')" text/plain
put hr "$HRM" "Dieu khoan thanh toan luong thuong" "Tep PDF: cum tu nam trong noi dung tep" DEPARTMENT "$PDF" application/pdf
say "Phòng Kế toán (nội bộ phòng)"
put acc "$ACS" "Chung tu thanh toan thang 11" "Chung tu noi bo phong Ke toan" DEPARTMENT "$(txt a1.txt 'Chung tu thanh toan thang 11: hoa don, uy nhiem chi.')" text/plain
put acc "$ACM" "Bao cao tai chinh quy 3" "So lieu noi bo phong Ke toan" DEPARTMENT "$(txt a2.txt 'Bao cao tai chinh quy 3: doanh thu, chi phi, loi nhuan.')" text/plain
say "Phòng Kinh doanh (nội bộ phòng)"
put sales "$SAS" "Hop dong mua ban khach hang lon" "Hop dong khung voi khach hang chien luoc" DEPARTMENT "$(txt s1.txt 'Hop dong mua ban: gia, giao hang, bao hanh, thanh toan.')" text/plain
put sales "$SAS" "Bang gia san pham 2026" "Chi phong Kinh doanh" DEPARTMENT "$(txt s2.txt 'Bang gia san pham ap dung tu thang 1 nam 2026.')" text/plain
say "Ban Giám đốc (Toàn doanh nghiệp: mọi phòng tìm và xem được)"
put hr "$EXH" "Thong bao quy che lam viec 2026" "Ban Giam doc ban hanh cho toan cong ty" COMPANY "$(txt e1.txt 'Quy che lam viec 2026: gio lam viec, nghi phep, quy trinh duyet.')" text/plain
put sales "$EXS" "Chinh sach ban hang toan cong ty" "Ban Giam doc ban hanh, luu tai phong Kinh doanh" COMPANY "$(txt e2.txt 'Chinh sach ban hang: chiet khau, cong no, hop dong mau.')" text/plain

say "Kiểm quy tắc phạm vi theo vai trò (phải bị từ chối)"
c=$(curl -s -m 30 -o /dev/null -w '%{http_code}' -X POST "$B/api/dept/hr/documents" -H "Authorization: Bearer $HRM" -F "title=Thu pham vi sai" -F "accessLevel=COMPANY" -F "file=@$(txt x.txt x);type=text/plain")
[ "$c" = 403 ] && ok "trưởng phòng đặt phạm vi Toàn doanh nghiệp: bị từ chối (403)" || bad "trưởng phòng đặt Toàn doanh nghiệp trả $c (mong đợi 403)"
sleep 1
c=$(curl -s -m 30 -o /dev/null -w '%{http_code}' -X POST "$B/api/dept/hr/documents" -H "Authorization: Bearer $HRS" -F "title=Thu pham vi sai" -F "accessLevel=CONFIDENTIAL" -F "file=@$T/x.txt;type=text/plain")
[ "$c" = 403 ] && ok "nhân viên đặt phạm vi Mật: bị từ chối (403)" || bad "nhân viên đặt Mật trả $c (mong đợi 403)"

say "Kiểm hiển thị theo nghiệp vụ (đợi đồng bộ lên trung tâm vài giây)"
sleep 8
R=$(search "$ACS" "hop dong")
echo "$R" | grep -q '"Hop dong lao dong 2026 - mau chuan"' && bad "nhân viên Kế toán thấy hợp đồng NỘI BỘ của HR khi chưa được duyệt" || ok "nhân viên Kế toán KHÔNG thấy hợp đồng nội bộ của HR (phải xin quyền)"
R=$(search "$ACS" "quy che lam viec")
echo "$R" | grep -q '"Thong bao quy che lam viec 2026"' && ok "nhân viên Kế toán thấy thông báo Toàn doanh nghiệp của Ban Giám đốc" || bad "nhân viên Kế toán chưa thấy thông báo Toàn doanh nghiệp"
say "Tổng: $PASS đạt, $FAIL không đạt"
[ "$FAIL" -eq 0 ]
