-- =============================================================================
-- database/programmability/views.sql — View của CSDL dang_ky_hoc_phan
-- Người thực hiện : Lê Duy Anh (DBA) · Đề tài DT04 · MySQL 8.0.16+
-- Chạy SAU functions.sql. Các view dùng SQL SECURITY DEFINER: người được cấp quyền SELECT trên view
-- đọc được dữ liệu qua view mà KHÔNG cần quyền trên bảng gốc (cơ chế che dữ liệu của reporting_ro).
--
--   v_lop_hoc_phan_mo       UC11  Lớp đang mở/khóa đăng ký kèm chỗ trống
--   v_thoi_khoa_bieu        UC14  Thời khóa biểu theo lượt đăng ký hiệu lực
--   v_bang_diem             UC18  Bảng điểm ĐÃ CÔNG BỐ: điểm tổng kết, điểm chữ, thang 4
--   v_gpa_sinh_vien         UC18/UC20  GPA tích lũy, TC tích lũy, xếp loại (khớp fn_gpa, Q20)
--   v_sinh_vien_che         BR01  Hồ sơ sinh viên ĐÃ CHE dữ liệu nhạy cảm (email, SĐT, CCCD, địa chỉ…)
--   v_giang_vien_che        BR01  Giảng viên đã che email/SĐT
--   v_nhat_ky_che           A01   Nhật ký đã che IP và nội dung JSON chi tiết
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

-- -----------------------------------------------------------------------------
-- 1) Lớp đang mở đăng ký (UC11) — đọc bộ đếm si_so_hien_tai (BR08)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_lop_hoc_phan_mo AS
SELECT  l.lop_hp_id,
        l.ma_lop_hp,
        h.ma_hoc_ky,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi,
        bm.ten_bo_mon,
        COALESCE(CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten), '(Chưa phân công)') AS giang_vien,
        (SELECT GROUP_CONCAT(CONCAT(IF(lh.thu = 8, 'CN', CONCAT('T', lh.thu)), ' tiết ', lh.tiet_bat_dau, '-',
                                    lh.tiet_bat_dau + lh.so_tiet - 1, ' (', p.ma_phong, ')')
                             ORDER BY lh.buoi_so SEPARATOR '; ')
           FROM lich_hoc lh JOIN phong_hoc p ON p.phong_id = lh.phong_id
          WHERE lh.lop_hp_id = l.lop_hp_id)                        AS lich_hoc,
        l.si_so_toi_da,
        l.si_so_hien_tai,
        CAST(l.si_so_toi_da AS SIGNED) - CAST(l.si_so_hien_tai AS SIGNED) AS con_trong,
        l.trang_thai
FROM lop_hoc_phan l
JOIN hoc_ky h      ON h.hoc_ky_id = l.hoc_ky_id
JOIN hoc_phan hp   ON hp.hoc_phan_id = l.hoc_phan_id
JOIN bo_mon bm     ON bm.bo_mon_id = hp.bo_mon_id
LEFT JOIN giang_vien gv ON gv.giang_vien_id = l.giang_vien_id
WHERE l.trang_thai IN ('MO_DANG_KY', 'DA_KHOA_DK');

-- -----------------------------------------------------------------------------
-- 2) Thời khóa biểu (UC14) — mỗi dòng là 1 buổi học của 1 lượt đăng ký hiệu lực
-- -----------------------------------------------------------------------------
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_thoi_khoa_bieu AS
SELECT  d.sinh_vien_id,
        sv.ma_sv,
        h.ma_hoc_ky,
        lh.thu,
        ELT(lh.thu - 1, 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật') AS ten_thu,
        lh.tiet_bat_dau,
        lh.tiet_bat_dau + lh.so_tiet - 1 AS tiet_ket_thuc,
        lh.tuan_bat_dau,
        lh.tuan_ket_thuc,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi,
        l.ma_lop_hp,
        p.ma_phong,
        p.loai_phong,
        COALESCE(CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten), '(Chưa phân công)') AS giang_vien
FROM dang_ky d
JOIN sinh_vien sv    ON sv.sinh_vien_id = d.sinh_vien_id
JOIN lop_hoc_phan l  ON l.lop_hp_id = d.lop_hp_id
JOIN hoc_ky h        ON h.hoc_ky_id = l.hoc_ky_id
JOIN hoc_phan hp     ON hp.hoc_phan_id = l.hoc_phan_id
JOIN lich_hoc lh     ON lh.lop_hp_id = l.lop_hp_id
JOIN phong_hoc p     ON p.phong_id = lh.phong_id
LEFT JOIN giang_vien gv ON gv.giang_vien_id = l.giang_vien_id
WHERE d.trang_thai = 'DA_DANG_KY';

-- -----------------------------------------------------------------------------
-- 3) Bảng điểm đã công bố (UC18) — điểm chưa công bố KHÔNG hiện ra (BR14)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_bang_diem AS
SELECT  x.*,
        CASE WHEN x.diem_tong_ket >= 8.5 THEN 'A'  WHEN x.diem_tong_ket >= 8.0 THEN 'B+'
             WHEN x.diem_tong_ket >= 7.0 THEN 'B'  WHEN x.diem_tong_ket >= 6.5 THEN 'C+'
             WHEN x.diem_tong_ket >= 5.5 THEN 'C'  WHEN x.diem_tong_ket >= 5.0 THEN 'D+'
             WHEN x.diem_tong_ket >= 4.0 THEN 'D'  ELSE 'F' END                 AS diem_chu,
        CASE WHEN x.diem_tong_ket >= 8.5 THEN 4.0 WHEN x.diem_tong_ket >= 8.0 THEN 3.5
             WHEN x.diem_tong_ket >= 7.0 THEN 3.0 WHEN x.diem_tong_ket >= 6.5 THEN 2.5
             WHEN x.diem_tong_ket >= 5.5 THEN 2.0 WHEN x.diem_tong_ket >= 5.0 THEN 1.5
             WHEN x.diem_tong_ket >= 4.0 THEN 1.0 ELSE 0.0 END                  AS diem_he_4,
        IF(x.diem_tong_ket >= 4.0, 'Đạt', 'Không đạt')                           AS ket_qua
FROM (
    SELECT  d.sinh_vien_id,
            sv.ma_sv,
            h.ma_hoc_ky,
            hp.ma_hp,
            hp.ten_hp,
            hp.so_tin_chi,
            l.ma_lop_hp,
            k.diem_qua_trinh,
            k.diem_thi,
            k.lan_thi,
            ROUND(k.diem_qua_trinh * hp.ty_le_qua_trinh + k.diem_thi * (1 - hp.ty_le_qua_trinh), 1) AS diem_tong_ket,
            hp.ma_hp LIKE 'PE%'                                                   AS khong_tinh_gpa,
            l.diem_cong_bo_luc
    FROM ket_qua_hoc_tap k
    JOIN dang_ky d       ON d.dang_ky_id = k.dang_ky_id AND d.trang_thai = 'DA_DANG_KY'
    JOIN sinh_vien sv    ON sv.sinh_vien_id = d.sinh_vien_id
    JOIN lop_hoc_phan l  ON l.lop_hp_id = d.lop_hp_id
    JOIN hoc_ky h        ON h.hoc_ky_id = l.hoc_ky_id
    JOIN hoc_phan hp     ON hp.hoc_phan_id = l.hoc_phan_id
    WHERE l.diem_cong_bo_luc IS NOT NULL AND k.diem_thi IS NOT NULL
) x;

-- -----------------------------------------------------------------------------
-- 4) GPA tích lũy (UC18, UC20, BR15) — tính theo tập hợp (nhanh hơn gọi fn_gpa từng dòng);
--    kết quả bằng fn_gpa(sinh_vien_id, NULL) và cột gpa_he_4 của Q20.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_gpa_sinh_vien AS
WITH tot_nhat AS (
    SELECT sinh_vien_id, ma_hp, so_tin_chi, MAX(diem_tong_ket) AS diem_10
      FROM v_bang_diem
     WHERE khong_tinh_gpa = 0
     GROUP BY sinh_vien_id, ma_hp, so_tin_chi
),
gpa AS (
    SELECT sinh_vien_id,
           ROUND(SUM(so_tin_chi * CASE WHEN diem_10 >= 8.5 THEN 4.0 WHEN diem_10 >= 8.0 THEN 3.5
                                       WHEN diem_10 >= 7.0 THEN 3.0 WHEN diem_10 >= 6.5 THEN 2.5
                                       WHEN diem_10 >= 5.5 THEN 2.0 WHEN diem_10 >= 5.0 THEN 1.5
                                       WHEN diem_10 >= 4.0 THEN 1.0 ELSE 0 END) / SUM(so_tin_chi), 2) AS gpa_he_4,
           SUM(IF(diem_10 >= 4.0, so_tin_chi, 0)) AS tc_tich_luy,
           SUM(so_tin_chi)                         AS tc_da_hoc
      FROM tot_nhat
     GROUP BY sinh_vien_id
)
SELECT  sv.sinh_vien_id,
        sv.ma_sv,
        lhc.ma_lop,
        g.gpa_he_4,
        g.tc_tich_luy,
        g.tc_da_hoc,
        CASE WHEN g.gpa_he_4 >= 3.6 THEN 'Xuất sắc' WHEN g.gpa_he_4 >= 3.2 THEN 'Giỏi'
             WHEN g.gpa_he_4 >= 2.5 THEN 'Khá'      WHEN g.gpa_he_4 >= 2.0 THEN 'Trung bình'
             WHEN g.gpa_he_4 >= 1.0 THEN 'Yếu'      ELSE 'Kém' END AS xep_loai
FROM gpa g
JOIN sinh_vien sv       ON sv.sinh_vien_id = g.sinh_vien_id
JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id;

-- -----------------------------------------------------------------------------
-- 5) VIEW PHÂN QUYỀN – CHE DỮ LIỆU NHẠY CẢM của sinh viên (BR01)
--    Dành cho reporting_ro: KHÔNG được SELECT bảng sinh_vien / ho_so_sinh_vien / tai_khoan.
--    Che: email (2 ký tự đầu + ***@miền), SĐT (3 đầu + **** + 3 cuối), CCCD (3 số mã tỉnh + ****** + 3 cuối),
--    ngày sinh → chỉ năm sinh, địa chỉ → chỉ tỉnh (quê quán); bỏ hẳn tên/SĐT phụ huynh, mật khẩu.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_sinh_vien_che AS
SELECT  sv.sinh_vien_id,
        sv.ma_sv,
        CONCAT(sv.ho_dem, ' ', sv.ten)                                            AS ho_ten,
        sv.gioi_tinh,
        YEAR(sv.ngay_sinh)                                                        AS nam_sinh,
        CONCAT(LEFT(sv.email, 2), '***', SUBSTRING(sv.email, LOCATE('@', sv.email))) AS email_che,
        IF(sv.dien_thoai IS NULL, NULL,
           CONCAT(LEFT(sv.dien_thoai, 3), '****', RIGHT(sv.dien_thoai, 3)))       AS dien_thoai_che,
        CONCAT(LEFT(hs.so_cccd, 3), '******', RIGHT(hs.so_cccd, 3))              AS cccd_che,
        hs.que_quan                                                               AS tinh_thanh,
        hs.dan_toc,
        lhc.ma_lop,
        lhc.nam_nhap_hoc                                                          AS khoa_hoc,
        ng.ten_nganh,
        k.ten_khoa,
        sv.trang_thai
FROM sinh_vien sv
JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id
JOIN nganh ng           ON ng.nganh_id = lhc.nganh_id
JOIN khoa k             ON k.khoa_id = ng.khoa_id
LEFT JOIN ho_so_sinh_vien hs ON hs.sinh_vien_id = sv.sinh_vien_id;

-- 6) Giảng viên đã che liên hệ cá nhân
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_giang_vien_che AS
SELECT  gv.giang_vien_id,
        gv.ma_gv,
        CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten)                            AS ho_ten,
        bm.ten_bo_mon,
        k.ten_khoa,
        CONCAT(LEFT(gv.email, 2), '***', SUBSTRING(gv.email, LOCATE('@', gv.email))) AS email_che,
        gv.trang_thai
FROM giang_vien gv
JOIN bo_mon bm ON bm.bo_mon_id = gv.bo_mon_id
JOIN khoa k    ON k.khoa_id = bm.khoa_id;

-- 7) Nhật ký đã che (báo cáo cho A01/A02): không lộ IP, không lộ JSON chi tiết; chỉ vai trò người thao tác
CREATE OR REPLACE SQL SECURITY DEFINER VIEW v_nhat_ky_che AS
SELECT  a.audit_id,
        a.thoi_gian,
        t.vai_tro           AS vai_tro_nguoi_thao_tac,
        a.hanh_dong,
        a.bang_tac_dong,
        a.khoa_ban_ghi,
        a.ly_do
FROM audit_logs a
LEFT JOIN tai_khoan t ON t.tai_khoan_id = a.tai_khoan_id;

SELECT TABLE_NAME AS view_name, SECURITY_TYPE
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME;
