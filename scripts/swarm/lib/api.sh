#!/usr/bin/env bash
# Hàm gọi API nghiệp vụ qua cổng 8000 (như người dùng thật). Nạp sau lib/common.sh.
B=${GW:-http://127.0.0.1:8000}
J() { python3 -I -c "import json,sys
d=json.load(sys.stdin)
for k in sys.argv[1].split('.'):
    d = d[int(k)] if isinstance(d, list) else (d or {}).get(k)
print('' if d is None else d)" "$1" 2>/dev/null; }
# tok <phòng> <tài khoản> <mật khẩu>
tok() { curl -s -m 20 -X POST "$B/api/dept/$1/auth/login" -H 'content-type: application/json' \
  -d "{\"username\":\"$2\",\"password\":\"$3\"}" | python3 -I -c "import json,sys; d=json.load(sys.stdin); print(d.get('access_token') or d.get('accessToken') or '')" 2>/dev/null; }
# docs <phòng> <token>: JSON danh sách tài liệu của phòng (người có quyền thấy)
docs() { curl -s -m 20 -H "Authorization: Bearer $2" "$B/api/dept/$1/documents?limit=200"; }
# docid_by_title <phòng> <token> <tiêu đề>: đọc lần lượt từng trang 200 dòng (phòng có nhiều tài liệu thì tài liệu cũ
# nằm ở trang sau; đã gặp: chứng từ thử còn sót đẩy tài liệu mẫu ra khỏi trang đầu)
docid_by_title() { local pg id
  for pg in $(seq 1 20); do
    id=$(curl -s -m 20 -H "Authorization: Bearer $2" "$B/api/dept/$1/documents?limit=200&page=$pg" | python3 -I -c "import json,sys
d=json.load(sys.stdin); rows=d.get('data', d) if isinstance(d, dict) else d
if not rows: print('HET'); sys.exit()
print(next((str(r.get('docId') or r.get('doc_id')) for r in rows if r.get('title')==sys.argv[1] and r.get('status')!='DELETED'), ''))" "$3" 2>/dev/null)
    [ "$id" = HET ] && break; [ -n "$id" ] && { echo "$id"; return; }
  done; }
# upload <phòng> <token> <tiêu đề> <mô tả> <phạm vi> <tệp> <kiểu> -> in "mã_HTTP docId"
upload() { local o; o=$(mktemp)
  local c; c=$(curl -s -m 120 -o "$o" -w '%{http_code}' -X POST "$B/api/dept/$1/documents" -H "Authorization: Bearer $2" \
    -H "Idempotency-Key: $(cat /proc/sys/kernel/random/uuid)" -F "title=$3" -F "description=$4" -F "accessLevel=$5" -F "file=@$6;type=$7")
  echo "$c $(J docId < "$o")"; rm -f "$o"; }
# search <token> <từ khóa>: JSON kết quả tìm kiếm hợp nhất
search() { curl -s -m 30 -G -H "Authorization: Bearer $1" "$B/api/search" --data-urlencode "q=$2" --data-urlencode "limit=50"; }
# co_tieu_de <token> <từ khóa> <tiêu đề>: thành công nếu tiêu đề có trong DANH SÁCH KẾT QUẢ. Không dò chuỗi trên cả
# phản hồi: phản hồi lặp lại từ khóa (trường "keyword"), nên tìm đúng tên tài liệu thì kiểu dò đó luôn "thấy".
co_tieu_de() { search "$1" "$2" | python3 -I -c "import json,sys
d=json.load(sys.stdin); sys.exit(0 if any(r.get('title')==sys.argv[1] for r in d.get('data',[])) else 1)" "$3" 2>/dev/null; }
