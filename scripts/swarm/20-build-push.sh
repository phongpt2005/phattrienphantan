#!/usr/bin/env bash
# ============================================================
# BƯỚC 5a (máy 1): build mọi image của hệ thống và đẩy lên kho nội bộ của cụm (127.0.0.1:5000), để máy 2, 3 kéo về.
#   bash scripts/swarm/20-build-push.sh            # build tất cả
#   bash scripts/swarm/20-build-push.sh gateway    # chỉ build một image (department|search|content|patroni|tools|keepalived|gateway|minio)
# Lần đầu mất khoảng 10-15 phút (tải image nền, cài thư viện). Giao diện được build trong container node, máy không cần Node.js.
# ============================================================
set -euo pipefail
cd "$(dirname "$0")/../.."
REG=127.0.0.1:5000
ONLY="${1:-}"
say() { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }

curl -fsS -m 5 "http://$REG/v2/" >/dev/null || { echo "Không thấy kho image tại $REG: chạy 10-init-cluster.sh trước"; exit 1; }

build() { # tên-ngắn  tag  dockerfile
  [ -n "$ONLY" ] && [ "$ONLY" != "$1" ] && return 0
  say "Build $2"
  docker build -f "$3" -t "$REG/$2" .
  docker push "$REG/$2"
}

if [ -z "$ONLY" ] || [ "$ONLY" = gateway ]; then
  say "Build giao diện (frontend/dist) trong container node:20"
  docker run --rm -v "$PWD/frontend:/app" -w /app node:20-alpine sh -c "npm ci --no-audit --no-fund && npm run build"
fi

build department dms/department-service:2.0 services/department-service/Dockerfile
build search     dms/search-engine-service:2.0 services/search-engine-service/Dockerfile
build content    dms/content-worker:2.0 services/content-worker/Dockerfile
build patroni    dms/patroni:16-4.0.6 infrastructure/patroni/Dockerfile
build tools      dms/central-ha-tools:1.0 infrastructure/patroni/Dockerfile.tools
build keepalived dms/keepalived:2 infrastructure/keepalived/Dockerfile
build gateway    dms/gateway:2.0 infrastructure/nginx/Dockerfile.gateway
build minio      dms/minio:1.0 infrastructure/minio/Dockerfile

say "Xong. Image trong kho:"
curl -fsS "http://$REG/v2/_catalog"; echo
