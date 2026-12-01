-- =============================================================================
-- database/programmability/functions.sql — 4 hàm (Function) của CSDL dang_ky_hoc_phan
-- Người thực hiện : Lê Duy Anh (DBA) · Đề tài DT04 · MySQL 8.0.16+
-- Chạy SAU migrations/01_create_tables_mysql.sql (và seed nếu cần):
--   mysql -u db_migrator -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/programmability/functions.sql
-- Thứ tự cả thư mục: functions.sql → views.sql → triggers.sql → procedures.sql (xem README.md)
--
-- Quy ước dùng chung (khớp database/queries.sql của Hoàng Anh – Q06, Q20):
--   • Điểm tổng kết = ROUND(QT × ty_le_qua_trinh + thi × (1 − ty_le_qua_trinh), 1); ĐẠT khi ≥ 4.0.
--   • Chỉ điểm của lớp ĐÃ CÔNG BỐ (lop_hoc_phan.diem_cong_bo_luc IS NOT NULL) mới được tính.
--   • "Kỳ trước" = học kỳ có ngay_bat_dau nhỏ hơn ngày bắt đầu của học kỳ đang xét.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

DROP FUNCTION IF EXISTS fn_check_prerequisites;
DROP FUNCTION IF EXISTS fn_has_time_conflict;
DROP FUNCTION IF EXISTS fn_would_create_cycle;
DROP FUNCTION IF EXISTS fn_gpa;

DELIMITER $$

-- -----------------------------------------------------------------------------
-- 1) fn_check_prerequisites(sinh_vien, lớp học phần) — BR06
--    Trả về NULL nếu sinh viên ĐỦ điều kiện học phần của lớp; ngược lại trả về chuỗi
--    các học phần điều kiện còn thiếu, ví dụ: 'IT2008 (TIEN_QUYET); IT2004 (SONG_HANH)'.
--    Luật theo loại điều kiện (bảng hoc_phan_dieu_kien):
--      TIEN_QUYET : đã ĐẠT ở kỳ trước, HOẶC đang học ở kỳ trước mà điểm chưa công bố
--                   (đăng ký có điều kiện – trùng mức "CHỜ KẾT QUẢ" của Q06);
--      HOC_TRUOC  : đã có điểm công bố ở kỳ trước (đạt hay không), HOẶC đang học ở kỳ trước;
--      SONG_HANH  : đã học ở kỳ trước, HOẶC đang có đăng ký hiệu lực cùng học kỳ.
-- -----------------------------------------------------------------------------
CREATE FUNCTION fn_check_prerequisites(p_sinh_vien_id INT UNSIGNED, p_lop_hp_id INT UNSIGNED)
RETURNS VARCHAR(1000)
READS SQL DATA
SQL SECURITY DEFINER
COMMENT 'BR06: NULL = đủ điều kiện; khác NULL = danh sách học phần điều kiện còn thiếu'
BEGIN
    DECLARE v_hoc_phan_id INT UNSIGNED;
    DECLARE v_hoc_ky_id   INT UNSIGNED;
    DECLARE v_bd          DATE;
    DECLARE v_thieu       VARCHAR(1000);

    SELECT l.hoc_phan_id, l.hoc_ky_id, h.ngay_bat_dau
      INTO v_hoc_phan_id, v_hoc_ky_id, v_bd
      FROM lop_hoc_phan l JOIN hoc_ky h ON h.hoc_ky_id = l.hoc_ky_id
     WHERE l.lop_hp_id = p_lop_hp_id;

    IF v_hoc_phan_id IS NULL THEN
        RETURN 'Lớp học phần không tồn tại';
    END IF;

    SELECT GROUP_CONCAT(CONCAT(dk.ma_hp, ' (', c.loai_dieu_kien, ')') ORDER BY dk.ma_hp SEPARATOR '; ')
      INTO v_thieu
      FROM hoc_phan_dieu_kien c
      JOIN hoc_phan dk ON dk.hoc_phan_id = c.hoc_phan_dk_id
     WHERE c.hoc_phan_id = v_hoc_phan_id
       AND NOT (
            -- (a) đã ĐẠT ở kỳ trước (điểm đã công bố)
            (c.loai_dieu_kien = 'TIEN_QUYET' AND EXISTS (
                SELECT 1
                  FROM dang_ky d
                  JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                  JOIN hoc_ky h       ON h.hoc_ky_id = l.hoc_ky_id
                  JOIN ket_qua_hoc_tap k ON k.dang_ky_id = d.dang_ky_id
                 WHERE d.sinh_vien_id = p_sinh_vien_id AND l.hoc_phan_id = c.hoc_phan_dk_id
                   AND d.trang_thai = 'DA_DANG_KY' AND h.ngay_bat_dau < v_bd
                   AND l.diem_cong_bo_luc IS NOT NULL AND k.diem_thi IS NOT NULL
                   AND ROUND(k.diem_qua_trinh * dk.ty_le_qua_trinh + k.diem_thi * (1 - dk.ty_le_qua_trinh), 1) >= 4.0))
            -- (b) đã có điểm công bố ở kỳ trước (HOC_TRUOC)
         OR (c.loai_dieu_kien = 'HOC_TRUOC' AND EXISTS (
                SELECT 1
                  FROM dang_ky d
                  JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                  JOIN hoc_ky h       ON h.hoc_ky_id = l.hoc_ky_id
                  JOIN ket_qua_hoc_tap k ON k.dang_ky_id = d.dang_ky_id
                 WHERE d.sinh_vien_id = p_sinh_vien_id AND l.hoc_phan_id = c.hoc_phan_dk_id
                   AND d.trang_thai = 'DA_DANG_KY' AND h.ngay_bat_dau < v_bd
                   AND l.diem_cong_bo_luc IS NOT NULL AND k.diem_thi IS NOT NULL))
            -- (c) TIEN_QUYET / HOC_TRUOC: đang học ở kỳ trước, điểm chưa công bố => cho đăng ký có điều kiện
         OR (c.loai_dieu_kien IN ('TIEN_QUYET', 'HOC_TRUOC') AND EXISTS (
                SELECT 1
                  FROM dang_ky d
                  JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                  JOIN hoc_ky h       ON h.hoc_ky_id = l.hoc_ky_id
                 WHERE d.sinh_vien_id = p_sinh_vien_id AND l.hoc_phan_id = c.hoc_phan_dk_id
                   AND d.trang_thai = 'DA_DANG_KY' AND h.ngay_bat_dau < v_bd
                   AND l.diem_cong_bo_luc IS NULL))
            -- (d) SONG_HANH: đã học (đăng ký hiệu lực) ở kỳ trước hoặc đang đăng ký cùng kỳ
         OR (c.loai_dieu_kien = 'SONG_HANH' AND EXISTS (
                SELECT 1
                  FROM dang_ky d
                  JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                  JOIN hoc_ky h       ON h.hoc_ky_id = l.hoc_ky_id
                 WHERE d.sinh_vien_id = p_sinh_vien_id AND l.hoc_phan_id = c.hoc_phan_dk_id
                   AND d.trang_thai = 'DA_DANG_KY'
                   AND (h.ngay_bat_dau < v_bd OR l.hoc_ky_id = v_hoc_ky_id)))
       );

    RETURN v_thieu;
END$$

-- -----------------------------------------------------------------------------
-- 2) fn_has_time_conflict(sinh_vien, lớp học phần) — BR09
--    Trả về 1 nếu lịch của lớp đang xét chồng lấn với lịch của bất kỳ lớp nào mà sinh viên
--    đang có đăng ký hiệu lực trong CÙNG học kỳ (cùng thứ, khoảng tiết giao nhau và khoảng
--    tuần học giao nhau); 0 nếu không trùng. Bỏ qua chính lớp đang xét.
-- -----------------------------------------------------------------------------
CREATE FUNCTION fn_has_time_conflict(p_sinh_vien_id INT UNSIGNED, p_lop_hp_id INT UNSIGNED)
RETURNS TINYINT
READS SQL DATA
SQL SECURITY DEFINER
COMMENT 'BR09: 1 = trùng lịch với lớp đã đăng ký cùng học kỳ, 0 = không trùng'
BEGIN
    RETURN EXISTS (
        SELECT 1
          FROM lop_hoc_phan moi
          JOIN lich_hoc x      ON x.lop_hp_id = moi.lop_hp_id
          JOIN dang_ky d       ON d.sinh_vien_id = p_sinh_vien_id
                              AND d.trang_thai = 'DA_DANG_KY'
                              AND d.lop_hp_id <> moi.lop_hp_id
          JOIN lop_hoc_phan cu ON cu.lop_hp_id = d.lop_hp_id
                              AND cu.hoc_ky_id = moi.hoc_ky_id
          JOIN lich_hoc y      ON y.lop_hp_id = cu.lop_hp_id
         WHERE moi.lop_hp_id = p_lop_hp_id
           AND x.thu = y.thu
           AND x.tiet_bat_dau <= y.tiet_bat_dau + y.so_tiet - 1
           AND y.tiet_bat_dau <= x.tiet_bat_dau + x.so_tiet - 1
           AND x.tuan_bat_dau <= y.tuan_ket_thuc
           AND y.tuan_bat_dau <= x.tuan_ket_thuc
    );
END$$

-- -----------------------------------------------------------------------------
-- 3) fn_would_create_cycle(học phần, học phần điều kiện) — BR06
--    Trả về 1 nếu thêm cạnh "p_hoc_phan_id cần p_hoc_phan_dk_id" tạo chu trình trong đồ thị
--    môn tiên quyết: tức là p_hoc_phan_dk_id (trực tiếp hoặc gián tiếp) đã cần p_hoc_phan_id,
--    hoặc hai học phần trùng nhau. Dùng CTE đệ quy; UNION (khử trùng) nên dừng cả khi dữ liệu
--    cũ đã lỡ có chu trình.
-- -----------------------------------------------------------------------------
CREATE FUNCTION fn_would_create_cycle(p_hoc_phan_id INT UNSIGNED, p_hoc_phan_dk_id INT UNSIGNED)
RETURNS TINYINT
READS SQL DATA
SQL SECURITY DEFINER
COMMENT 'BR06: 1 = thêm cạnh sẽ tạo chu trình tiên quyết'
BEGIN
    DECLARE v_co TINYINT DEFAULT 0;
    IF p_hoc_phan_id = p_hoc_phan_dk_id THEN
        RETURN 1;
    END IF;

    WITH RECURSIVE can_hoc_truoc (hoc_phan_id) AS (
        SELECT p_hoc_phan_dk_id
        UNION
        SELECT c.hoc_phan_dk_id
          FROM hoc_phan_dieu_kien c
          JOIN can_hoc_truoc r ON c.hoc_phan_id = r.hoc_phan_id
    )
    SELECT EXISTS (SELECT 1 FROM can_hoc_truoc WHERE hoc_phan_id = p_hoc_phan_id) INTO v_co;

    RETURN v_co;
END$$

-- -----------------------------------------------------------------------------
-- 4) fn_gpa(sinh_vien, học kỳ) — BR15, UC18, UC20
--    GPA tích lũy thang 4 tính đến HẾT học kỳ p_hoc_ky_id (NULL = mọi học kỳ), làm tròn 2 số.
--    Chỉ tính điểm đã công bố của đăng ký hiệu lực; không tính Giáo dục thể chất (mã PE…);
--    môn học lại chỉ lấy lần có điểm cao nhất. Trả NULL nếu chưa có điểm nào.
--    Kết quả trùng khớp cột gpa_he_4 của Q20 (queries.sql).
-- -----------------------------------------------------------------------------
CREATE FUNCTION fn_gpa(p_sinh_vien_id INT UNSIGNED, p_hoc_ky_id INT UNSIGNED)
RETURNS DECIMAL(4,2)
READS SQL DATA
SQL SECURITY DEFINER
COMMENT 'BR15: GPA tích lũy thang 4 đến hết học kỳ (NULL = toàn khóa)'
BEGIN
    DECLARE v_moc DATE;
    DECLARE v_gpa DECIMAL(4,2);

    IF p_hoc_ky_id IS NOT NULL THEN
        SELECT ngay_bat_dau INTO v_moc FROM hoc_ky WHERE hoc_ky_id = p_hoc_ky_id;
    END IF;

    WITH diem AS (
        SELECT l.hoc_phan_id, hp.so_tin_chi,
               ROUND(k.diem_qua_trinh * hp.ty_le_qua_trinh + k.diem_thi * (1 - hp.ty_le_qua_trinh), 1) AS diem_10
          FROM dang_ky d
          JOIN ket_qua_hoc_tap k ON k.dang_ky_id = d.dang_ky_id
          JOIN lop_hoc_phan l    ON l.lop_hp_id = d.lop_hp_id
          JOIN hoc_ky h          ON h.hoc_ky_id = l.hoc_ky_id
          JOIN hoc_phan hp       ON hp.hoc_phan_id = l.hoc_phan_id
         WHERE d.sinh_vien_id = p_sinh_vien_id
           AND d.trang_thai = 'DA_DANG_KY'
           AND k.diem_thi IS NOT NULL
           AND l.diem_cong_bo_luc IS NOT NULL
           AND hp.ma_hp NOT LIKE 'PE%'
           AND (v_moc IS NULL OR h.ngay_bat_dau <= v_moc)
    ),
    tot_nhat AS (
        SELECT so_tin_chi, MAX(diem_10) AS diem_10
          FROM diem
         GROUP BY hoc_phan_id, so_tin_chi
    )
    SELECT ROUND(SUM(so_tin_chi *
                     CASE WHEN diem_10 >= 8.5 THEN 4.0
                          WHEN diem_10 >= 8.0 THEN 3.5
                          WHEN diem_10 >= 7.0 THEN 3.0
                          WHEN diem_10 >= 6.5 THEN 2.5
                          WHEN diem_10 >= 5.5 THEN 2.0
                          WHEN diem_10 >= 5.0 THEN 1.5
                          WHEN diem_10 >= 4.0 THEN 1.0
                          ELSE 0.0 END) / SUM(so_tin_chi), 2)
      INTO v_gpa
      FROM tot_nhat;

    RETURN v_gpa;
END$$

DELIMITER ;

-- Kiểm tra nhanh
SELECT ROUTINE_NAME AS ham, DATA_TYPE AS kieu_tra_ve
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'FUNCTION'
ORDER BY ROUTINE_NAME;
