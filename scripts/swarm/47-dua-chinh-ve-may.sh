#!/usr/bin/env bash
# ============================================================
# CHỌN BỐ TRÍ BẢN CHÍNH CSDL, và đặt luôn cho dịch vụ failback để nó giữ bố trí này (không tự đổi ngược).
#   bash scripts/swarm/47-dua-chinh-ve-may.sh phong   # theo phòng (mặc định): trung tâm + HR máy 1, ACC máy 2, SALES máy 3
#   bash scripts/swarm/47-dua-chinh-ve-may.sh m3      # mọi bản chính về máy 3 (demo "tắt máy 3 thì cả 4 CSDL chuyển")
#   bash scripts/swarm/47-dua-chinh-ve-may.sh m2      # hoặc về máy 2
# Bố trí nào cũng giữ 3 bản mỗi CSDL (1 chính + 2 sao ở 2 máy kia); chỉ đổi máy nhận ghi.
# Dùng switchover có kiểm soát: bản chính cũ ngừng nhận ghi, chờ máy đích chép đủ rồi mới đổi vai (không mất dữ liệu,
# mỗi CSDL gián đoạn vài giây). Máy đích phải đang có bản sao streaming; máy đang tắt thì failback đưa về khi máy bật lại.
# ============================================================
set -uo pipefail
M=${1:-phong}
case "$M" in
  phong) PREF="central=central-pg-1 hr=hr-pg-1 acc=acc-pg-2 sales=sales-pg-3" ;;
  m1|m2|m3) n=${M#m}; PREF="central=central-pg-$n hr=hr-pg-$n acc=acc-pg-$n sales=sales-pg-$n"
            [ "$M" = m1 ] && echo "CHÚ Ý: bản chính ở máy 1 thì không demo tắt máy 1 được (máy chiếu màn hình)." ;;
  *) echo "Bố trí phải là phong, m1, m2 hoặc m3"; exit 1 ;;
esac
if docker service inspect dms_failback >/dev/null 2>&1; then
  docker service update -d -q --env-add "PREFERRED=$PREF" dms_failback >/dev/null && echo "failback: giữ bố trí $M ($PREF)"
fi
export PREFERRED="$PREF"
exec bash "$(dirname "$0")/40-rebalance.sh"
