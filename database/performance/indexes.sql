-- =============================================================================
-- database/performance/indexes.sql — Chỉ mục tối ưu hiệu năng cho CSDL dang_ky_hoc_phan
-- Người thực hiện : Lê Duy Anh (DBA) · MySQL 8.0
-- Chạy SAU migration (migration của Hoàng Anh đã có PK/UNIQUE/FK và một số INDEX nền tảng):
--   mysql -u db_migrator -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/performance/indexes.sql
-- Chạy lại nhiều lần được (thủ tục tạm _tao_index chỉ tạo khi chỉ mục chưa có).
-- Kết quả đo EXPLAIN / EXPLAIN ANALYZE trước – sau: database/performance/explain_benchmark.md
--
-- Chỉ mục nền tảng có sẵn trong migration (không tạo lại):
--   dang_ky:      uq_dk_sv_lhp (sinh_vien_id, lop_hp_id), ix_dk_lhp_tt (lop_hp_id, trang_thai), ix_dk_dot
--   lop_hoc_phan: uq_lhp_hp_hk_nhom (hoc_phan_id, hoc_ky_id, nhom), ix_lhp_hoc_ky, ix_lhp_gv
--   audit_logs:   ix_audit_ban_ghi, ix_audit_tk_tg (tai_khoan_id, thoi_gian), ix_audit_hd_tg (hanh_dong, thoi_gian)
-- Chỉ mục bổ sung dưới đây nhắm vào 4 truy vấn chậm đo được trên bộ 100k (xem explain_benchmark.md).
-- Mỗi chỉ mục thêm đều làm chậm INSERT/UPDATE một chút → chỉ giữ chỉ mục có số đo chứng minh lợi ích.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

DROP PROCEDURE IF EXISTS _tao_index;
DELIMITER $$
CREATE PROCEDURE _tao_index(p_bang VARCHAR(64), p_ten VARCHAR(64), p_cot VARCHAR(255))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.STATISTICS
                    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = p_bang AND INDEX_NAME = p_ten) THEN
        SET @ddl = CONCAT('CREATE INDEX ', p_ten, ' ON ', p_bang, ' (', p_cot, ')');
        PREPARE st FROM @ddl; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
END$$
DELIMITER ;

-- P1. Thống kê lượt đăng ký theo thời gian trong đợt (Q07, giám sát tải giờ cao điểm):
--     WHERE thoi_gian_dang_ky BETWEEN … → trước: quét toàn bảng dang_ky (~107k dòng).
--     Chỉ mục phủ (thoi_gian_dang_ky, trang_thai, lop_hp_id) cho phép range scan, không đọc bảng.
CALL _tao_index('dang_ky', 'ix_dk_thoi_gian', 'thoi_gian_dang_ky, trang_thai, lop_hp_id');

-- P2. Báo cáo hủy đăng ký theo khoảng thời gian (UC21, Q09/Q10 phụ trợ):
--     WHERE trang_thai = 'DA_HUY' AND thoi_gian_huy BETWEEN … → trước: quét toàn bảng.
CALL _tao_index('dang_ky', 'ix_dk_tt_huy', 'trang_thai, thoi_gian_huy');

-- P3. Nhật ký hệ thống mới nhất (A01 mở màn hình nhật ký: 50 dòng gần nhất từ đầu ngày):
--     WHERE thoi_gian >= … ORDER BY thoi_gian DESC LIMIT 50 → trước: quét toàn bộ chỉ mục ix_audit_hd_tg
--     (bắt đầu bằng hanh_dong) rồi sắp xếp (filesort). Chỉ mục theo thời gian đọc ngược, dừng sau 50 dòng.
CALL _tao_index('audit_logs', 'ix_audit_thoi_gian', 'thoi_gian');

-- P4. Giám sát tiến độ nhập điểm (UC16, BR13): số dòng điểm được nhập/sửa theo từng tài khoản trong 7 ngày
--     WHERE ngay_nhap_diem >= … GROUP BY nguoi_nhap_id → trước: quét toàn bảng ket_qua_hoc_tap (~86k dòng).
--     Chỉ mục phủ (ngay_nhap_diem, nguoi_nhap_id).
CALL _tao_index('ket_qua_hoc_tap', 'ix_kq_ngay_nhap', 'ngay_nhap_diem, nguoi_nhap_id');

DROP PROCEDURE _tao_index;

-- Cập nhật thống kê để bộ tối ưu chọn đúng chỉ mục
ANALYZE TABLE dang_ky, audit_logs, ket_qua_hoc_tap;

SELECT TABLE_NAME AS bang, INDEX_NAME AS chi_muc,
       GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS cot
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE() AND INDEX_NAME IN ('ix_dk_thoi_gian', 'ix_dk_tt_huy', 'ix_audit_thoi_gian', 'ix_kq_ngay_nhap')
GROUP BY TABLE_NAME, INDEX_NAME;
