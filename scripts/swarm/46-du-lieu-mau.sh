#!/usr/bin/env bash
# ============================================================
# TẠO DỮ LIỆU MẪU CHO BUỔI DEMO (chạy một lần; chạy lại không tạo trùng: bỏ qua tài liệu đã có cùng tiêu đề).
#   bash scripts/swarm/46-du-lieu-mau.sh
# Mỗi phòng vài tài liệu: một số CÔNG KHAI (phòng khác thấy tiêu đề, dùng cho tìm kiếm liên phòng và xin quyền),
# một số NỘI BỘ PHÒNG (phòng khác không thấy). Một tệp PDF chứa cụm "dieu khoan thanh toan" để demo tìm trong nội dung.
# Tài khoản demo lấy mật khẩu từ .env (DEMO_*_PASSWORD).
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
B=${GW:-http://127.0.0.1:8000}
PASS=0; FAIL=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
login() { curl -s -m 20 -X POST "$B/api/dept/$1/auth/login" -H 'content-type: application/json' -d "{\"username\":\"$2\",\"password\":\"$3\"}" \
  | grep -o '"access_token":"[^"]*"\|"accessToken":"[^"]*"' | head -1 | cut -d'"' -f4; }
has() { curl -s -m 20 -H "Authorization: Bearer $2" "$B/api/dept/$1/documents?limit=200" | grep -qF "\"$3\""; }
up() { # phòng token tiêu-đề mô-tả phạm-vi tệp kiểu
  if has "$1" "$2" "$3"; then note "đã có: [$1] $3"; return; fi
  code=$(curl -s -m 60 -o "$T/r.json" -w '%{http_code}' -X POST "$B/api/dept/$1/documents" -H "Authorization: Bearer $2" \
    -H "Idempotency-Key: mau-$1-$(echo "$3" | md5sum | cut -c1-12)" \
    -F "title=$3" -F "description=$4" -F "accessLevel=$5" -F "file=@$6;type=$7")
  case "$code" in 200|201) ok "[$1] $3 ($5)";; *) bad "[$1] $3: HTTP $code $(head -c 150 "$T/r.json")";; esac
}
txt() { printf '%s\n' "$2" > "$T/$1"; echo "$T/$1"; }

HR=$(login hr hr_manager "$DEMO_MANAGER_PASSWORD"); ACC=$(login acc acc_manager "$DEMO_MANAGER_PASSWORD"); SALES=$(login sales sales_staff "$DEMO_STAFF_PASSWORD")
[ -n "$HR" ] && [ -n "$ACC" ] && [ -n "$SALES" ] || { echo "Không đăng nhập được một trong các tài khoản demo (kiểm tra 45-san-sang-demo.sh)"; exit 1; }
PDF=infrastructure/scripts/fixtures/sample.pdf

say "Phòng Nhân sự (HR)"
up hr "$HR" "Hop dong lao dong mau 2026" "Mau hop dong lao dong ap dung toan cong ty" PUBLIC "$(txt hr1.txt 'Hop dong lao dong mau: thoi han, tien luong, bao hiem, dieu khoan cham dut.')" text/plain
up hr "$HR" "Dieu khoan thanh toan nha cung cap" "Tep PDF: cum tu chi nam trong noi dung tep" PUBLIC "$PDF" application/pdf
up hr "$HR" "Quy che luong thuong noi bo" "Chi phong Nhan su xem" DEPARTMENT "$(txt hr2.txt 'Quy che luong thuong: bac luong, thuong quy, thuong cuoi nam.')" text/plain

say "Phòng Kế toán (ACC)"
up acc "$ACC" "Hop dong dich vu kiem toan" "Hop dong voi don vi kiem toan doc lap" PUBLIC "$(txt acc1.txt 'Hop dong dich vu kiem toan bao cao tai chinh nam 2026.')" text/plain
up acc "$ACC" "Bao cao tai chinh quy 3" "So lieu noi bo phong Ke toan" DEPARTMENT "$(txt acc2.txt 'Bao cao tai chinh quy 3: doanh thu, chi phi, loi nhuan.')" text/plain

say "Phòng Kinh doanh (SALES)"
up sales "$SALES" "Hop dong mua ban khach hang lon" "Hop dong khung voi khach hang chien luoc" PUBLIC "$(txt s1.txt 'Hop dong mua ban: gia, giao hang, bao hanh, thanh toan.')" text/plain
up sales "$SALES" "Bang gia san pham 2026" "Chi phong Kinh doanh xem" DEPARTMENT "$(txt s2.txt 'Bang gia san pham ap dung tu thang 1 nam 2026.')" text/plain

say "Kiểm tra tìm kiếm liên phòng"
sleep 10
cnt=$(curl -s -m 30 -H "Authorization: Bearer $HR" "$B/api/search?q=hop%20dong" | grep -o '"title":"[^"]*' | sort -u | wc -l)
[ "$cnt" -ge 3 ] && ok "tìm 'hop dong' từ HR ra $cnt tài liệu (nhiều phòng)" || note "tìm 'hop dong' ra $cnt tài liệu (chỉ mục có thể cần thêm vài giây)"
say "Tổng: $PASS tạo mới, $FAIL lỗi"
[ "$FAIL" -eq 0 ]
