#!/usr/bin/env bash
# ============================================================
# BƯỚC 4 (máy 1): gắn nhãn machine=m1/m2/m3 cho các máy trong cụm và kiểm tra cụm.
#   bash scripts/swarm/12-label-nodes.sh
# Máy đang chạy lệnh (máy quản lý ban đầu) là m1. Máy khác gắn theo tên: tên có "may-2"/"may2" -> m2, "may-3"/"may3" -> m3.
# Máy chưa nhận ra theo tên thì lấy nhãn còn trống theo thứ tự. Nhãn quyết định thành phần nào chạy ở máy nào.
# ============================================================
set -euo pipefail
SELF=$(docker info --format '{{.Swarm.NodeID}}')
docker node update --label-add machine=m1 "$SELF" >/dev/null
declare -A USED=([m1]=1)
UNKNOWN=()
while read -r id host; do
  [ "$id" = "$SELF" ] && continue
  cur=$(docker node inspect "$id" --format '{{index .Spec.Labels "machine"}}')
  case "$(echo "$host" | tr 'A-Z' 'a-z')" in
    *may-2*|*may2*) want=m2 ;;
    *may-3*|*may3*) want=m3 ;;
    *) want="$cur" ;;
  esac
  if [ -n "$want" ] && [ -z "${USED[$want]:-}" ]; then
    docker node update --label-add machine=$want "$id" >/dev/null; USED[$want]=1
  else
    UNKNOWN+=("$id")
  fi
done < <(docker node ls --format '{{.ID}} {{.Hostname}}')
for id in "${UNKNOWN[@]:-}"; do
  [ -z "$id" ] && continue
  for m in m2 m3; do
    if [ -z "${USED[$m]:-}" ]; then docker node update --label-add machine=$m "$id" >/dev/null; USED[$m]=1; break; fi
  done
done
echo "== Các máy trong cụm"
docker node ls -q | while read -r id; do
  docker node inspect "$id" --format '   {{index .Spec.Labels "machine"}}  {{.Description.Hostname}}  {{.Status.Addr}}  {{.Status.State}}  {{if .ManagerStatus}}quản lý: {{.ManagerStatus.Reachability}}{{else}}máy thường{{end}}'
done
N=$(docker node ls -q | wc -l)
echo
[ "$N" -ge 3 ] && echo "Đủ 3 máy. Bước tiếp: bash scripts/swarm/30-deploy.sh" || echo "Cụm mới có $N máy (cần 3)."
