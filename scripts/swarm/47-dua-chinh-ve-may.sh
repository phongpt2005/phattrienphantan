#!/usr/bin/env bash
# ============================================================
# ĐƯA BẢN CHÍNH CỦA MỌI CSDL VỀ MỘT MÁY, chuẩn bị cho ca demo "tắt máy đang giữ bản chính".
#   bash scripts/swarm/47-dua-chinh-ve-may.sh m3      # mọi bản chính về máy 3, rồi demo tắt máy 3
#   bash scripts/swarm/47-dua-chinh-ve-may.sh m2      # hoặc về máy 2
#   bash scripts/swarm/40-rebalance.sh                # sau demo: trả về bố trí chuẩn (trung tâm m1, HR+ACC m2, SALES m3)
# Không nên dùng m1: máy 1 là máy điều khiển cụm và máy chiếu màn hình, không tắt máy 1 khi demo.
# Dùng switchover có kiểm soát: bản chính cũ ngừng nhận ghi, chờ máy đích chép đủ rồi mới đổi vai (không mất dữ liệu,
# mỗi CSDL gián đoạn vài giây). Máy đích phải đang có bản sao streaming.
# ============================================================
set -uo pipefail
M=${1:?Thiếu máy đích: m2 hoặc m3}
case "$M" in m1|m2|m3) ;; *) echo "Máy đích phải là m1, m2 hoặc m3"; exit 1;; esac
[ "$M" = m1 ] && echo "CHÚ Ý: đưa bản chính về máy 1 thì không demo tắt máy 1 được (máy điều khiển cụm)."
n=${M#m}
export PREFERRED="central=central-pg-$n hr=hr-pg-$n acc=acc-pg-$n sales=sales-pg-$n"
exec bash "$(dirname "$0")/40-rebalance.sh"
