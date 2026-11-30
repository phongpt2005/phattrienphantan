#!/usr/bin/env bash
# ============================================================
# Đưa máy chính của từng cụm CSDL về máy ưu tiên, sau khi một máy vừa quay lại cụm hoặc trước buổi demo.
#   bash scripts/swarm/40-rebalance.sh            # thực hiện
#   bash scripts/swarm/40-rebalance.sh --dry-run  # chỉ in sẽ làm gì
# Ưu tiên (đổi bằng biến PREFERRED): trung tâm và HR -> máy 1, ACC -> máy 2, SALES -> máy 3. Mỗi phòng ghi trên một máy,
# và một máy hỏng chỉ làm gián đoạn ghi của các cụm có máy chính trên máy đó.
# Dùng switchover của Patroni: máy chính cũ dừng nhận ghi, chờ bản được chọn theo kịp WAL rồi mới đổi vai,
# nên không mất dòng đã xác nhận. Bản được chọn phải đang streaming; nếu chưa, giữ nguyên và báo.
# Redis không chuyển: Sentinel chọn bản chính, mọi bản như nhau, ứng dụng đi theo Sentinel.
# ============================================================
set -uo pipefail
. "$(dirname "$0")/lib/common.sh"
say "Trước"
ctool status
say "Cân bằng máy chính"
ctool rebalance "$@"; rc=$?
say "Sau"
ctool status
exit $rc
