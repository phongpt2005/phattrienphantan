#!/bin/sh
# Patroni gọi một lần, ngay sau khi khởi tạo cụm mới (chỉ trên node khởi tạo). $1 = chuỗi kết nối superuser tới CSDL postgres.
# Tạo CSDL ứng dụng (APP_DB), áp schema (/schema/schema.sql: trung tâm hoặc phòng ban), cấp quyền đọc cho tài khoản
# replication mà Debezium dùng. Schema phòng ban tự tạo publication dms_outbox_pub và bảng debezium_heartbeat.
set -eu
CONN="$1"
: "${APP_DB:?thiếu APP_DB}"
echo "post-bootstrap: tạo CSDL ${APP_DB}"
psql "$CONN" -v ON_ERROR_STOP=1 -c "CREATE DATABASE \"${APP_DB}\""
if [ -s /schema/schema.sql ]; then
  echo "post-bootstrap: áp schema"
  psql "$CONN dbname=${APP_DB}" -v ON_ERROR_STOP=1 -q -f /schema/schema.sql
fi
# Patroni xóa các biến PATRONI_* khỏi môi trường sau khi đọc (không để lộ mật khẩu), nên tên tài khoản replication
# phải truyền qua DMS_REPL_USER (đã gặp khi chạy thử: biến rỗng, không cấp quyền, Debezium không đọc được outbox).
# Tài khoản có thể chưa được Patroni tạo ở thời điểm này: tạo trước (không mật khẩu; Patroni đặt mật khẩu ngay sau đó).
R="${DMS_REPL_USER:-${PATRONI_REPLICATION_USERNAME:-}}"
if [ -n "$R" ]; then
  psql "$CONN" -v ON_ERROR_STOP=1 -q -c "DO \$\$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '${R}') THEN CREATE ROLE \"${R}\" WITH LOGIN REPLICATION; END IF; END \$\$;"
  psql "$CONN dbname=${APP_DB}" -v ON_ERROR_STOP=1 -q <<SQL
GRANT CONNECT ON DATABASE "${APP_DB}" TO "${R}";
GRANT USAGE ON SCHEMA public TO "${R}";
GRANT SELECT ON ALL TABLES IN SCHEMA public TO "${R}";
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO "${R}";
SQL
  echo "post-bootstrap: cấp quyền đọc cho ${R}"
else
  echo "post-bootstrap: CHÚ Ý: không biết tài khoản replication (DMS_REPL_USER rỗng), Debezium sẽ không đọc được outbox"
fi
echo "post-bootstrap: xong"
