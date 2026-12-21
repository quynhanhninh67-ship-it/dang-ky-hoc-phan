-- =============================================================================
-- database/programmability/triggers.sql — Trigger của CSDL dang_ky_hoc_phan
-- Người thực hiện : Lê Duy Anh (DBA) · Đề tài DT04 · MySQL 8.0.16+
-- Chạy SAU functions.sql (trigger gọi fn_would_create_cycle, fn_has_time_conflict).
--
-- Nhóm trigger theo yêu cầu:
--   (1) Chặn chu trình tiên quyết ........ hoc_phan_dieu_kien            (BR06)
--   (2) Chặn trùng lịch .................. lich_hoc, lop_hoc_phan (phòng/GV – BR12), dang_ky (SV – BR09)
--   (3) Khóa điểm sau công bố ............ ket_qua_hoc_tap, lop_hoc_phan  (BR14)
--   (4) Ghi audit_logs ................... dang_ky, ket_qua_hoc_tap, lop_hoc_phan, student_holds, hoc_ky
--   Bổ sung: bộ đếm sĩ số (BR08, BR11), một đăng ký hiệu lực/môn/kỳ (BR07), GV chỉ nhập điểm lớp mình
--   (BR13), cấm xóa vật lý dữ liệu lịch sử & nhật ký chỉ-thêm (BR17).
--
-- Biến phiên (session context) do ứng dụng / thủ tục đặt trước khi thao tác:
--   @ctx_tai_khoan_id       tài khoản đang thao tác (ghi vào audit_logs, kiểm tra BR13)
--   @ctx_ip                 địa chỉ IP máy khách (ghi vào audit_logs)
--   @ctx_ly_do              lý do thao tác (bắt buộc khi sửa điểm sau công bố)
--   @ctx_cho_phep_sua_diem  = 1 chỉ do sp_adjust_grade đặt, mở khóa điểm đã công bố (BR14)
--   @ctx_nap_du_lieu        = 1 khi nạp dữ liệu hàng loạt (file seed, phục hồi): bỏ qua kiểm tra,
--                           audit và bộ đếm vì dữ liệu nạp vào đã nhất quán sẵn.
-- MESSAGE_TEXT của SIGNAL bắt đầu bằng mã quy tắc (BRxx) để backend Java dễ ánh xạ thông báo.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

DROP TRIGGER IF EXISTS trg_hpdk_bi;
DROP TRIGGER IF EXISTS trg_hpdk_bu;
DROP TRIGGER IF EXISTS trg_lich_hoc_bi;
DROP TRIGGER IF EXISTS trg_lich_hoc_bu;
DROP TRIGGER IF EXISTS trg_lhp_bu;
DROP TRIGGER IF EXISTS trg_lhp_au;
DROP TRIGGER IF EXISTS trg_dk_bi;
DROP TRIGGER IF EXISTS trg_dk_bu;
DROP TRIGGER IF EXISTS trg_dk_ai;
DROP TRIGGER IF EXISTS trg_dk_au;
DROP TRIGGER IF EXISTS trg_dk_bd;
DROP TRIGGER IF EXISTS trg_kq_bi;
DROP TRIGGER IF EXISTS trg_kq_bu;
DROP TRIGGER IF EXISTS trg_kq_ai;
DROP TRIGGER IF EXISTS trg_kq_au;
DROP TRIGGER IF EXISTS trg_kq_bd;
DROP TRIGGER IF EXISTS trg_hold_ai;
DROP TRIGGER IF EXISTS trg_hold_au;
DROP TRIGGER IF EXISTS trg_hold_bd;
DROP TRIGGER IF EXISTS trg_hk_bu;
DROP TRIGGER IF EXISTS trg_hk_au;
DROP TRIGGER IF EXISTS trg_audit_bu;
DROP TRIGGER IF EXISTS trg_audit_bd;

DELIMITER $$

-- =============================================================================
-- (1) CHẶN CHU TRÌNH TIÊN QUYẾT — BR06
-- =============================================================================
CREATE TRIGGER trg_hpdk_bi BEFORE INSERT ON hoc_phan_dieu_kien
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0
       AND fn_would_create_cycle(NEW.hoc_phan_id, NEW.hoc_phan_dk_id) = 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR06: Thêm điều kiện này tạo chu trình tiên quyết';
    END IF;
END$$

CREATE TRIGGER trg_hpdk_bu BEFORE UPDATE ON hoc_phan_dieu_kien
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0
       AND (NEW.hoc_phan_id <> OLD.hoc_phan_id OR NEW.hoc_phan_dk_id <> OLD.hoc_phan_dk_id)
       AND fn_would_create_cycle(NEW.hoc_phan_id, NEW.hoc_phan_dk_id) = 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR06: Sửa điều kiện này tạo chu trình tiên quyết';
    END IF;
END$$

-- =============================================================================
-- (2a) CHẶN TRÙNG LỊCH PHÒNG / GIẢNG VIÊN KHI XẾP LỊCH — BR12
--      Trùng = cùng học kỳ, cùng thứ, khoảng tiết giao nhau và khoảng tuần giao nhau.
-- =============================================================================
CREATE TRIGGER trg_lich_hoc_bi BEFORE INSERT ON lich_hoc
FOR EACH ROW
BEGIN
    DECLARE v_hk INT UNSIGNED;
    DECLARE v_gv INT UNSIGNED;
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        IF (SELECT is_active FROM phong_hoc WHERE phong_id = NEW.phong_id) = FALSE THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Phòng học đã ngừng sử dụng (is_active = FALSE)';
        END IF;
        SELECT hoc_ky_id, giang_vien_id INTO v_hk, v_gv FROM lop_hoc_phan WHERE lop_hp_id = NEW.lop_hp_id;
        IF EXISTS (SELECT 1 FROM lich_hoc y JOIN lop_hoc_phan ly ON ly.lop_hp_id = y.lop_hp_id
                    WHERE ly.hoc_ky_id = v_hk AND y.phong_id = NEW.phong_id AND y.thu = NEW.thu
                      AND y.tiet_bat_dau <= NEW.tiet_bat_dau + NEW.so_tiet - 1
                      AND NEW.tiet_bat_dau <= y.tiet_bat_dau + y.so_tiet - 1
                      AND y.tuan_bat_dau <= NEW.tuan_ket_thuc AND NEW.tuan_bat_dau <= y.tuan_ket_thuc) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR12: Trùng lịch phòng học';
        END IF;
        IF v_gv IS NOT NULL AND EXISTS (
                   SELECT 1 FROM lich_hoc y JOIN lop_hoc_phan ly ON ly.lop_hp_id = y.lop_hp_id
                    WHERE ly.hoc_ky_id = v_hk AND ly.giang_vien_id = v_gv AND y.thu = NEW.thu
                      AND y.tiet_bat_dau <= NEW.tiet_bat_dau + NEW.so_tiet - 1
                      AND NEW.tiet_bat_dau <= y.tiet_bat_dau + y.so_tiet - 1
                      AND y.tuan_bat_dau <= NEW.tuan_ket_thuc AND NEW.tuan_bat_dau <= y.tuan_ket_thuc) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR12: Trùng lịch giảng viên';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_lich_hoc_bu BEFORE UPDATE ON lich_hoc
FOR EACH ROW
BEGIN
    DECLARE v_hk INT UNSIGNED;
    DECLARE v_gv INT UNSIGNED;
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        IF NEW.phong_id <> OLD.phong_id AND (SELECT is_active FROM phong_hoc WHERE phong_id = NEW.phong_id) = FALSE THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Phòng học đã ngừng sử dụng (is_active = FALSE)';
        END IF;
        SELECT hoc_ky_id, giang_vien_id INTO v_hk, v_gv FROM lop_hoc_phan WHERE lop_hp_id = NEW.lop_hp_id;
        IF EXISTS (SELECT 1 FROM lich_hoc y JOIN lop_hoc_phan ly ON ly.lop_hp_id = y.lop_hp_id
                    WHERE ly.hoc_ky_id = v_hk AND y.phong_id = NEW.phong_id AND y.thu = NEW.thu
                      AND NOT (y.lop_hp_id = OLD.lop_hp_id AND y.buoi_so = OLD.buoi_so)
                      AND y.tiet_bat_dau <= NEW.tiet_bat_dau + NEW.so_tiet - 1
                      AND NEW.tiet_bat_dau <= y.tiet_bat_dau + y.so_tiet - 1
                      AND y.tuan_bat_dau <= NEW.tuan_ket_thuc AND NEW.tuan_bat_dau <= y.tuan_ket_thuc) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR12: Trùng lịch phòng học';
        END IF;
        IF v_gv IS NOT NULL AND EXISTS (
                   SELECT 1 FROM lich_hoc y JOIN lop_hoc_phan ly ON ly.lop_hp_id = y.lop_hp_id
                    WHERE ly.hoc_ky_id = v_hk AND ly.giang_vien_id = v_gv AND y.thu = NEW.thu
                      AND NOT (y.lop_hp_id = OLD.lop_hp_id AND y.buoi_so = OLD.buoi_so)
                      AND y.tiet_bat_dau <= NEW.tiet_bat_dau + NEW.so_tiet - 1
                      AND NEW.tiet_bat_dau <= y.tiet_bat_dau + y.so_tiet - 1
                      AND y.tuan_bat_dau <= NEW.tuan_ket_thuc AND NEW.tuan_bat_dau <= y.tuan_ket_thuc) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR12: Trùng lịch giảng viên';
        END IF;
    END IF;
END$$

-- (2b) Đổi giảng viên phụ trách lớp: không được trùng lịch GV (BR12);
-- (3a) không được hủy công bố điểm (BR14)
CREATE TRIGGER trg_lhp_bu BEFORE UPDATE ON lop_hoc_phan
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        IF OLD.diem_cong_bo_luc IS NOT NULL AND (NEW.diem_cong_bo_luc IS NULL OR NEW.diem_cong_bo_luc <> OLD.diem_cong_bo_luc) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR14: Điểm của lớp đã công bố, không thể hủy/sửa thời điểm công bố';
        END IF;
        IF NEW.giang_vien_id IS NOT NULL AND NOT (NEW.giang_vien_id <=> OLD.giang_vien_id) AND EXISTS (
               SELECT 1 FROM lich_hoc x
                 JOIN lich_hoc y      ON y.thu = x.thu
                 JOIN lop_hoc_phan ly ON ly.lop_hp_id = y.lop_hp_id
                WHERE x.lop_hp_id = NEW.lop_hp_id AND ly.lop_hp_id <> NEW.lop_hp_id
                  AND ly.hoc_ky_id = NEW.hoc_ky_id AND ly.giang_vien_id = NEW.giang_vien_id
                  AND x.tiet_bat_dau <= y.tiet_bat_dau + y.so_tiet - 1
                  AND y.tiet_bat_dau <= x.tiet_bat_dau + x.so_tiet - 1
                  AND x.tuan_bat_dau <= y.tuan_ket_thuc AND y.tuan_bat_dau <= x.tuan_ket_thuc) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR12: Giảng viên mới bị trùng lịch';
        END IF;
    END IF;
END$$

-- (4) Ghi nhật ký khi công bố điểm
CREATE TRIGGER trg_lhp_au AFTER UPDATE ON lop_hoc_phan
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND OLD.diem_cong_bo_luc IS NULL AND NEW.diem_cong_bo_luc IS NOT NULL THEN
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (@ctx_tai_khoan_id, 'CONG_BO_DIEM', 'lop_hoc_phan', NEW.lop_hp_id, NULL,
                JSON_OBJECT('diem_cong_bo_luc', DATE_FORMAT(NEW.diem_cong_bo_luc, '%Y-%m-%d %H:%i:%s'),
                            'si_so_hien_tai', NEW.si_so_hien_tai),
                @ctx_ly_do, @ctx_ip);
    END IF;
END$$

-- =============================================================================
-- (2c) ĐĂNG KÝ: một đăng ký hiệu lực/môn/kỳ (BR07), trùng lịch SV (BR09), sức chứa (BR08),
--      bộ đếm sĩ số (BR08, BR11) và nhật ký (BR17)
-- =============================================================================
CREATE TRIGGER trg_dk_bi BEFORE INSERT ON dang_ky
FOR EACH ROW
BEGIN
    DECLARE v_hk INT UNSIGNED;
    DECLARE v_hp INT UNSIGNED;
    DECLARE v_con_cho INT;
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND NEW.trang_thai = 'DA_DANG_KY' THEN
        SELECT hoc_ky_id, hoc_phan_id, CAST(si_so_toi_da AS SIGNED) - CAST(si_so_hien_tai AS SIGNED)
          INTO v_hk, v_hp, v_con_cho
          FROM lop_hoc_phan WHERE lop_hp_id = NEW.lop_hp_id;
        IF (SELECT hoc_ky_id FROM dot_dang_ky WHERE dot_id = NEW.dot_id) <> v_hk THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR03: Đợt đăng ký không thuộc học kỳ của lớp';
        END IF;
        IF EXISTS (SELECT 1 FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                    WHERE d.sinh_vien_id = NEW.sinh_vien_id AND d.trang_thai = 'DA_DANG_KY'
                      AND l.hoc_ky_id = v_hk AND l.hoc_phan_id = v_hp) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR07: Đã có đăng ký hiệu lực cho môn này trong học kỳ';
        END IF;
        IF fn_has_time_conflict(NEW.sinh_vien_id, NEW.lop_hp_id) = 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR09: Trùng lịch với lớp đã đăng ký';
        END IF;
        IF v_con_cho <= 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR08: Lớp đã hết chỗ';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_dk_bu BEFORE UPDATE ON dang_ky
FOR EACH ROW
BEGIN
    DECLARE v_hk INT UNSIGNED;
    DECLARE v_hp INT UNSIGNED;
    DECLARE v_con_cho INT;
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        IF NEW.sinh_vien_id <> OLD.sinh_vien_id OR NEW.lop_hp_id <> OLD.lop_hp_id THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Không được sửa sinh viên/lớp của lượt đăng ký (hãy hủy và đăng ký mới)';
        END IF;
        IF OLD.trang_thai = 'DA_HUY' AND NEW.trang_thai = 'DA_DANG_KY' THEN   -- đăng ký lại sau khi hủy
            SELECT hoc_ky_id, hoc_phan_id, CAST(si_so_toi_da AS SIGNED) - CAST(si_so_hien_tai AS SIGNED)
              INTO v_hk, v_hp, v_con_cho
              FROM lop_hoc_phan WHERE lop_hp_id = NEW.lop_hp_id;
            IF EXISTS (SELECT 1 FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                        WHERE d.sinh_vien_id = NEW.sinh_vien_id AND d.trang_thai = 'DA_DANG_KY'
                          AND d.dang_ky_id <> NEW.dang_ky_id
                          AND l.hoc_ky_id = v_hk AND l.hoc_phan_id = v_hp) THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR07: Đã có đăng ký hiệu lực cho môn này trong học kỳ';
            END IF;
            IF fn_has_time_conflict(NEW.sinh_vien_id, NEW.lop_hp_id) = 1 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR09: Trùng lịch với lớp đã đăng ký';
            END IF;
            IF v_con_cho <= 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR08: Lớp đã hết chỗ';
            END IF;
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_dk_ai AFTER INSERT ON dang_ky
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND NEW.trang_thai = 'DA_DANG_KY' THEN
        UPDATE lop_hoc_phan SET si_so_hien_tai = si_so_hien_tai + 1 WHERE lop_hp_id = NEW.lop_hp_id;
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (@ctx_tai_khoan_id, 'DANG_KY', 'dang_ky', NEW.dang_ky_id, NULL,
                JSON_OBJECT('sinh_vien_id', NEW.sinh_vien_id, 'lop_hp_id', NEW.lop_hp_id,
                            'dot_id', NEW.dot_id, 'idempotency_key', NEW.idempotency_key),
                NULL, @ctx_ip);
    END IF;
END$$

CREATE TRIGGER trg_dk_au AFTER UPDATE ON dang_ky
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND NEW.trang_thai <> OLD.trang_thai THEN
        IF OLD.trang_thai = 'DA_DANG_KY' AND NEW.trang_thai = 'DA_HUY' THEN
            -- BR11: giảm đúng 1; hủy lặp (DA_HUY -> DA_HUY) không lọt vào nhánh này nên không giảm thêm
            UPDATE lop_hoc_phan SET si_so_hien_tai = si_so_hien_tai - 1 WHERE lop_hp_id = NEW.lop_hp_id;
            INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
            VALUES (@ctx_tai_khoan_id, 'HUY_DANG_KY', 'dang_ky', NEW.dang_ky_id,
                    JSON_OBJECT('trang_thai', OLD.trang_thai), JSON_OBJECT('trang_thai', NEW.trang_thai),
                    NEW.ly_do_huy, @ctx_ip);
        ELSEIF OLD.trang_thai = 'DA_HUY' AND NEW.trang_thai = 'DA_DANG_KY' THEN
            UPDATE lop_hoc_phan SET si_so_hien_tai = si_so_hien_tai + 1 WHERE lop_hp_id = NEW.lop_hp_id;
            INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
            VALUES (@ctx_tai_khoan_id, 'DANG_KY', 'dang_ky', NEW.dang_ky_id,
                    JSON_OBJECT('trang_thai', OLD.trang_thai),
                    JSON_OBJECT('trang_thai', NEW.trang_thai, 'idempotency_key', NEW.idempotency_key),
                    'Đăng ký lại sau khi hủy', @ctx_ip);
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_dk_bd BEFORE DELETE ON dang_ky
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Không xóa vật lý lượt đăng ký – hãy dùng sp_drop_course';
END$$

-- =============================================================================
-- (3b) KHÓA ĐIỂM SAU CÔNG BỐ (BR14) + GV chỉ nhập điểm lớp mình (BR13) + nhật ký
-- =============================================================================
CREATE TRIGGER trg_kq_bi BEFORE INSERT ON ket_qua_hoc_tap
FOR EACH ROW
BEGIN
    DECLARE v_cong_bo DATETIME;
    DECLARE v_gv_lop INT UNSIGNED;
    DECLARE v_tt VARCHAR(10);
    DECLARE v_vai_tro VARCHAR(15);
    DECLARE v_gv_tk INT UNSIGNED;
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        SELECT l.diem_cong_bo_luc, l.giang_vien_id, d.trang_thai INTO v_cong_bo, v_gv_lop, v_tt
          FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
         WHERE d.dang_ky_id = NEW.dang_ky_id;
        IF v_tt <> 'DA_DANG_KY' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR13: Chỉ nhập điểm cho lượt đăng ký còn hiệu lực';
        END IF;
        IF v_cong_bo IS NOT NULL AND IFNULL(@ctx_cho_phep_sua_diem, 0) <> 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR14: Điểm lớp đã công bố bị khóa – dùng sp_adjust_grade';
        END IF;
        SELECT vai_tro, giang_vien_id INTO v_vai_tro, v_gv_tk FROM tai_khoan WHERE tai_khoan_id = @ctx_tai_khoan_id;
        IF v_vai_tro = 'SINH_VIEN' OR (v_vai_tro = 'GIANG_VIEN' AND NOT (v_gv_tk <=> v_gv_lop)) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR13: Chỉ giảng viên phụ trách lớp mới được nhập điểm';
        END IF;
        SET NEW.nguoi_nhap_id  = COALESCE(@ctx_tai_khoan_id, NEW.nguoi_nhap_id);
        SET NEW.ngay_nhap_diem = NOW();
    END IF;
END$$

CREATE TRIGGER trg_kq_bu BEFORE UPDATE ON ket_qua_hoc_tap
FOR EACH ROW
BEGIN
    DECLARE v_cong_bo DATETIME;
    DECLARE v_gv_lop INT UNSIGNED;
    DECLARE v_vai_tro VARCHAR(15);
    DECLARE v_gv_tk INT UNSIGNED;
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        IF NEW.dang_ky_id <> OLD.dang_ky_id THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Không được chuyển điểm sang lượt đăng ký khác';
        END IF;
        SELECT l.diem_cong_bo_luc, l.giang_vien_id INTO v_cong_bo, v_gv_lop
          FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
         WHERE d.dang_ky_id = NEW.dang_ky_id;
        IF v_cong_bo IS NOT NULL AND IFNULL(@ctx_cho_phep_sua_diem, 0) <> 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR14: Điểm lớp đã công bố bị khóa – dùng sp_adjust_grade';
        END IF;
        SELECT vai_tro, giang_vien_id INTO v_vai_tro, v_gv_tk FROM tai_khoan WHERE tai_khoan_id = @ctx_tai_khoan_id;
        IF v_vai_tro = 'SINH_VIEN' OR (v_vai_tro = 'GIANG_VIEN' AND NOT (v_gv_tk <=> v_gv_lop)) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR13: Chỉ giảng viên phụ trách lớp mới được nhập điểm';
        END IF;
        SET NEW.nguoi_nhap_id  = COALESCE(@ctx_tai_khoan_id, NEW.nguoi_nhap_id);
        SET NEW.ngay_nhap_diem = NOW();
    END IF;
END$$

CREATE TRIGGER trg_kq_ai AFTER INSERT ON ket_qua_hoc_tap
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (@ctx_tai_khoan_id,
                IF(IFNULL(@ctx_cho_phep_sua_diem, 0) = 1, 'SUA_DIEM_SAU_CONG_BO', 'NHAP_DIEM'),
                'ket_qua_hoc_tap', NEW.dang_ky_id, NULL,
                JSON_OBJECT('diem_qua_trinh', NEW.diem_qua_trinh, 'diem_thi', NEW.diem_thi, 'lan_thi', NEW.lan_thi),
                @ctx_ly_do, @ctx_ip);
    END IF;
END$$

CREATE TRIGGER trg_kq_au AFTER UPDATE ON ket_qua_hoc_tap
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0
       AND NOT (NEW.diem_qua_trinh <=> OLD.diem_qua_trinh AND NEW.diem_thi <=> OLD.diem_thi AND NEW.lan_thi <=> OLD.lan_thi) THEN
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (@ctx_tai_khoan_id,
                IF(IFNULL(@ctx_cho_phep_sua_diem, 0) = 1, 'SUA_DIEM_SAU_CONG_BO', 'NHAP_DIEM'),
                'ket_qua_hoc_tap', NEW.dang_ky_id,
                JSON_OBJECT('diem_qua_trinh', OLD.diem_qua_trinh, 'diem_thi', OLD.diem_thi, 'lan_thi', OLD.lan_thi),
                JSON_OBJECT('diem_qua_trinh', NEW.diem_qua_trinh, 'diem_thi', NEW.diem_thi, 'lan_thi', NEW.lan_thi),
                @ctx_ly_do, @ctx_ip);
    END IF;
END$$

CREATE TRIGGER trg_kq_bd BEFORE DELETE ON ket_qua_hoc_tap
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Không xóa vật lý kết quả học tập';
END$$

-- =============================================================================
-- (4) NHẬT KÝ KHÓA / GỠ KHÓA ĐĂNG KÝ (UC10) — student_holds không được xóa
-- =============================================================================
CREATE TRIGGER trg_hold_ai AFTER INSERT ON student_holds
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 THEN
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (COALESCE(@ctx_tai_khoan_id, NEW.nguoi_tao_id), 'KHOA_DANG_KY', 'student_holds', NEW.hold_id, NULL,
                JSON_OBJECT('sinh_vien_id', NEW.sinh_vien_id, 'loai_khoa', NEW.loai_khoa),
                NEW.ly_do, @ctx_ip);
    END IF;
END$$

CREATE TRIGGER trg_hold_au AFTER UPDATE ON student_holds
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND OLD.thoi_gian_go IS NULL AND NEW.thoi_gian_go IS NOT NULL THEN
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (COALESCE(@ctx_tai_khoan_id, NEW.nguoi_go_id), 'GO_KHOA_DANG_KY', 'student_holds', NEW.hold_id,
                NULL, JSON_OBJECT('thoi_gian_go', DATE_FORMAT(NEW.thoi_gian_go, '%Y-%m-%d %H:%i:%s')),
                @ctx_ly_do, @ctx_ip);
    END IF;
END$$

CREATE TRIGGER trg_hold_bd BEFORE DELETE ON student_holds
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: Không xóa lệnh khóa – hãy gỡ khóa (thoi_gian_go)';
END$$

-- =============================================================================
-- (4) CHỐT HỌC KỲ (UC20): không mở lại học kỳ đã chốt; ghi nhật ký
-- =============================================================================
CREATE TRIGGER trg_hk_bu BEFORE UPDATE ON hoc_ky
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND OLD.trang_thai = 'DA_CHOT' AND NEW.trang_thai <> 'DA_CHOT' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'UC20: Học kỳ đã chốt, không thể mở lại';
    END IF;
END$$

CREATE TRIGGER trg_hk_au AFTER UPDATE ON hoc_ky
FOR EACH ROW
BEGIN
    IF IFNULL(@ctx_nap_du_lieu, 0) = 0 AND NEW.trang_thai = 'DA_CHOT' AND OLD.trang_thai <> 'DA_CHOT' THEN
        INSERT INTO audit_logs (tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi, du_lieu_cu, du_lieu_moi, ly_do, dia_chi_ip)
        VALUES (@ctx_tai_khoan_id, 'CHOT_HOC_KY', 'hoc_ky', NEW.hoc_ky_id,
                JSON_OBJECT('trang_thai', OLD.trang_thai), JSON_OBJECT('trang_thai', NEW.trang_thai),
                @ctx_ly_do, @ctx_ip);
    END IF;
END$$

-- =============================================================================
-- audit_logs CHỈ THÊM (append-only): cấm sửa, cấm xóa — BR14, BR17
-- =============================================================================
CREATE TRIGGER trg_audit_bu BEFORE UPDATE ON audit_logs
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: audit_logs chỉ được thêm, không được sửa';
END$$

CREATE TRIGGER trg_audit_bd BEFORE DELETE ON audit_logs
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR17: audit_logs chỉ được thêm, không được xóa';
END$$

DELIMITER ;

SELECT EVENT_OBJECT_TABLE AS bang, ACTION_TIMING AS thoi_diem, EVENT_MANIPULATION AS su_kien, TRIGGER_NAME AS trigger_name
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()
ORDER BY EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION;

-- UC02: nhật ký tạo tài khoản, thay đổi phân quyền/trạng thái/reset mật khẩu.
DROP TRIGGER IF EXISTS trg_tk_ai_staff;
DROP TRIGGER IF EXISTS trg_tk_au_staff;
DELIMITER $$
CREATE TRIGGER trg_tk_ai_staff AFTER INSERT ON tai_khoan
FOR EACH ROW
BEGIN
    IF @ctx_tai_khoan_id IS NOT NULL AND IFNULL(@ctx_nap_du_lieu,0)=0 THEN
        INSERT INTO audit_logs(tai_khoan_id,hanh_dong,bang_tac_dong,khoa_ban_ghi,du_lieu_moi,ly_do)
        VALUES(@ctx_tai_khoan_id,'PHAN_QUYEN','tai_khoan',NEW.tai_khoan_id,
               JSON_OBJECT('vai_tro',NEW.vai_tro,'trang_thai',NEW.trang_thai),'Tạo tài khoản');
    END IF;
END$$
CREATE TRIGGER trg_tk_au_staff AFTER UPDATE ON tai_khoan
FOR EACH ROW
BEGIN
    IF @ctx_tai_khoan_id IS NOT NULL AND IFNULL(@ctx_nap_du_lieu,0)=0 AND
       (NOT (OLD.vai_tro <=> NEW.vai_tro) OR NOT (OLD.trang_thai <=> NEW.trang_thai)
        OR NOT (OLD.mat_khau_hash <=> NEW.mat_khau_hash) OR NOT (OLD.sinh_vien_id <=> NEW.sinh_vien_id)
        OR NOT (OLD.giang_vien_id <=> NEW.giang_vien_id) OR NOT (OLD.ten_dang_nhap <=> NEW.ten_dang_nhap)
        OR NOT (OLD.ten_hien_thi <=> NEW.ten_hien_thi)) THEN
        INSERT INTO audit_logs(tai_khoan_id,hanh_dong,bang_tac_dong,khoa_ban_ghi,du_lieu_cu,du_lieu_moi,ly_do)
        VALUES(@ctx_tai_khoan_id,'PHAN_QUYEN','tai_khoan',NEW.tai_khoan_id,
               JSON_OBJECT('vai_tro',OLD.vai_tro,'trang_thai',OLD.trang_thai),
               JSON_OBJECT('vai_tro',NEW.vai_tro,'trang_thai',NEW.trang_thai,'doi_mat_khau',NOT (OLD.mat_khau_hash <=> NEW.mat_khau_hash)),
               'Cập nhật tài khoản');
    END IF;
END$$
DELIMITER ;
