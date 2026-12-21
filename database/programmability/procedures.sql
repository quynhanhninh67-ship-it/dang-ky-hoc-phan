-- =============================================================================
-- database/programmability/procedures.sql — 6 Stored Procedure của CSDL dang_ky_hoc_phan
-- Người thực hiện : Lê Duy Anh (DBA) · Đề tài DT04 · MySQL 8.0.16+
-- Chạy SAU functions.sql và triggers.sql.
--
--   sp_register_course  UC12  Đăng ký lớp học phần (BR03–BR10, BR16) – giao dịch + SELECT ... FOR UPDATE
--   sp_drop_course      UC13  Hủy đăng ký (BR11) – hủy lặp không giảm sĩ số thêm
--   sp_publish_grades   UC17  Giảng viên công bố điểm lớp mình (BR13, BR14)
--   sp_adjust_grade     UC19  Phòng đào tạo sửa điểm sau công bố, bắt buộc lý do, ghi audit_logs (BR14)
--   sp_set_term_phase   UC06  Chuyển giai đoạn học kỳ
--   sp_close_term       UC20  Chốt học kỳ & trả bảng tổng hợp GPA (BR15)
--
-- Quy ước kết quả: mọi thủ tục trả 2 tham số OUT
--   p_ket_qua   : 'THANH_CONG' | 'DA_XU_LY' (gọi lặp, không làm gì thêm) | 'LOI_<mã quy tắc>_<lý do>'
--   p_thong_bao : câu thông báo tiếng Việt để hiển thị
-- Lỗi nghiệp vụ được trả qua OUT (ROLLBACK, không ném ngoại lệ). Lỗi hệ thống (deadlock, mất kết nối,
-- vi phạm ràng buộc ngoài dự kiến) được ROLLBACK rồi RESIGNAL cho backend Java xử lý/thử lại.
--
-- Khóa dòng để chống tranh chấp (BR08): luôn khóa theo thứ tự  sinh_vien → lop_hoc_phan → dang_ky
-- (FOR UPDATE) để tránh deadlock; sĩ số được trigger trg_dk_ai / trg_dk_au tăng/giảm trong CÙNG giao dịch.
-- Thời điểm "hiện tại" = COALESCE(@ctx_thoi_diem, NOW()) — @ctx_thoi_diem chỉ dùng khi kiểm thử/diễn tập.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

DROP PROCEDURE IF EXISTS sp_register_course;
DROP PROCEDURE IF EXISTS sp_drop_course;
DROP PROCEDURE IF EXISTS sp_publish_grades;
DROP PROCEDURE IF EXISTS sp_adjust_grade;
DROP PROCEDURE IF EXISTS sp_close_term;

DELIMITER $$

-- =============================================================================
-- 1) sp_register_course — UC12
-- =============================================================================
CREATE PROCEDURE sp_register_course(
    IN  p_sinh_vien_id    INT UNSIGNED,
    IN  p_lop_hp_id       INT UNSIGNED,
    IN  p_idempotency_key CHAR(36),
    IN  p_tai_khoan_id    INT UNSIGNED,
    OUT p_dang_ky_id      BIGINT UNSIGNED,
    OUT p_ket_qua         VARCHAR(40),
    OUT p_thong_bao       VARCHAR(255))
SQL SECURITY DEFINER
COMMENT 'UC12: đăng ký lớp học phần (BR03–BR10, BR16)'
proc: BEGIN
    DECLARE v_now          DATETIME DEFAULT COALESCE(@ctx_thoi_diem, NOW());
    DECLARE v_sv_tt        VARCHAR(15);
    DECLARE v_nganh_id     INT UNSIGNED;
    DECLARE v_khoa_hoc     SMALLINT UNSIGNED;
    DECLARE v_hk_id        INT UNSIGNED;
    DECLARE v_hk_tt        VARCHAR(12);
    DECLARE v_hk_bd        DATE;
    DECLARE v_tc_max       TINYINT UNSIGNED;
    DECLARE v_hp_id        INT UNSIGNED;
    DECLARE v_tc           TINYINT UNSIGNED;
    DECLARE v_lop_tt       VARCHAR(12);
    DECLARE v_toi_da       SMALLINT UNSIGNED;
    DECLARE v_hien_tai     SMALLINT UNSIGNED;
    DECLARE v_dot_id       INT UNSIGNED;
    DECLARE v_cu_id        BIGINT UNSIGNED;
    DECLARE v_cu_tt        VARCHAR(10);
    DECLARE v_idem_sv      INT UNSIGNED;
    DECLARE v_idem_lop     INT UNSIGNED;
    DECLARE v_vai_tro      VARCHAR(15);
    DECLARE v_tk_sv        INT UNSIGNED;
    DECLARE v_tong_tc      INT;
    DECLARE v_thieu        VARCHAR(1000);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ctx_tai_khoan_id = NULL;
        RESIGNAL;
    END;

    SET p_dang_ky_id = NULL, p_ket_qua = NULL, p_thong_bao = NULL;

    -- BR01: sinh viên chỉ đăng ký cho chính mình; phòng đào tạo/quản trị được đăng ký hộ
    SELECT vai_tro, sinh_vien_id INTO v_vai_tro, v_tk_sv FROM tai_khoan
     WHERE tai_khoan_id = p_tai_khoan_id AND trang_thai = 'HOAT_DONG';
    IF v_vai_tro IS NULL OR v_vai_tro = 'GIANG_VIEN'
       OR (v_vai_tro = 'SINH_VIEN' AND NOT (v_tk_sv <=> p_sinh_vien_id)) THEN
        SET p_ket_qua = 'LOI_BR01_KHONG_CO_QUYEN', p_thong_bao = 'Tài khoản không có quyền đăng ký cho sinh viên này';
        LEAVE proc;
    END IF;

    SET @ctx_tai_khoan_id = p_tai_khoan_id;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    START TRANSACTION;

    -- Khóa dòng sinh viên: tuần tự hóa các yêu cầu đồng thời của CÙNG một sinh viên (BR07, BR10, BR16)
    SELECT s.trang_thai, c.nganh_id, c.nam_nhap_hoc INTO v_sv_tt, v_nganh_id, v_khoa_hoc
      FROM sinh_vien s JOIN lop_hanh_chinh c ON c.lop_id = s.lop_id
     WHERE s.sinh_vien_id = p_sinh_vien_id
       FOR UPDATE OF s;
    IF v_sv_tt IS NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_KHONG_TON_TAI', p_thong_bao = 'Sinh viên không tồn tại';
        LEAVE proc;
    END IF;

    -- BR16: khóa chống gửi lặp đã được xử lý trước đó?
    IF p_idempotency_key IS NOT NULL THEN
        SELECT dang_ky_id, sinh_vien_id, lop_hp_id INTO p_dang_ky_id, v_idem_sv, v_idem_lop
          FROM dang_ky WHERE idempotency_key = p_idempotency_key;
        IF p_dang_ky_id IS NOT NULL THEN
            COMMIT;
            IF v_idem_sv = p_sinh_vien_id AND v_idem_lop = p_lop_hp_id THEN
                SET p_ket_qua = 'DA_XU_LY', p_thong_bao = 'Yêu cầu này đã được xử lý trước đó (Idempotency-Key)';
            ELSE
                SET p_dang_ky_id = NULL,
                    p_ket_qua = 'LOI_BR16_KHOA_TRUNG', p_thong_bao = 'Idempotency-Key đã dùng cho một yêu cầu khác';
            END IF;
            LEAVE proc;
        END IF;
    END IF;

    -- BR04: trạng thái và lệnh khóa đăng ký
    IF v_sv_tt <> 'DANG_HOC' THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR04_TRANG_THAI', p_thong_bao = CONCAT('Sinh viên đang ở trạng thái ', v_sv_tt);
        LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM student_holds h
                WHERE h.sinh_vien_id = p_sinh_vien_id AND h.bat_dau <= v_now AND h.thoi_gian_go IS NULL
                  AND (h.ket_thuc IS NULL OR h.ket_thuc > v_now)) THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR04_BI_KHOA', p_thong_bao = 'Sinh viên đang bị khóa đăng ký (student_holds)';
        LEAVE proc;
    END IF;

    -- Khóa dòng lớp học phần: các sinh viên tranh cùng lớp sẽ xếp hàng tại đây (BR08)
    SELECT l.hoc_ky_id, l.hoc_phan_id, l.trang_thai, l.si_so_toi_da, l.si_so_hien_tai, hp.so_tin_chi,
           h.trang_thai, h.ngay_bat_dau, h.tin_chi_toi_da
      INTO v_hk_id, v_hp_id, v_lop_tt, v_toi_da, v_hien_tai, v_tc, v_hk_tt, v_hk_bd, v_tc_max
      FROM lop_hoc_phan l
      JOIN hoc_phan hp ON hp.hoc_phan_id = l.hoc_phan_id
      JOIN hoc_ky h    ON h.hoc_ky_id = l.hoc_ky_id
     WHERE l.lop_hp_id = p_lop_hp_id
       FOR UPDATE OF l;
    IF v_hk_id IS NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_KHONG_TON_TAI', p_thong_bao = 'Lớp học phần không tồn tại';
        LEAVE proc;
    END IF;

    -- BR03: học kỳ đang mở đăng ký và đang trong đợt của khóa sinh viên (ưu tiên đợt riêng của khóa)
    SELECT t.dot_id INTO v_dot_id
      FROM dot_dang_ky t
     WHERE t.hoc_ky_id = v_hk_id AND v_now BETWEEN t.bat_dau AND t.ket_thuc
       AND (t.khoa_ap_dung = v_khoa_hoc OR t.khoa_ap_dung IS NULL)
     ORDER BY t.khoa_ap_dung IS NULL, t.bat_dau
     LIMIT 1;
    IF v_hk_tt NOT IN ('MO_DANG_KY', 'DANG_HOC') OR v_dot_id IS NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR03_NGOAI_DOT', p_thong_bao = 'Không trong đợt đăng ký của khóa sinh viên';
        LEAVE proc;
    END IF;
    IF v_lop_tt NOT IN ('MO_DANG_KY', 'DA_KHOA_DK') THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_LOP_KHONG_MO', p_thong_bao = 'Lớp học phần không mở đăng ký';
        LEAVE proc;
    END IF;

    -- Lượt cũ của chính lớp này (đăng ký lại sau khi hủy dùng lại dòng cũ do UNIQUE(sinh_vien_id, lop_hp_id))
    SELECT dang_ky_id, trang_thai INTO v_cu_id, v_cu_tt
      FROM dang_ky WHERE sinh_vien_id = p_sinh_vien_id AND lop_hp_id = p_lop_hp_id
       FOR UPDATE;
    IF v_cu_tt = 'DA_DANG_KY' THEN
        ROLLBACK;
        SET p_dang_ky_id = v_cu_id, p_ket_qua = 'LOI_DA_DANG_KY', p_thong_bao = 'Sinh viên đã đăng ký lớp này';
        LEAVE proc;
    END IF;

    -- BR05: học phần thuộc CTĐT của ngành và chưa ĐẠT ở kỳ trước
    IF NOT EXISTS (SELECT 1 FROM chuong_trinh_dao_tao WHERE nganh_id = v_nganh_id AND hoc_phan_id = v_hp_id) THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR05_NGOAI_CTDT', p_thong_bao = 'Học phần không thuộc chương trình đào tạo của ngành';
        LEAVE proc;
    END IF;
    IF EXISTS (SELECT 1 FROM dang_ky d
                 JOIN lop_hoc_phan l    ON l.lop_hp_id = d.lop_hp_id
                 JOIN hoc_ky h          ON h.hoc_ky_id = l.hoc_ky_id
                 JOIN hoc_phan hp       ON hp.hoc_phan_id = l.hoc_phan_id
                 JOIN ket_qua_hoc_tap k ON k.dang_ky_id = d.dang_ky_id
                WHERE d.sinh_vien_id = p_sinh_vien_id AND l.hoc_phan_id = v_hp_id AND d.trang_thai = 'DA_DANG_KY'
                  AND h.ngay_bat_dau < v_hk_bd AND l.diem_cong_bo_luc IS NOT NULL AND k.diem_thi IS NOT NULL
                  AND ROUND(k.diem_qua_trinh * hp.ty_le_qua_trinh + k.diem_thi * (1 - hp.ty_le_qua_trinh), 1) >= 4.0) THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR05_DA_DAT', p_thong_bao = 'Sinh viên đã đạt học phần này ở kỳ trước';
        LEAVE proc;
    END IF;

    -- BR07: tối đa một đăng ký hiệu lực cho cùng môn trong học kỳ
    IF EXISTS (SELECT 1 FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                WHERE d.sinh_vien_id = p_sinh_vien_id AND d.trang_thai = 'DA_DANG_KY'
                  AND l.hoc_ky_id = v_hk_id AND l.hoc_phan_id = v_hp_id) THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR07_TRUNG_MON', p_thong_bao = 'Đã đăng ký một nhóm khác của học phần này trong học kỳ';
        LEAVE proc;
    END IF;

    -- BR06: điều kiện tiên quyết / học trước / song hành
    SET v_thieu = fn_check_prerequisites(p_sinh_vien_id, p_lop_hp_id);
    IF v_thieu IS NOT NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR06_TIEN_QUYET', p_thong_bao = LEFT(CONCAT('Chưa đủ điều kiện: ', v_thieu), 255);
        LEAVE proc;
    END IF;

    -- BR09: trùng lịch
    IF fn_has_time_conflict(p_sinh_vien_id, p_lop_hp_id) = 1 THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR09_TRUNG_LICH', p_thong_bao = 'Trùng lịch với lớp đã đăng ký';
        LEAVE proc;
    END IF;

    -- BR10: giới hạn tín chỉ của học kỳ
    SELECT COALESCE(SUM(hp.so_tin_chi), 0) INTO v_tong_tc
      FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
      JOIN hoc_phan hp ON hp.hoc_phan_id = l.hoc_phan_id
     WHERE d.sinh_vien_id = p_sinh_vien_id AND d.trang_thai = 'DA_DANG_KY' AND l.hoc_ky_id = v_hk_id;
    IF v_tong_tc + v_tc > v_tc_max THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR10_VUOT_TIN_CHI',
            p_thong_bao = CONCAT('Vượt giới hạn ', v_tc_max, ' tín chỉ (đã có ', v_tong_tc, ', thêm ', v_tc, ')');
        LEAVE proc;
    END IF;

    -- BR08: còn chỗ (đọc dưới khóa FOR UPDATE nên không thể bán vượt)
    IF v_lop_tt = 'DA_KHOA_DK' OR v_hien_tai >= v_toi_da THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR08_HET_CHO', p_thong_bao = 'Lớp đã hết chỗ';
        LEAVE proc;
    END IF;

    -- Ghi nhận: trigger trg_dk_ai/trg_dk_au tăng si_so_hien_tai và ghi audit_logs trong cùng giao dịch
    IF v_cu_id IS NULL THEN
        INSERT INTO dang_ky (sinh_vien_id, lop_hp_id, dot_id, thoi_gian_dang_ky, trang_thai, idempotency_key)
        VALUES (p_sinh_vien_id, p_lop_hp_id, v_dot_id, v_now, 'DA_DANG_KY', p_idempotency_key);
        SET p_dang_ky_id = LAST_INSERT_ID();
    ELSE
        UPDATE dang_ky
           SET trang_thai = 'DA_DANG_KY', thoi_gian_huy = NULL, ly_do_huy = NULL,
               dot_id = v_dot_id, thoi_gian_dang_ky = v_now, idempotency_key = p_idempotency_key
         WHERE dang_ky_id = v_cu_id;
        SET p_dang_ky_id = v_cu_id;
    END IF;

    COMMIT;
    SET @ctx_tai_khoan_id = NULL;
    SET p_ket_qua = 'THANH_CONG', p_thong_bao = 'Đăng ký thành công';
END$$

-- =============================================================================
-- 2) sp_drop_course — UC13 (BR11)
-- =============================================================================
CREATE PROCEDURE sp_drop_course(
    IN  p_dang_ky_id   BIGINT UNSIGNED,
    IN  p_ly_do        VARCHAR(255),
    IN  p_tai_khoan_id INT UNSIGNED,
    OUT p_ket_qua      VARCHAR(40),
    OUT p_thong_bao    VARCHAR(255))
SQL SECURITY DEFINER
COMMENT 'UC13: hủy đăng ký trước hạn hủy, khi lớp chưa có điểm (BR11)'
proc: BEGIN
    DECLARE v_now      DATETIME DEFAULT COALESCE(@ctx_thoi_diem, NOW());
    DECLARE v_sv_id    INT UNSIGNED;
    DECLARE v_lop_id   INT UNSIGNED;
    DECLARE v_tt       VARCHAR(10);
    DECLARE v_tg_dk    DATETIME;
    DECLARE v_han_huy  DATETIME;
    DECLARE v_cong_bo  DATETIME;
    DECLARE v_vai_tro  VARCHAR(15);
    DECLARE v_tk_sv    INT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ctx_tai_khoan_id = NULL;
        RESIGNAL;
    END;

    SET p_ket_qua = NULL, p_thong_bao = NULL;
    SELECT sinh_vien_id, lop_hp_id INTO v_sv_id, v_lop_id FROM dang_ky WHERE dang_ky_id = p_dang_ky_id;
    IF v_sv_id IS NULL THEN
        SET p_ket_qua = 'LOI_KHONG_TON_TAI', p_thong_bao = 'Lượt đăng ký không tồn tại';
        LEAVE proc;
    END IF;

    SELECT vai_tro, sinh_vien_id INTO v_vai_tro, v_tk_sv FROM tai_khoan
     WHERE tai_khoan_id = p_tai_khoan_id AND trang_thai = 'HOAT_DONG';
    IF v_vai_tro IS NULL OR v_vai_tro = 'GIANG_VIEN'
       OR (v_vai_tro = 'SINH_VIEN' AND NOT (v_tk_sv <=> v_sv_id)) THEN
        SET p_ket_qua = 'LOI_BR01_KHONG_CO_QUYEN', p_thong_bao = 'Tài khoản không có quyền hủy lượt đăng ký này';
        LEAVE proc;
    END IF;

    SET @ctx_tai_khoan_id = p_tai_khoan_id;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    START TRANSACTION;
    -- cùng thứ tự khóa với sp_register_course: sinh_vien → lop_hoc_phan → dang_ky
    SELECT sinh_vien_id INTO v_sv_id FROM sinh_vien WHERE sinh_vien_id = v_sv_id FOR UPDATE;
    SELECT l.diem_cong_bo_luc, h.han_huy_dang_ky INTO v_cong_bo, v_han_huy
      FROM lop_hoc_phan l JOIN hoc_ky h ON h.hoc_ky_id = l.hoc_ky_id
     WHERE l.lop_hp_id = v_lop_id
       FOR UPDATE OF l;
    SELECT trang_thai, thoi_gian_dang_ky INTO v_tt, v_tg_dk FROM dang_ky WHERE dang_ky_id = p_dang_ky_id FOR UPDATE;

    IF v_tt = 'DA_HUY' THEN                           -- BR11: hủy lặp không giảm sĩ số thêm
        COMMIT;
        SET @ctx_tai_khoan_id = NULL;
        SET p_ket_qua = 'DA_XU_LY', p_thong_bao = 'Lượt đăng ký đã được hủy trước đó';
        LEAVE proc;
    END IF;
    IF v_now > v_han_huy THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR11_QUA_HAN', p_thong_bao = CONCAT('Đã quá hạn hủy (', DATE_FORMAT(v_han_huy, '%d/%m/%Y %H:%i'), ')');
        LEAVE proc;
    END IF;
    IF v_cong_bo IS NOT NULL OR EXISTS (
           SELECT 1 FROM ket_qua_hoc_tap k JOIN dang_ky d ON d.dang_ky_id = k.dang_ky_id
            WHERE d.lop_hp_id = v_lop_id AND (k.diem_qua_trinh IS NOT NULL OR k.diem_thi IS NOT NULL)) THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR11_LOP_DA_CO_DIEM', p_thong_bao = 'Lớp đã có điểm, không thể hủy đăng ký';
        LEAVE proc;
    END IF;

    UPDATE dang_ky
       SET trang_thai = 'DA_HUY', thoi_gian_huy = GREATEST(v_now, v_tg_dk),
           ly_do_huy = COALESCE(NULLIF(TRIM(p_ly_do), ''), 'Sinh viên tự hủy')
     WHERE dang_ky_id = p_dang_ky_id;                -- trigger trg_dk_au: si_so_hien_tai - 1, ghi audit
    COMMIT;
    SET @ctx_tai_khoan_id = NULL;
    SET p_ket_qua = 'THANH_CONG', p_thong_bao = 'Hủy đăng ký thành công';
END$$

-- =============================================================================
-- 3) sp_publish_grades — UC17 (BR13, BR14)
-- =============================================================================
CREATE PROCEDURE sp_publish_grades(
    IN  p_lop_hp_id    INT UNSIGNED,
    IN  p_tai_khoan_id INT UNSIGNED,
    OUT p_ket_qua      VARCHAR(40),
    OUT p_thong_bao    VARCHAR(255))
SQL SECURITY DEFINER
COMMENT 'UC17: GV phụ trách công bố điểm lớp; sau công bố điểm bị khóa'
proc: BEGIN
    DECLARE v_now     DATETIME DEFAULT COALESCE(@ctx_thoi_diem, NOW());
    DECLARE v_gv_lop  INT UNSIGNED;
    DECLARE v_cong_bo DATETIME;
    DECLARE v_hk_tt   VARCHAR(12);
    DECLARE v_vai_tro VARCHAR(15);
    DECLARE v_gv_tk   INT UNSIGNED;
    DECLARE v_thieu   INT;
    DECLARE v_so_sv   INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ctx_tai_khoan_id = NULL;
        RESIGNAL;
    END;

    SET p_ket_qua = NULL, p_thong_bao = NULL;
    SELECT vai_tro, giang_vien_id INTO v_vai_tro, v_gv_tk FROM tai_khoan
     WHERE tai_khoan_id = p_tai_khoan_id AND trang_thai = 'HOAT_DONG';

    SET @ctx_tai_khoan_id = p_tai_khoan_id;
    START TRANSACTION;
    SELECT l.giang_vien_id, l.diem_cong_bo_luc, h.trang_thai INTO v_gv_lop, v_cong_bo, v_hk_tt
      FROM lop_hoc_phan l JOIN hoc_ky h ON h.hoc_ky_id = l.hoc_ky_id
     WHERE l.lop_hp_id = p_lop_hp_id
       FOR UPDATE OF l;
    IF v_hk_tt IS NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_KHONG_TON_TAI', p_thong_bao = 'Lớp học phần không tồn tại';
        LEAVE proc;
    END IF;
    IF NOT (v_vai_tro = 'GIANG_VIEN' AND v_gv_tk <=> v_gv_lop) THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR13_KHONG_PHU_TRACH', p_thong_bao = 'Chỉ giảng viên phụ trách lớp mới được công bố điểm';
        LEAVE proc;
    END IF;
    IF v_cong_bo IS NOT NULL THEN
        COMMIT;
        SET @ctx_tai_khoan_id = NULL;
        SET p_ket_qua = 'DA_XU_LY', p_thong_bao = CONCAT('Điểm đã công bố lúc ', DATE_FORMAT(v_cong_bo, '%d/%m/%Y %H:%i'));
        LEAVE proc;
    END IF;
    IF v_hk_tt = 'DA_CHOT' THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_UC20_DA_CHOT', p_thong_bao = 'Học kỳ đã chốt';
        LEAVE proc;
    END IF;

    SELECT COUNT(*), SUM(k.dang_ky_id IS NULL OR k.diem_qua_trinh IS NULL OR k.diem_thi IS NULL)
      INTO v_so_sv, v_thieu
      FROM dang_ky d LEFT JOIN ket_qua_hoc_tap k ON k.dang_ky_id = d.dang_ky_id
     WHERE d.lop_hp_id = p_lop_hp_id AND d.trang_thai = 'DA_DANG_KY';
    IF v_so_sv = 0 OR v_thieu > 0 THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_THIEU_DIEM',
            p_thong_bao = IF(v_so_sv = 0, 'Lớp không có sinh viên', CONCAT('Còn ', v_thieu, '/', v_so_sv, ' sinh viên chưa đủ điểm QT và điểm thi'));
        LEAVE proc;
    END IF;

    UPDATE lop_hoc_phan SET diem_cong_bo_luc = v_now WHERE lop_hp_id = p_lop_hp_id;   -- trigger ghi CONG_BO_DIEM
    COMMIT;
    SET @ctx_tai_khoan_id = NULL;
    SET p_ket_qua = 'THANH_CONG', p_thong_bao = CONCAT('Đã công bố điểm cho ', v_so_sv, ' sinh viên');
END$$

-- =============================================================================
-- 4) sp_adjust_grade — UC19 (BR14): chỉ phòng đào tạo, bắt buộc lý do, ghi audit_logs
-- =============================================================================
CREATE PROCEDURE sp_adjust_grade(
    IN  p_dang_ky_id     BIGINT UNSIGNED,
    IN  p_diem_qua_trinh DECIMAL(4,2),
    IN  p_diem_thi       DECIMAL(4,2),
    IN  p_ly_do          VARCHAR(255),
    IN  p_tai_khoan_id   INT UNSIGNED,
    OUT p_ket_qua        VARCHAR(40),
    OUT p_thong_bao      VARCHAR(255))
SQL SECURITY DEFINER
COMMENT 'UC19: sửa điểm sau công bố qua thủ tục có lý do (BR14)'
proc: BEGIN
    DECLARE v_vai_tro VARCHAR(15);
    DECLARE v_cong_bo DATETIME;
    DECLARE v_lop_id  INT UNSIGNED;
    DECLARE v_qt_cu   DECIMAL(4,2);
    DECLARE v_thi_cu  DECIMAL(4,2);
    DECLARE v_co_kq   TINYINT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ctx_cho_phep_sua_diem = NULL, @ctx_ly_do = NULL, @ctx_tai_khoan_id = NULL;
        RESIGNAL;
    END;

    SET p_ket_qua = NULL, p_thong_bao = NULL;
    SELECT vai_tro INTO v_vai_tro FROM tai_khoan WHERE tai_khoan_id = p_tai_khoan_id AND trang_thai = 'HOAT_DONG';
    IF NOT (v_vai_tro <=> 'PHONG_DAO_TAO') THEN
        SET p_ket_qua = 'LOI_BR01_KHONG_CO_QUYEN', p_thong_bao = 'Chỉ cán bộ phòng đào tạo được điều chỉnh điểm sau công bố';
        LEAVE proc;
    END IF;
    IF p_ly_do IS NULL OR CHAR_LENGTH(TRIM(p_ly_do)) < 5 THEN
        SET p_ket_qua = 'LOI_BR14_THIEU_LY_DO', p_thong_bao = 'Phải nhập lý do điều chỉnh (tối thiểu 5 ký tự)';
        LEAVE proc;
    END IF;
    IF p_diem_qua_trinh IS NULL OR p_diem_thi IS NULL
       OR p_diem_qua_trinh NOT BETWEEN 0 AND 10 OR p_diem_thi NOT BETWEEN 0 AND 10 THEN
        SET p_ket_qua = 'LOI_BR13_DIEM_KHONG_HOP_LE', p_thong_bao = 'Điểm phải nằm trong thang 0–10';
        LEAVE proc;
    END IF;

    START TRANSACTION;
    SELECT d.lop_hp_id INTO v_lop_id FROM dang_ky d WHERE d.dang_ky_id = p_dang_ky_id AND d.trang_thai = 'DA_DANG_KY';
    SELECT diem_cong_bo_luc INTO v_cong_bo FROM lop_hoc_phan WHERE lop_hp_id = v_lop_id FOR UPDATE;
    SELECT 1, diem_qua_trinh, diem_thi INTO v_co_kq, v_qt_cu, v_thi_cu
      FROM ket_qua_hoc_tap WHERE dang_ky_id = p_dang_ky_id FOR UPDATE;
    IF v_lop_id IS NULL OR v_co_kq = 0 THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_KHONG_TON_TAI', p_thong_bao = 'Không tìm thấy kết quả của lượt đăng ký hiệu lực này';
        LEAVE proc;
    END IF;
    IF v_cong_bo IS NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_BR14_CHUA_CONG_BO', p_thong_bao = 'Điểm chưa công bố – giảng viên sửa trực tiếp (UC16)';
        LEAVE proc;
    END IF;
    IF v_qt_cu <=> p_diem_qua_trinh AND v_thi_cu <=> p_diem_thi THEN
        COMMIT;
        SET p_ket_qua = 'DA_XU_LY', p_thong_bao = 'Điểm mới giống điểm hiện tại, không thay đổi';
        LEAVE proc;
    END IF;

    -- Mở khóa có kiểm soát cho đúng câu lệnh UPDATE này; trigger trg_kq_au ghi SUA_DIEM_SAU_CONG_BO + lý do
    SET @ctx_tai_khoan_id = p_tai_khoan_id, @ctx_ly_do = TRIM(p_ly_do), @ctx_cho_phep_sua_diem = 1;
    UPDATE ket_qua_hoc_tap
       SET diem_qua_trinh = p_diem_qua_trinh, diem_thi = p_diem_thi,
           ghi_chu = LEFT(CONCAT('Điều chỉnh sau công bố: ', TRIM(p_ly_do)), 255)
     WHERE dang_ky_id = p_dang_ky_id;
    SET @ctx_cho_phep_sua_diem = NULL, @ctx_ly_do = NULL, @ctx_tai_khoan_id = NULL;
    COMMIT;
    SET p_ket_qua = 'THANH_CONG',
        p_thong_bao = CONCAT('Đã điều chỉnh: QT ', v_qt_cu, '→', p_diem_qua_trinh, ', thi ', v_thi_cu, '→', p_diem_thi);
END$$

-- =============================================================================
-- 5) sp_close_term — UC20: chốt học kỳ & tổng hợp GPA (BR15)
--    Điều kiện: học kỳ đang ở trạng thái DANG_HOC và mọi lớp có sinh viên đã công bố điểm.
--    Kết quả: hoc_ky.trang_thai = DA_CHOT, các lớp → KET_THUC; trả về 1 result set tổng hợp GPA
--    (GPA học kỳ và GPA tích lũy đến hết học kỳ, dùng fn_gpa).
-- =============================================================================
CREATE PROCEDURE sp_close_term(
    IN  p_hoc_ky_id    INT UNSIGNED,
    IN  p_tai_khoan_id INT UNSIGNED,
    OUT p_ket_qua      VARCHAR(40),
    OUT p_thong_bao    VARCHAR(255))
SQL SECURITY DEFINER
COMMENT 'UC20: chốt học kỳ và trả bảng tổng hợp GPA'
proc: BEGIN
    DECLARE v_vai_tro VARCHAR(15);
    DECLARE v_tt      VARCHAR(12);
    DECLARE v_chua    INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ctx_tai_khoan_id = NULL;
        RESIGNAL;
    END;

    SET p_ket_qua = NULL, p_thong_bao = NULL;
    SELECT vai_tro INTO v_vai_tro FROM tai_khoan WHERE tai_khoan_id = p_tai_khoan_id AND trang_thai = 'HOAT_DONG';
    IF NOT (v_vai_tro <=> 'PHONG_DAO_TAO') THEN
        SET p_ket_qua = 'LOI_BR01_KHONG_CO_QUYEN', p_thong_bao = 'Chỉ cán bộ phòng đào tạo được chốt học kỳ';
        LEAVE proc;
    END IF;

    SET @ctx_tai_khoan_id = p_tai_khoan_id;
    START TRANSACTION;
    SELECT trang_thai INTO v_tt FROM hoc_ky WHERE hoc_ky_id = p_hoc_ky_id FOR UPDATE;
    IF v_tt IS NULL THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_KHONG_TON_TAI', p_thong_bao = 'Học kỳ không tồn tại';
        LEAVE proc;
    END IF;
    IF v_tt = 'DA_CHOT' THEN
        COMMIT;
        SET @ctx_tai_khoan_id = NULL;
        SET p_ket_qua = 'DA_XU_LY', p_thong_bao = 'Học kỳ đã được chốt trước đó';
        LEAVE proc;
    END IF;
    IF v_tt <> 'DANG_HOC' THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_UC20_SAI_TRANG_THAI', p_thong_bao = CONCAT('Chỉ chốt học kỳ đang học (hiện tại: ', v_tt, ')');
        LEAVE proc;
    END IF;

    SELECT COUNT(*) INTO v_chua
      FROM lop_hoc_phan l
     WHERE l.hoc_ky_id = p_hoc_ky_id AND l.trang_thai <> 'HUY' AND l.diem_cong_bo_luc IS NULL
       AND EXISTS (SELECT 1 FROM dang_ky d WHERE d.lop_hp_id = l.lop_hp_id AND d.trang_thai = 'DA_DANG_KY');
    IF v_chua > 0 THEN
        ROLLBACK;
        SET p_ket_qua = 'LOI_UC20_CON_LOP_CHUA_CONG_BO', p_thong_bao = CONCAT('Còn ', v_chua, ' lớp chưa công bố điểm');
        LEAVE proc;
    END IF;

    UPDATE lop_hoc_phan SET trang_thai = 'KET_THUC' WHERE hoc_ky_id = p_hoc_ky_id AND trang_thai <> 'HUY';
    UPDATE hoc_ky SET trang_thai = 'DA_CHOT' WHERE hoc_ky_id = p_hoc_ky_id;   -- trigger ghi CHOT_HOC_KY
    COMMIT;
    SET @ctx_tai_khoan_id = NULL;
    SET p_ket_qua = 'THANH_CONG', p_thong_bao = 'Đã chốt học kỳ';

    -- Bảng tổng hợp GPA của học kỳ vừa chốt (trả về cho màn hình UC20)
    WITH ky AS (
        SELECT d.sinh_vien_id, l.hoc_phan_id, hp.so_tin_chi,
               ROUND(k.diem_qua_trinh * hp.ty_le_qua_trinh + k.diem_thi * (1 - hp.ty_le_qua_trinh), 1) AS diem_10
          FROM dang_ky d
          JOIN lop_hoc_phan l    ON l.lop_hp_id = d.lop_hp_id
          JOIN hoc_phan hp       ON hp.hoc_phan_id = l.hoc_phan_id
          JOIN ket_qua_hoc_tap k ON k.dang_ky_id = d.dang_ky_id
         WHERE l.hoc_ky_id = p_hoc_ky_id AND d.trang_thai = 'DA_DANG_KY'
           AND k.diem_thi IS NOT NULL AND hp.ma_hp NOT LIKE 'PE%'
    )
    SELECT sv.ma_sv, CONCAT(sv.ho_dem, ' ', sv.ten) AS ho_ten, lhc.ma_lop,
           SUM(ky.so_tin_chi) AS tc_dang_ky_ky,
           SUM(IF(ky.diem_10 >= 4.0, ky.so_tin_chi, 0)) AS tc_dat_ky,
           ROUND(SUM(ky.so_tin_chi * CASE WHEN ky.diem_10 >= 8.5 THEN 4.0 WHEN ky.diem_10 >= 8.0 THEN 3.5
                                          WHEN ky.diem_10 >= 7.0 THEN 3.0 WHEN ky.diem_10 >= 6.5 THEN 2.5
                                          WHEN ky.diem_10 >= 5.5 THEN 2.0 WHEN ky.diem_10 >= 5.0 THEN 1.5
                                          WHEN ky.diem_10 >= 4.0 THEN 1.0 ELSE 0 END) / SUM(ky.so_tin_chi), 2) AS gpa_hoc_ky,
           fn_gpa(sv.sinh_vien_id, p_hoc_ky_id) AS gpa_tich_luy
      FROM ky
      JOIN sinh_vien sv       ON sv.sinh_vien_id = ky.sinh_vien_id
      JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id
     GROUP BY sv.sinh_vien_id, sv.ma_sv, sv.ho_dem, sv.ten, lhc.ma_lop
     ORDER BY lhc.ma_lop, gpa_tich_luy DESC, sv.ma_sv;
END$$

DELIMITER ;


-- UC06: chuyển giai đoạn học kỳ. Chỉ phòng đào tạo được phép.
DROP PROCEDURE IF EXISTS sp_set_term_phase;
DELIMITER $$
CREATE PROCEDURE sp_set_term_phase(
    IN p_hoc_ky_id INT UNSIGNED,
    IN p_trang_thai VARCHAR(12),
    IN p_tai_khoan_id INT UNSIGNED,
    OUT p_ket_qua VARCHAR(40),
    OUT p_thong_bao VARCHAR(255))
SQL SECURITY DEFINER
proc: BEGIN
    DECLARE v_role VARCHAR(15) DEFAULT NULL;
    DECLARE v_state VARCHAR(12) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    START TRANSACTION;
    SELECT vai_tro INTO v_role FROM tai_khoan
      WHERE tai_khoan_id=p_tai_khoan_id AND trang_thai='HOAT_DONG';
    IF v_role IS NULL OR v_role<>'PHONG_DAO_TAO' THEN
        ROLLBACK;
        SET p_ket_qua='LOI_BR01_KHONG_CO_QUYEN', p_thong_bao='Chỉ phòng đào tạo được chuyển giai đoạn học kỳ';
        LEAVE proc;
    END IF;
    SELECT trang_thai INTO v_state FROM hoc_ky WHERE hoc_ky_id=p_hoc_ky_id FOR UPDATE;
    IF v_state IS NULL THEN
        ROLLBACK;
        SET p_ket_qua='LOI_KHONG_TON_TAI',p_thong_bao='Không tìm thấy học kỳ';
        LEAVE proc;
    END IF;
    IF v_state=p_trang_thai AND v_state IN ('MO_DANG_KY','DANG_HOC') THEN
        COMMIT;
        SET p_ket_qua='DA_XU_LY',p_thong_bao='Học kỳ đã ở trạng thái này';
        LEAVE proc;
    END IF;
    IF NOT ((v_state='CHUAN_BI' AND p_trang_thai='MO_DANG_KY') OR
            (v_state='MO_DANG_KY' AND p_trang_thai='DANG_HOC')) OR p_trang_thai IS NULL THEN
        ROLLBACK;
        SET p_ket_qua='LOI_UC06_SAI_TRANG_THAI',p_thong_bao='Chỉ chuyển CHUAN_BI → MO_DANG_KY → DANG_HOC';
        LEAVE proc;
    END IF;
    UPDATE hoc_ky SET trang_thai=p_trang_thai WHERE hoc_ky_id=p_hoc_ky_id;
    INSERT INTO audit_logs(tai_khoan_id,hanh_dong,bang_tac_dong,khoa_ban_ghi,du_lieu_cu,du_lieu_moi,ly_do)
    VALUES(p_tai_khoan_id,'KHAC','hoc_ky',p_hoc_ky_id,JSON_OBJECT('trang_thai',v_state),JSON_OBJECT('trang_thai',p_trang_thai),'Chuyển giai đoạn học kỳ');
    COMMIT;
    SET p_ket_qua='THANH_CONG',p_thong_bao=CONCAT('Đã chuyển học kỳ sang ',p_trang_thai);
END$$
DELIMITER ;

SELECT ROUTINE_NAME AS thu_tuc
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE'
ORDER BY ROUTINE_NAME;
