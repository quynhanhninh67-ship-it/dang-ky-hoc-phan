#!/usr/bin/env bash
# Chỉ chạy khi volume MySQL mới; không DROP/TRUNCATE cơ sở dữ liệu đang dùng.
(
    set -euo pipefail
    export MYSQL_PWD="${MYSQL_ROOT_PASSWORD:?missing root password}"
    for path in migrations/01_create_tables_mysql.sql seed/02_seed_demo.sql \
        programmability/functions.sql programmability/views.sql programmability/triggers.sql \
        programmability/procedures.sql performance/indexes.sql security/roles_and_grants.sql; do
        echo "DT04 init: $path"
        mysql -uroot --default-character-set=utf8mb4 dang_ky_hoc_phan < "/dt04/database/$path"
    done
    echo "DT04 database initialization complete"
)
