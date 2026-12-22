#!/usr/bin/env bash
# Chỉ chạy trên GitHub Actions với volume riêng. KHÔNG dùng trên DB demo đang sử dụng.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == "true" && "${COMPOSE_PROJECT_NAME:-}" == dt04-ci-* ]] || {
    echo "Refusing destructive restore experiment outside isolated CI"; exit 2;
}
sql() {
    docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -N --default-character-set=utf8mb4 dang_ky_hoc_phan' "$@"
}
# Tạo phòng học giả lập không có FK tham chiếu.
printf "%s\n" "INSERT INTO phong_hoc(ma_phong,toa_nha,tang,suc_chua,loai_phong) VALUES('CI-RESTORE','CI',1,40,'LY_THUYET');" | sql
before="$(printf '%s\n' "CHECKSUM TABLE phong_hoc,dang_ky,ket_qua_hoc_tap,audit_logs;" | sql)"
printf '%s\n' "$before"
dump="$(mktemp)"
trap 'rm -f "$dump"' EXIT
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --single-transaction --routines --triggers --events --hex-blob --no-tablespaces --set-gtid-purged=OFF --default-character-set=utf8mb4 dang_ky_hoc_phan' > "$dump"
test -s "$dump"
sha256sum "$dump"
# Chỉ xóa bản ghi thử trong container CI mới, không đụng đăng ký/điểm thật.
printf '%s\n' "DELETE FROM phong_hoc WHERE ma_phong='CI-RESTORE';" | sql
[[ "$(printf '%s\n' "SELECT COUNT(*) FROM phong_hoc WHERE ma_phong='CI-RESTORE';" | sql)" == 0 ]]
echo "Verified accidental deletion: test room absent"
sql < "$dump"
[[ "$(printf '%s\n' "SELECT COUNT(*) FROM phong_hoc WHERE ma_phong='CI-RESTORE';" | sql)" == 1 ]]
after="$(printf '%s\n' "CHECKSUM TABLE phong_hoc,dang_ky,ket_qua_hoc_tap,audit_logs;" | sql)"
[[ "$before" == "$after" ]]
echo "PASS: restored test room; four table checksums match."
