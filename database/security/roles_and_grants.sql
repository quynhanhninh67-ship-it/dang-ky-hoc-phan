-- =============================================================================
-- database/security/roles_and_grants.sql — Vai trò & phân quyền MySQL cho CSDL dang_ky_hoc_phan
-- Người thực hiện : Lê Duy Anh (DBA) · Đề tài DT04 · MySQL 8.0 (dùng ROLE)
-- Chạy bằng root SAU khi đã tạo bảng + programmability (view/thủ tục phải tồn tại để GRANT):
--   mysql -u root -p --default-character-set=utf8mb4 < database/security/roles_and_grants.sql
-- Chạy lại nhiều lần được (DROP ROLE IF EXISTS, CREATE USER IF NOT EXISTS, REVOKE trước khi GRANT).
--
-- Tên tài khoản khớp .env.example / docker-compose.yml: app_rw, db_migrator, reporting_ro (+ db_backup).
-- MẬT KHẨU dưới đây là GIÁ TRỊ MẪU giống .env.example — đổi ngay ở môi trường thật:
--   ALTER USER 'app_rw'@'%' IDENTIFIED BY '<mật khẩu thật>';   (không commit mật khẩu thật – CONTRIBUTING.md)
--
-- Vai trò (nguyên tắc đặc quyền tối thiểu – BR01):
--   r_db_migrator  : toàn quyền trên schema để chạy migration/seed, tạo routine/trigger/view.
--   r_app_rw       : ứng dụng Java. Đọc mọi bảng; ghi có chọn lọc; KHÔNG có quyền DELETE dữ liệu lịch sử;
--                    KHÔNG INSERT/UPDATE trực tiếp dang_ky (phải qua sp_register_course / sp_drop_course),
--                    KHÔNG tự đặt si_so_hien_tai, diem_cong_bo_luc, hoc_ky.trang_thai (phải qua thủ tục);
--                    audit_logs chỉ đọc (trigger ghi bằng quyền DEFINER).
--   r_reporting_ro : chỉ đọc. Không đọc bảng chứa dữ liệu cá nhân (sinh_vien, ho_so_sinh_vien, tai_khoan,
--                    giang_vien, student_holds, audit_logs) — thay bằng view đã che v_*_che.
--   r_backup       : quyền tối thiểu để mysqldump (--single-transaction --routines --triggers).
-- Chống xóa vật lý dữ liệu lịch sử (BR17): (1) không vai trò nghiệp vụ nào có DELETE trên dang_ky,
--   ket_qua_hoc_tap, audit_logs, student_holds, sinh_vien…; (2) trigger BEFORE DELETE chặn cả root.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

-- ---------------------------------------------------------------- 1) Vai trò
DROP ROLE IF EXISTS 'r_db_migrator', 'r_app_rw', 'r_reporting_ro', 'r_backup';
CREATE ROLE 'r_db_migrator', 'r_app_rw', 'r_reporting_ro', 'r_backup';

-- ---------------------------------------------------------------- 2) r_db_migrator
GRANT ALL PRIVILEGES ON dang_ky_hoc_phan.* TO 'r_db_migrator';

-- ---------------------------------------------------------------- 3) r_app_rw
-- 3a. Đọc toàn bộ (ứng dụng cần hiển thị hồ sơ, điểm… cho đúng người dùng – việc lọc theo người
--     dùng do tầng ứng dụng đảm nhiệm) + gọi thủ tục/hàm
GRANT SELECT  ON dang_ky_hoc_phan.* TO 'r_app_rw';
GRANT EXECUTE ON dang_ky_hoc_phan.* TO 'r_app_rw';
-- 3b. Danh mục & hồ sơ (UC03–UC10): thêm/sửa, KHÔNG xóa (ngừng dùng → is_active = FALSE)
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.khoa                 TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.bo_mon               TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.nganh                TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.hoc_phan             TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.chuong_trinh_dao_tao TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.phong_hoc            TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.giang_vien           TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.lop_hanh_chinh       TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.sinh_vien            TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.ho_so_sinh_vien      TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.tai_khoan            TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.dot_dang_ky          TO 'r_app_rw';
GRANT INSERT, UPDATE ON dang_ky_hoc_phan.student_holds        TO 'r_app_rw';   -- UC10: khóa/gỡ khóa, không xóa
-- Cấu hình (không phải dữ liệu lịch sử): được xóa để thiết lập lại tiên quyết (UC05) và xếp lại lịch (UC09)
GRANT INSERT, UPDATE, DELETE ON dang_ky_hoc_phan.hoc_phan_dieu_kien TO 'r_app_rw';
GRANT INSERT, UPDATE, DELETE ON dang_ky_hoc_phan.lich_hoc           TO 'r_app_rw';
-- 3c. Học kỳ: không được tự chuyển trạng thái (chốt học kỳ phải qua sp_close_term)
GRANT INSERT ON dang_ky_hoc_phan.hoc_ky TO 'r_app_rw';
GRANT UPDATE (ma_hoc_ky, nam_hoc, so_thu_tu, ngay_bat_dau, ngay_ket_thuc, han_huy_dang_ky,
              tin_chi_toi_thieu, tin_chi_toi_da) ON dang_ky_hoc_phan.hoc_ky TO 'r_app_rw';
-- 3d. Lớp học phần: không được sửa bộ đếm sĩ số (BR08) và thời điểm công bố điểm (BR14)
GRANT INSERT ON dang_ky_hoc_phan.lop_hoc_phan TO 'r_app_rw';
GRANT UPDATE (ma_lop_hp, nhom, giang_vien_id, si_so_toi_da, si_so_toi_thieu, trang_thai)
      ON dang_ky_hoc_phan.lop_hoc_phan TO 'r_app_rw';
-- 3e. Điểm (UC16): GV nhập/sửa trước công bố; trigger khóa sau công bố, BR13 kiểm tra GV phụ trách
GRANT INSERT ON dang_ky_hoc_phan.ket_qua_hoc_tap TO 'r_app_rw';
GRANT UPDATE (diem_qua_trinh, diem_thi, lan_thi, ghi_chu) ON dang_ky_hoc_phan.ket_qua_hoc_tap TO 'r_app_rw';
-- 3f. dang_ky, audit_logs: CHỈ SELECT (đã cấp ở 3a) — ghi qua thủ tục / trigger

-- ---------------------------------------------------------------- 4) r_reporting_ro
GRANT SELECT ON dang_ky_hoc_phan.khoa                 TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.bo_mon               TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.nganh                TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.lop_hanh_chinh       TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.hoc_phan             TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.hoc_phan_dieu_kien   TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.chuong_trinh_dao_tao TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.hoc_ky               TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.dot_dang_ky          TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.phong_hoc            TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.lop_hoc_phan         TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.lich_hoc             TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.dang_ky              TO 'r_reporting_ro';   -- chỉ có mã định danh, không có PII
GRANT SELECT ON dang_ky_hoc_phan.ket_qua_hoc_tap      TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.v_lop_hoc_phan_mo    TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.v_bang_diem          TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.v_gpa_sinh_vien      TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.v_sinh_vien_che      TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.v_giang_vien_che     TO 'r_reporting_ro';
GRANT SELECT ON dang_ky_hoc_phan.v_nhat_ky_che        TO 'r_reporting_ro';
GRANT EXECUTE ON FUNCTION dang_ky_hoc_phan.fn_gpa     TO 'r_reporting_ro';

-- ---------------------------------------------------------------- 5) r_backup (mysqldump)
GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES, EVENT ON dang_ky_hoc_phan.* TO 'r_backup';
GRANT SHOW_ROUTINE ON *.* TO 'r_backup';            -- MySQL 8.0.20+: dump stored procedure/function

-- ---------------------------------------------------------------- 6) Tài khoản đăng nhập
CREATE USER IF NOT EXISTS 'db_migrator'@'%'  IDENTIFIED BY 'change_me_migrator_password';
CREATE USER IF NOT EXISTS 'app_rw'@'%'       IDENTIFIED BY 'change_me_app_password';
CREATE USER IF NOT EXISTS 'reporting_ro'@'%' IDENTIFIED BY 'change_me_reporting_password';
CREATE USER IF NOT EXISTS 'db_backup'@'%'    IDENTIFIED BY 'change_me_backup_password';

-- docker-compose tạo sẵn app_rw với ALL PRIVILEGES trên dang_ky_hoc_phan (MYSQL_USER) → thu hồi trước
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'db_migrator'@'%', 'app_rw'@'%', 'reporting_ro'@'%', 'db_backup'@'%';

GRANT 'r_db_migrator'  TO 'db_migrator'@'%';
GRANT 'r_app_rw'       TO 'app_rw'@'%';
GRANT 'r_reporting_ro' TO 'reporting_ro'@'%';
GRANT 'r_backup'       TO 'db_backup'@'%';
SET DEFAULT ROLE ALL TO 'db_migrator'@'%', 'app_rw'@'%', 'reporting_ro'@'%', 'db_backup'@'%';

-- Giới hạn tài nguyên cho tài khoản báo cáo (tránh truy vấn nặng làm nghẽn hệ thống đăng ký)
ALTER USER 'reporting_ro'@'%' WITH MAX_USER_CONNECTIONS 5;

FLUSH PRIVILEGES;

-- ---------------------------------------------------------------- 7) Xem lại
SHOW GRANTS FOR 'r_app_rw';
SHOW GRANTS FOR 'r_reporting_ro';
SHOW GRANTS FOR 'app_rw'@'%' USING 'r_app_rw';
