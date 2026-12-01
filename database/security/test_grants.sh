#!/usr/bin/env bash
# =============================================================================
# database/security/test_grants.sh — Kiểm thử phân quyền sau khi chạy roles_and_grants.sql
# Người thực hiện: Lê Duy Anh (DBA)
# Cách chạy (mật khẩu lấy từ biến môi trường, mặc định = giá trị mẫu trong .env.example):
#   DB_HOST=127.0.0.1 DB_PORT=3306 bash database/security/test_grants.sh
# Mỗi ca: đăng nhập bằng 1 tài khoản, chạy 1 câu lệnh, so với kỳ vọng CHO_PHEP / BI_CHAN.
# Các câu ghi dữ liệu được bọc trong START TRANSACTION … ROLLBACK nên không làm bẩn CSDL.
# =============================================================================
set -u
HOST="${DB_HOST:-127.0.0.1}"
PORT="${DB_PORT:-3306}"
DB="${DB_NAME:-dang_ky_hoc_phan}"
declare -A PASS=(
  [app_rw]="${DB_APP_PASSWORD:-change_me_app_password}"
  [reporting_ro]="${DB_REPORTING_PASSWORD:-change_me_reporting_password}"
  [db_migrator]="${DB_MIGRATOR_PASSWORD:-change_me_migrator_password}"
  [db_backup]="${DB_BACKUP_PASSWORD:-change_me_backup_password}"
)
ok=0; fail=0

check() {  # check <user> <kỳ vọng: CHO_PHEP|BI_CHAN> <mô tả> <sql>
  local user="$1" expect="$2" desc="$3" sql="$4" out actual
  out=$(MYSQL_PWD="${PASS[$user]}" mysql -h "$HOST" -P "$PORT" -u "$user" --default-character-set=utf8mb4 \
        -N -B "$DB" -e "$sql" 2>&1)
  if echo "$out" | grep -qE "ERROR (1142|1143|1044|1045|1370|1227|1644)"; then actual="BI_CHAN"; else actual="CHO_PHEP"; fi
  if [ "$actual" = "$expect" ]; then ok=$((ok+1)); r="PASS"; else fail=$((fail+1)); r="FAIL"; fi
  printf "%-4s | %-12s | %-8s | %-8s | %s\n" "$r" "$user" "$expect" "$actual" "$desc"
  [ "$r" = "FAIL" ] && echo "       -> $out" | head -2
}

echo "KQ   | Tài khoản    | Kỳ vọng  | Thực tế  | Nội dung"
echo "-----+--------------+----------+----------+-------------------------------------------------------------"
# ---------- app_rw
check app_rw CHO_PHEP "Đọc lớp đang mở (view)"                 "SELECT COUNT(*) FROM v_lop_hoc_phan_mo"
check app_rw CHO_PHEP "Gọi hàm fn_gpa"                          "SELECT fn_gpa(1, NULL)"
check app_rw CHO_PHEP "Gọi thủ tục sp_drop_course (id không tồn tại)" "CALL sp_drop_course(0, NULL, 1, @a, @b)"
check app_rw CHO_PHEP "Sửa is_active học phần (BR17)"          "START TRANSACTION; UPDATE hoc_phan SET is_active = FALSE WHERE hoc_phan_id = 1; ROLLBACK"
check app_rw BI_CHAN  "INSERT trực tiếp vào dang_ky (phải qua thủ tục)" "INSERT INTO dang_ky (sinh_vien_id, lop_hp_id, dot_id) VALUES (1, 1, 1)"
check app_rw BI_CHAN  "UPDATE trực tiếp dang_ky"                "UPDATE dang_ky SET trang_thai = 'DA_HUY' WHERE dang_ky_id = 0"
check app_rw BI_CHAN  "DELETE dang_ky (BR17)"                   "DELETE FROM dang_ky WHERE dang_ky_id = 0"
check app_rw BI_CHAN  "DELETE ket_qua_hoc_tap (BR17)"           "DELETE FROM ket_qua_hoc_tap WHERE dang_ky_id = 0"
check app_rw BI_CHAN  "DELETE sinh_vien (BR17)"                 "DELETE FROM sinh_vien WHERE sinh_vien_id = 0"
check app_rw BI_CHAN  "Ghi audit_logs trực tiếp"                "INSERT INTO audit_logs (hanh_dong) VALUES ('KHAC')"
check app_rw BI_CHAN  "Tự sửa bộ đếm si_so_hien_tai (BR08)"     "UPDATE lop_hoc_phan SET si_so_hien_tai = 0 WHERE lop_hp_id = 0"
check app_rw BI_CHAN  "Tự đặt diem_cong_bo_luc (BR14)"          "UPDATE lop_hoc_phan SET diem_cong_bo_luc = NOW() WHERE lop_hp_id = 0"
check app_rw BI_CHAN  "Tự chốt học kỳ (UC20 qua thủ tục)"       "UPDATE hoc_ky SET trang_thai = 'DA_CHOT' WHERE hoc_ky_id = 0"
check app_rw BI_CHAN  "DDL: DROP TABLE"                         "DROP TABLE audit_logs"
# ---------- reporting_ro
check reporting_ro CHO_PHEP "Đọc view đã che v_sinh_vien_che"   "SELECT ma_sv, email_che, cccd_che FROM v_sinh_vien_che LIMIT 1"
check reporting_ro CHO_PHEP "Thống kê dang_ky (không PII)"      "SELECT COUNT(*) FROM dang_ky"
check reporting_ro CHO_PHEP "Đọc v_gpa_sinh_vien"               "SELECT COUNT(*) FROM v_gpa_sinh_vien"
check reporting_ro BI_CHAN  "Đọc bảng gốc sinh_vien (PII)"      "SELECT email, dien_thoai FROM sinh_vien LIMIT 1"
check reporting_ro BI_CHAN  "Đọc ho_so_sinh_vien (CCCD)"         "SELECT so_cccd FROM ho_so_sinh_vien LIMIT 1"
check reporting_ro BI_CHAN  "Đọc tai_khoan (mật khẩu băm)"       "SELECT mat_khau_hash FROM tai_khoan LIMIT 1"
check reporting_ro BI_CHAN  "Đọc audit_logs gốc (IP, JSON)"      "SELECT dia_chi_ip FROM audit_logs LIMIT 1"
check reporting_ro BI_CHAN  "Ghi dữ liệu"                        "UPDATE hoc_phan SET is_active = TRUE WHERE hoc_phan_id = 0"
check reporting_ro BI_CHAN  "Gọi thủ tục đăng ký"                "CALL sp_register_course(1, 1, NULL, 1, @a, @b, @c)"
# ---------- db_migrator
check db_migrator CHO_PHEP "DDL: tạo/xóa bảng tạm"             "CREATE TABLE zz_tmp (id INT); DROP TABLE zz_tmp"
check db_migrator BI_CHAN  "DELETE audit_logs (trigger BR17 chặn cả migrator)" "DELETE FROM audit_logs WHERE audit_id = 1"
# ---------- db_backup
check db_backup CHO_PHEP "Đọc dữ liệu để sao lưu"               "SELECT COUNT(*) FROM sinh_vien"
check db_backup CHO_PHEP "Xem định nghĩa thủ tục"               "SHOW CREATE PROCEDURE sp_register_course"
check db_backup BI_CHAN  "Ghi dữ liệu"                          "UPDATE hoc_phan SET is_active = TRUE WHERE hoc_phan_id = 0"

echo "-----+--------------+----------+----------+-------------------------------------------------------------"
echo "Tổng: $((ok+fail)) ca — PASS: $ok — FAIL: $fail"
[ "$fail" -eq 0 ]
