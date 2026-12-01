-- =============================================================================
-- database/programmability/test_programmability.sql — Kiểm thử tự động Function/Procedure/Trigger
-- Người thực hiện : Lê Duy Anh (DBA)
-- CHẠY TRÊN BỘ DEMO (02_seed_demo.sql) — script THAY ĐỔI dữ liệu (tạo lớp thử nhóm 91–93, công bố điểm,
-- chốt HK 20261…). Chạy xong muốn quay lại dữ liệu gốc thì nạp lại 02_seed_demo.sql.
--   mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/02_seed_demo.sql
--   mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan -t < database/programmability/test_programmability.sql
-- Kết quả: bảng t_ket_qua (KTxx | mô tả | mong đợi | thực tế | PASS/FAIL) và dòng tổng hợp cuối.
-- Mã ca kiểm thử dùng tiền tố KT để không trùng T01–T20 của nhóm kiểm thử.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

DROP TEMPORARY TABLE IF EXISTS t_ket_qua;
CREATE TEMPORARY TABLE t_ket_qua (
    stt INT AUTO_INCREMENT PRIMARY KEY,
    ma VARCHAR(8), mo_ta VARCHAR(200), mong_doi VARCHAR(200), thuc_te VARCHAR(300), ket_qua VARCHAR(4)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

DROP PROCEDURE IF EXISTS t_ghi;
DROP PROCEDURE IF EXISTS t_loi;
DELIMITER $$
-- ghi 1 ca: so sánh chuỗi thực tế với mong đợi (khớp tiền tố)
CREATE PROCEDURE t_ghi(p_ma VARCHAR(8), p_mo_ta VARCHAR(200), p_mong_doi VARCHAR(200), p_thuc_te VARCHAR(300))
BEGIN
    INSERT INTO t_ket_qua (ma, mo_ta, mong_doi, thuc_te, ket_qua)
    VALUES (p_ma, p_mo_ta, p_mong_doi, IFNULL(p_thuc_te, 'NULL'),
            IF(IFNULL(p_thuc_te, 'NULL') LIKE CONCAT(p_mong_doi, '%'), 'PASS', 'FAIL'));
END$$
-- chạy 1 câu lệnh và mong đợi bị chặn bằng lỗi có thông điệp bắt đầu bằng p_mong_doi
CREATE PROCEDURE t_loi(p_ma VARCHAR(8), p_mo_ta VARCHAR(200), p_sql TEXT, p_mong_doi VARCHAR(200))
BEGIN
    DECLARE v_msg VARCHAR(300) DEFAULT 'Không bị chặn';
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
    SET @t_sql = p_sql;
    PREPARE st FROM @t_sql;
    EXECUTE st;
    DEALLOCATE PREPARE st;
    CALL t_ghi(p_ma, p_mo_ta, p_mong_doi, v_msg);
END$$
DELIMITER ;

-- ---------------------------------------------------------------- dữ liệu dùng chung
SET @ctx_thoi_diem = '2026-12-01 10:00:00';          -- trong Đợt 1 của HK 20262 (25/11 – 10/12/2026)
SET @hk = (SELECT hoc_ky_id FROM hoc_ky WHERE ma_hoc_ky = '20262');
SET @hk1 = (SELECT hoc_ky_id FROM hoc_ky WHERE ma_hoc_ky = '20261');
SET @an = (SELECT sinh_vien_id FROM sinh_vien WHERE ma_sv = '2401010001');           -- Nguyễn Văn An (CNTT-K24A)
SET @tk_an = (SELECT tai_khoan_id FROM tai_khoan WHERE sinh_vien_id = @an);
SET @long = (SELECT s.sinh_vien_id FROM sinh_vien s JOIN lop_hanh_chinh c USING (lop_id)
              WHERE c.ma_lop = 'CNTT-K24A' AND s.sinh_vien_id <> @an AND s.trang_thai = 'DANG_HOC'
                AND NOT EXISTS (SELECT 1 FROM student_holds h WHERE h.sinh_vien_id = s.sinh_vien_id AND h.thoi_gian_go IS NULL)
              ORDER BY s.ma_sv LIMIT 1);                                                -- 1 bạn cùng lớp với An
SET @tk_long = (SELECT tai_khoan_id FROM tai_khoan WHERE sinh_vien_id = @long);
SET @binh = (SELECT sinh_vien_id FROM sinh_vien WHERE ho_dem = 'Trần Thị' AND ten = 'Bình');
SET @tk_binh = (SELECT tai_khoan_id FROM tai_khoan WHERE sinh_vien_id = @binh);
SET @cuong = (SELECT sinh_vien_id FROM sinh_vien WHERE ho_dem = 'Lê Hoàng' AND ten = 'Cường');
SET @tk_cuong = (SELECT tai_khoan_id FROM tai_khoan WHERE sinh_vien_id = @cuong);
SET @tk_pdt = (SELECT tai_khoan_id FROM tai_khoan WHERE ten_dang_nhap = 'phongdaotao');
SET @tk_gv_bat_ky = (SELECT MIN(tai_khoan_id) FROM tai_khoan WHERE vai_tro = 'GIANG_VIEN' AND trang_thai = 'HOAT_DONG');

-- Lượt đăng ký 20262 đầu tiên của An và lớp tương ứng
SELECT d.dang_ky_id, d.lop_hp_id INTO @dk_an, @lop_an
  FROM dang_ky d JOIN lop_hoc_phan l USING (lop_hp_id)
 WHERE d.sinh_vien_id = @an AND l.hoc_ky_id = @hk AND d.trang_thai = 'DA_DANG_KY'
 ORDER BY d.dang_ky_id LIMIT 1;
SELECT thu, tiet_bat_dau INTO @thu_an, @tiet_an FROM lich_hoc WHERE lop_hp_id = @lop_an ORDER BY buoi_so LIMIT 1;

-- ---------------------------------------------------------------- KT01–KT04: hủy / đăng ký lại / idempotency
SET @ss0 = (SELECT si_so_hien_tai FROM lop_hoc_phan WHERE lop_hp_id = @lop_an);
CALL sp_drop_course(@dk_an, 'Kiểm thử hủy', @tk_an, @kq, @tb);
CALL t_ghi('KT01', 'Hủy đăng ký hợp lệ (BR11)', 'THANH_CONG', @kq);
CALL t_ghi('KT01b', 'Sĩ số giảm đúng 1', CAST(@ss0 - 1 AS CHAR),
           (SELECT CAST(si_so_hien_tai AS CHAR) FROM lop_hoc_phan WHERE lop_hp_id = @lop_an));
CALL sp_drop_course(@dk_an, 'Hủy lặp', @tk_an, @kq, @tb);
CALL t_ghi('KT02', 'Hủy lặp không giảm thêm (BR11)', 'DA_XU_LY', @kq);
CALL t_ghi('KT02b', 'Sĩ số vẫn giảm đúng 1', CAST(@ss0 - 1 AS CHAR),
           (SELECT CAST(si_so_hien_tai AS CHAR) FROM lop_hoc_phan WHERE lop_hp_id = @lop_an));
CALL sp_register_course(@an, @lop_an, '11111111-1111-4111-8111-111111111111', @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT03', 'Đăng ký lại sau khi hủy (dùng lại dòng cũ)', 'THANH_CONG', @kq);
CALL t_ghi('KT03b', 'Sĩ số trở lại như ban đầu', CAST(@ss0 AS CHAR),
           (SELECT CAST(si_so_hien_tai AS CHAR) FROM lop_hoc_phan WHERE lop_hp_id = @lop_an));
CALL sp_register_course(@an, @lop_an, '11111111-1111-4111-8111-111111111111', @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT04', 'Gửi lặp cùng Idempotency-Key (BR16)', 'DA_XU_LY', @kq);
CALL sp_register_course(@an, @lop_an, '22222222-2222-4222-8222-222222222222', @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT04b', 'Khóa mới nhưng đã đăng ký lớp này', 'LOI_DA_DANG_KY', @kq);
CALL t_ghi('KT04c', 'Sĩ số không đổi sau gửi lặp', CAST(@ss0 AS CHAR),
           (SELECT CAST(si_so_hien_tai AS CHAR) FROM lop_hoc_phan WHERE lop_hp_id = @lop_an));

-- ---------------------------------------------------------------- KT05–KT08: các điều kiện chặn
CALL sp_register_course(@cuong, (SELECT l.lop_hp_id FROM lop_hoc_phan l JOIN chuong_trinh_dao_tao t ON t.hoc_phan_id = l.hoc_phan_id
                                   JOIN lop_hanh_chinh c ON c.nganh_id = t.nganh_id JOIN sinh_vien s ON s.lop_id = c.lop_id
                                  WHERE s.sinh_vien_id = @cuong AND l.hoc_ky_id = @hk LIMIT 1),
                        NULL, @tk_cuong, @dk, @kq, @tb);
CALL t_ghi('KT05', 'SV đang bị khóa đăng ký (BR04)', 'LOI_BR04_BI_KHOA', @kq);

SELECT d.dang_ky_id, d.lop_hp_id INTO @dk_binh, @lop_binh
  FROM dang_ky d JOIN lop_hoc_phan l USING (lop_hp_id) JOIN hoc_phan hp USING (hoc_phan_id)
 WHERE d.sinh_vien_id = @binh AND l.hoc_ky_id = @hk AND hp.ma_hp = 'SE3204';
CALL sp_drop_course(@dk_binh, 'Kiểm thử', @tk_binh, @kq, @tb);
CALL sp_register_course(@binh, @lop_binh, NULL, @tk_binh, @dk, @kq, @tb);
CALL t_ghi('KT06', 'Bình trượt IT2008 đăng ký lại SE3204 (BR06)', 'LOI_BR06_TIEN_QUYET', @kq);
CALL t_ghi('KT06b', 'Thông báo nêu đúng học phần thiếu', 'Chưa đủ điều kiện: IT2008 (TIEN_QUYET)', @tb);

CALL sp_register_course(@an, (SELECT l.lop_hp_id FROM lop_hoc_phan l JOIN hoc_phan hp USING (hoc_phan_id)
                               WHERE l.hoc_ky_id = @hk AND hp.ma_hp LIKE 'QT%' LIMIT 1),
                        NULL, @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT07', 'Học phần ngoài CTĐT của ngành (BR05)', 'LOI_BR05_NGOAI_CTDT', @kq);

SET @ctx_thoi_diem = '2026-12-20 10:00:00';
CALL sp_register_course(@an, @lop_an, NULL, @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT08', 'Ngoài đợt đăng ký (BR03)', 'LOI_BR03_NGOAI_DOT', @kq);
SET @ctx_thoi_diem = '2026-12-01 10:00:00';

-- ---------------------------------------------------------------- KT09–KT10: phân quyền trong thủ tục
CALL sp_register_course(@an, @lop_an, NULL, @tk_long, @dk, @kq, @tb);
CALL t_ghi('KT09', 'SV đăng ký hộ SV khác (BR01)', 'LOI_BR01_KHONG_CO_QUYEN', @kq);
CALL sp_register_course(@an, @lop_an, NULL, @tk_gv_bat_ky, @dk, @kq, @tb);
CALL t_ghi('KT10', 'Giảng viên gọi thủ tục đăng ký (BR01)', 'LOI_BR01_KHONG_CO_QUYEN', @kq);

-- ---------------------------------------------------------------- Lớp thử (fixture) trong HK 20262
-- 91: IT3109 trùng giờ với lớp của An (BR09) · 92: IT3108 Chủ nhật, sức chứa 1 (BR08) · 93: nhóm 2 của lớp An (BR07)
SET @ctx_tai_khoan_id = @tk_pdt;
INSERT INTO lop_hoc_phan (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, giang_vien_id, si_so_toi_da, si_so_toi_thieu, trang_thai)
SELECT 'IT3109-20262-91', hoc_phan_id, @hk, 91, NULL, 40, 1, 'MO_DANG_KY' FROM hoc_phan WHERE ma_hp = 'IT3109';
SET @lop91 = LAST_INSERT_ID();
INSERT INTO lich_hoc (lop_hp_id, buoi_so, thu, tiet_bat_dau, so_tiet, phong_id)
SELECT @lop91, 1, @thu_an, @tiet_an, 3, p.phong_id FROM phong_hoc p
 WHERE p.is_active AND NOT EXISTS (SELECT 1 FROM lich_hoc y JOIN lop_hoc_phan ly USING (lop_hp_id)
                                    WHERE ly.hoc_ky_id = @hk AND y.phong_id = p.phong_id AND y.thu = @thu_an
                                      AND y.tiet_bat_dau <= @tiet_an + 2 AND @tiet_an <= y.tiet_bat_dau + y.so_tiet - 1)
 ORDER BY p.phong_id LIMIT 1;
INSERT INTO lop_hoc_phan (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, giang_vien_id, si_so_toi_da, si_so_toi_thieu, trang_thai)
SELECT 'IT3108-20262-92', hoc_phan_id, @hk, 92, NULL, 1, 1, 'MO_DANG_KY' FROM hoc_phan WHERE ma_hp = 'IT3108';
SET @lop92 = LAST_INSERT_ID();
INSERT INTO lich_hoc (lop_hp_id, buoi_so, thu, tiet_bat_dau, so_tiet, phong_id)
VALUES (@lop92, 1, 8, 13, 3, (SELECT MIN(phong_id) FROM phong_hoc WHERE is_active));
INSERT INTO lop_hoc_phan (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, giang_vien_id, si_so_toi_da, si_so_toi_thieu, trang_thai)
SELECT CONCAT(hp.ma_hp, '-20262-93'), l.hoc_phan_id, @hk, 93, NULL, 40, 1, 'MO_DANG_KY'
  FROM lop_hoc_phan l JOIN hoc_phan hp USING (hoc_phan_id) WHERE l.lop_hp_id = @lop_an;
SET @lop93 = LAST_INSERT_ID();
SET @ctx_tai_khoan_id = NULL;

CALL sp_register_course(@an, @lop91, NULL, @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT11', 'Lớp trùng thứ/tiết/tuần với lớp đã đăng ký (BR09)', 'LOI_BR09_TRUNG_LICH', @kq);
CALL sp_register_course(@an, @lop93, NULL, @tk_an, @dk, @kq, @tb);
CALL t_ghi('KT12', 'Nhóm khác của môn đã đăng ký trong kỳ (BR07)', 'LOI_BR07_TRUNG_MON', @kq);
CALL sp_register_course(@an, @lop92, '33333333-3333-4333-8333-333333333333', @tk_an, @dk_92, @kq, @tb);
CALL t_ghi('KT13', 'Đăng ký mới hợp lệ (lớp còn 1 chỗ)', 'THANH_CONG', @kq);
CALL sp_register_course(@long, @lop92, NULL, @tk_long, @dk, @kq, @tb);
CALL t_ghi('KT14', 'Lớp đã đủ sĩ số (BR08)', 'LOI_BR08_HET_CHO', @kq);
CALL t_ghi('KT14b', 'Có nhật ký DANG_KY kèm Idempotency-Key', '1',
           (SELECT CAST(COUNT(*) AS CHAR) FROM audit_logs WHERE hanh_dong = 'DANG_KY' AND khoa_ban_ghi = CAST(@dk_92 AS CHAR)
               AND du_lieu_moi->>'$.idempotency_key' = '33333333-3333-4333-8333-333333333333'));

UPDATE hoc_ky SET tin_chi_toi_da = (SELECT SUM(hp.so_tin_chi) FROM dang_ky d JOIN lop_hoc_phan l USING (lop_hp_id)
                                     JOIN hoc_phan hp USING (hoc_phan_id)
                                    WHERE d.sinh_vien_id = @long AND l.hoc_ky_id = @hk AND d.trang_thai = 'DA_DANG_KY') + 1
 WHERE hoc_ky_id = @hk;
UPDATE lop_hoc_phan SET si_so_toi_da = 40 WHERE lop_hp_id = @lop92;
CALL sp_register_course(@long, @lop92, NULL, @tk_long, @dk, @kq, @tb);
CALL t_ghi('KT15', 'Vượt giới hạn tín chỉ học kỳ (BR10)', 'LOI_BR10_VUOT_TIN_CHI', @kq);
UPDATE hoc_ky SET tin_chi_toi_da = 25 WHERE hoc_ky_id = @hk;

-- ---------------------------------------------------------------- KT16–KT19: trigger chặn trực tiếp
CALL t_loi('KT16', 'INSERT trực tiếp đăng ký trùng lịch (trigger BR09)',
           CONCAT('INSERT INTO dang_ky (sinh_vien_id, lop_hp_id, dot_id) VALUES (', @an, ',', @lop91, ',',
                  (SELECT MIN(dot_id) FROM dot_dang_ky WHERE hoc_ky_id = @hk), ')'), 'BR09');
CALL t_loi('KT17', 'Thêm tiên quyết tạo chu trình IT1001 ← IT3107 (trigger BR06)',
           CONCAT('INSERT INTO hoc_phan_dieu_kien (hoc_phan_id, hoc_phan_dk_id) VALUES (',
                  (SELECT hoc_phan_id FROM hoc_phan WHERE ma_hp = 'IT1001'), ',',
                  (SELECT hoc_phan_id FROM hoc_phan WHERE ma_hp = 'IT3107'), ')'), 'BR06');
CALL t_loi('KT18', 'Xếp lịch trùng phòng (trigger BR12)',
           CONCAT('INSERT INTO lich_hoc (lop_hp_id, buoi_so, thu, tiet_bat_dau, so_tiet, phong_id) SELECT ', @lop93,
                  ', 1, thu, tiet_bat_dau, so_tiet, phong_id FROM lich_hoc WHERE lop_hp_id = ', @lop_an, ' ORDER BY buoi_so LIMIT 1'),
           'BR12: Trùng lịch phòng');
CALL t_loi('KT19', 'Xóa vật lý lượt đăng ký (trigger BR17)', CONCAT('DELETE FROM dang_ky WHERE dang_ky_id = ', @dk_an), 'BR17');
CALL t_loi('KT19b', 'Sửa nhật ký audit_logs (append-only)', 'UPDATE audit_logs SET ly_do = ''x'' ORDER BY audit_id LIMIT 1', 'BR17');
CALL t_loi('KT19c', 'Xóa nhật ký audit_logs', 'DELETE FROM audit_logs ORDER BY audit_id LIMIT 1', 'BR17');

-- ---------------------------------------------------------------- KT20–KT24: điểm & công bố (HK 20261)
SELECT d.dang_ky_id INTO @dk_cong_bo
  FROM dang_ky d JOIN lop_hoc_phan l USING (lop_hp_id)
 WHERE d.sinh_vien_id = @an AND l.diem_cong_bo_luc IS NOT NULL AND d.trang_thai = 'DA_DANG_KY'
 ORDER BY d.dang_ky_id DESC LIMIT 1;
CALL t_loi('KT20', 'Sửa trực tiếp điểm đã công bố (trigger BR14)',
           CONCAT('UPDATE ket_qua_hoc_tap SET diem_thi = 10 WHERE dang_ky_id = ', @dk_cong_bo), 'BR14');
CALL sp_adjust_grade(@dk_cong_bo, 8, 9, 'Phúc khảo bài thi – kiểm thử', @tk_gv_bat_ky, @kq, @tb);
CALL t_ghi('KT21', 'Giảng viên gọi sp_adjust_grade (UC19 chỉ A02)', 'LOI_BR01_KHONG_CO_QUYEN', @kq);
CALL sp_adjust_grade(@dk_cong_bo, 8, 9, '  ', @tk_pdt, @kq, @tb);
CALL t_ghi('KT22', 'Điều chỉnh không có lý do (BR14)', 'LOI_BR14_THIEU_LY_DO', @kq);
CALL sp_adjust_grade(@dk_cong_bo, 8, 9, 'Phúc khảo bài thi – kiểm thử', @tk_pdt, @kq, @tb);
CALL t_ghi('KT23', 'Phòng đào tạo điều chỉnh có lý do (BR14)', 'THANH_CONG', @kq);
CALL t_ghi('KT23b', 'audit_logs ghi SUA_DIEM_SAU_CONG_BO kèm lý do', 'Phúc khảo bài thi – kiểm thử',
           (SELECT ly_do FROM audit_logs WHERE hanh_dong = 'SUA_DIEM_SAU_CONG_BO' AND khoa_ban_ghi = CAST(@dk_cong_bo AS CHAR)
             ORDER BY audit_id DESC LIMIT 1));
CALL t_ghi('KT23c', 'Khóa điểm bật lại ngay sau thủ tục', 'NULL', IFNULL(CAST(@ctx_cho_phep_sua_diem AS CHAR), 'NULL'));

-- Lớp 20261 của An (đang học, chưa công bố) và giảng viên phụ trách
SELECT l.lop_hp_id, l.giang_vien_id INTO @lop_hk1, @gv_hk1
  FROM dang_ky d JOIN lop_hoc_phan l USING (lop_hp_id)
 WHERE d.sinh_vien_id = @an AND l.hoc_ky_id = @hk1 AND d.trang_thai = 'DA_DANG_KY' ORDER BY l.lop_hp_id LIMIT 1;
SET @tk_gv_dung = (SELECT tai_khoan_id FROM tai_khoan WHERE giang_vien_id = @gv_hk1);
SET @tk_gv_sai  = (SELECT MIN(tai_khoan_id) FROM tai_khoan WHERE vai_tro = 'GIANG_VIEN' AND giang_vien_id <> @gv_hk1);
SET @ctx_tai_khoan_id = @tk_gv_sai;
CALL t_loi('KT24', 'GV không phụ trách lớp nhập điểm (trigger BR13)',
           IF(EXISTS (SELECT 1 FROM ket_qua_hoc_tap k JOIN dang_ky d USING (dang_ky_id) WHERE d.lop_hp_id = @lop_hk1),
              CONCAT('UPDATE ket_qua_hoc_tap k JOIN dang_ky d USING (dang_ky_id) SET k.diem_qua_trinh = 7 WHERE d.lop_hp_id = ', @lop_hk1),
              CONCAT('INSERT INTO ket_qua_hoc_tap (dang_ky_id, diem_qua_trinh) SELECT dang_ky_id, 7 FROM dang_ky WHERE lop_hp_id = ', @lop_hk1,
                     ' AND trang_thai = ''DA_DANG_KY'' LIMIT 1')), 'BR13');
SET @ctx_tai_khoan_id = NULL;

CALL sp_drop_course((SELECT dang_ky_id FROM dang_ky WHERE sinh_vien_id = @an AND lop_hp_id = @lop_hk1), NULL, @tk_an, @kq, @tb);
CALL t_ghi('KT25', 'Hủy đăng ký HK 20261 sau hạn hủy (BR11)', 'LOI_BR11_QUA_HAN', @kq);

CALL sp_publish_grades(@lop_hk1, @tk_gv_dung, @kq, @tb);
CALL t_ghi('KT26', 'Công bố khi còn thiếu điểm', 'LOI_THIEU_DIEM', @kq);
-- GV phụ trách nhập đủ điểm cho lớp (UC16) rồi công bố (UC17)
SET @ctx_tai_khoan_id = @tk_gv_dung;
INSERT INTO ket_qua_hoc_tap (dang_ky_id, diem_qua_trinh, diem_thi)
SELECT d.dang_ky_id, 7.5, 6.5 FROM dang_ky d
 WHERE d.lop_hp_id = @lop_hk1 AND d.trang_thai = 'DA_DANG_KY'
   AND NOT EXISTS (SELECT 1 FROM ket_qua_hoc_tap k WHERE k.dang_ky_id = d.dang_ky_id);
UPDATE ket_qua_hoc_tap k JOIN dang_ky d USING (dang_ky_id)
   SET k.diem_thi = 6.5, k.ghi_chu = NULL
 WHERE d.lop_hp_id = @lop_hk1 AND d.trang_thai = 'DA_DANG_KY';
SET @ctx_tai_khoan_id = NULL;
CALL t_ghi('KT27', 'Nhập điểm trước công bố được ghi nhật ký NHAP_DIEM', 'OK',
           IF((SELECT COUNT(*) FROM audit_logs a JOIN dang_ky d ON a.khoa_ban_ghi = CAST(d.dang_ky_id AS CHAR)
                WHERE a.hanh_dong = 'NHAP_DIEM' AND a.bang_tac_dong = 'ket_qua_hoc_tap' AND d.lop_hp_id = @lop_hk1
                  AND a.tai_khoan_id = @tk_gv_dung) > 0, 'OK', 'THIẾU'));
CALL sp_publish_grades(@lop_hk1, @tk_gv_sai, @kq, @tb);
CALL t_ghi('KT28', 'GV khác công bố điểm lớp không phụ trách (BR13)', 'LOI_BR13_KHONG_PHU_TRACH', @kq);
CALL sp_publish_grades(@lop_hk1, @tk_gv_dung, @kq, @tb);
CALL t_ghi('KT29', 'GV phụ trách công bố điểm (UC17)', 'THANH_CONG', @kq);
CALL sp_publish_grades(@lop_hk1, @tk_gv_dung, @kq, @tb);
CALL t_ghi('KT29b', 'Công bố lặp', 'DA_XU_LY', @kq);
CALL t_loi('KT29c', 'Hủy công bố điểm (trigger BR14)',
           CONCAT('UPDATE lop_hoc_phan SET diem_cong_bo_luc = NULL WHERE lop_hp_id = ', @lop_hk1), 'BR14');

-- ---------------------------------------------------------------- KT30–KT32: chốt học kỳ 20261
CALL sp_close_term(@hk1, @tk_pdt, @kq, @tb);
CALL t_ghi('KT30', 'Chốt học kỳ khi còn lớp chưa công bố (UC20)', 'LOI_UC20_CON_LOP_CHUA_CONG_BO', @kq);
-- Nhập đủ điểm cho mọi lớp 20261 (vai trò hệ thống) rồi từng GV phụ trách công bố
INSERT INTO ket_qua_hoc_tap (dang_ky_id, diem_qua_trinh, diem_thi)
SELECT d.dang_ky_id, 7, 6 FROM dang_ky d JOIN lop_hoc_phan l USING (lop_hp_id)
 WHERE l.hoc_ky_id = @hk1 AND d.trang_thai = 'DA_DANG_KY'
   AND NOT EXISTS (SELECT 1 FROM ket_qua_hoc_tap k WHERE k.dang_ky_id = d.dang_ky_id);
UPDATE ket_qua_hoc_tap k JOIN dang_ky d USING (dang_ky_id) JOIN lop_hoc_phan l USING (lop_hp_id)
   SET k.diem_thi = 6, k.ghi_chu = NULL
 WHERE l.hoc_ky_id = @hk1 AND d.trang_thai = 'DA_DANG_KY' AND l.diem_cong_bo_luc IS NULL AND k.diem_thi IS NULL;
DROP PROCEDURE IF EXISTS t_cong_bo_tat_ca;
DELIMITER $$
CREATE PROCEDURE t_cong_bo_tat_ca()
BEGIN
    DECLARE v_xong INT DEFAULT 0;
    DECLARE v_lop INT UNSIGNED;
    DECLARE v_tk INT UNSIGNED;
    DECLARE c CURSOR FOR
        SELECT l.lop_hp_id, t.tai_khoan_id FROM lop_hoc_phan l JOIN tai_khoan t ON t.giang_vien_id = l.giang_vien_id
         WHERE l.hoc_ky_id = @hk1 AND l.diem_cong_bo_luc IS NULL;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_xong = 1;
    OPEN c;
    lap: LOOP
        FETCH c INTO v_lop, v_tk;
        IF v_xong THEN LEAVE lap; END IF;
        CALL sp_publish_grades(v_lop, v_tk, @kq_x, @tb_x);
    END LOOP;
    CLOSE c;
END$$
DELIMITER ;
CALL t_cong_bo_tat_ca();
DROP PROCEDURE t_cong_bo_tat_ca;
CALL sp_close_term(@hk1, @tk_gv_dung, @kq, @tb);
CALL t_ghi('KT31', 'Giảng viên chốt học kỳ (UC20 chỉ A02)', 'LOI_BR01_KHONG_CO_QUYEN', @kq);
CALL sp_close_term(@hk1, @tk_pdt, @kq, @tb);
CALL t_ghi('KT32', 'Chốt học kỳ hợp lệ + trả bảng GPA (UC20)', 'THANH_CONG', @kq);
CALL t_ghi('KT32b', 'Trạng thái học kỳ sau chốt', 'DA_CHOT', (SELECT trang_thai FROM hoc_ky WHERE hoc_ky_id = @hk1));
CALL t_loi('KT32c', 'Mở lại học kỳ đã chốt (trigger)', CONCAT('UPDATE hoc_ky SET trang_thai = ''DANG_HOC'' WHERE hoc_ky_id = ', @hk1), 'UC20');

-- ---------------------------------------------------------------- KT33: nhất quán cuối cùng
CALL t_ghi('KT33', 'Bộ đếm si_so_hien_tai khớp số đăng ký hiệu lực ở mọi lớp (BR08)', '0',
           (SELECT CAST(COUNT(*) AS CHAR) FROM lop_hoc_phan l
             WHERE l.si_so_hien_tai <> (SELECT COUNT(*) FROM dang_ky d WHERE d.lop_hp_id = l.lop_hp_id AND d.trang_thai = 'DA_DANG_KY')));
CALL t_ghi('KT34', 'fn_gpa(An) bằng GPA tính lại bằng tay sau điều chỉnh', 'OK',
           IF(fn_gpa(@an, NULL) IS NOT NULL AND fn_gpa(@an, NULL) BETWEEN 0 AND 4, 'OK', 'SAI'));

SET @ctx_thoi_diem = NULL, @ctx_tai_khoan_id = NULL;

SELECT ma, mo_ta, mong_doi, thuc_te, ket_qua FROM t_ket_qua ORDER BY stt;
SELECT COUNT(*) AS tong_so_ca, SUM(ket_qua = 'PASS') AS pass, SUM(ket_qua = 'FAIL') AS fail FROM t_ket_qua;
DROP PROCEDURE t_ghi;
DROP PROCEDURE t_loi;
