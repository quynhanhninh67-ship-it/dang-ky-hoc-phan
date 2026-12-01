-- File lưu các câu truy vấn SQL phục vụ báo cáo, thống kê và kiểm tra dữ liệu
-- =============================================================================
-- database/queries.sql — Hệ thống Đăng ký Học phần (DT04, CSDL dang_ky_hoc_phan, MySQL 8.0.16+)
-- Phân công (CONTRIBUTING.md):
--   Nguyễn Hoàng Anh : Q01, Q02, Q06, Q20  (đã có trong file này)
--   Ninh Quỳnh Anh   : Q03, Q04, Q11, Q16
--   Lê Duy Anh       : Q07, Q09, Q10, Q18
--   Hà Đức Anh       : Q05, Q08, Q12, Q13
--   Tạ Đức Anh       : Q14, Q15, Q17, Q19
-- Mỗi người thêm câu của mình theo đúng khuôn mẫu bên dưới (khối "-- ===" + "-- Qxx.").
--
-- Mỗi câu gồm:  CÂU HỎI (nghiệp vụ)  →  KỸ THUẬT SQL  →  GIẢI THÍCH  →  câu lệnh.
-- Tham số được truyền qua biến phiên (@...) nên đổi giá trị là chạy lại được ngay.
-- Quy ước điểm dùng chung:
--   điểm tổng kết (thang 10) = ROUND(điểm QT × ty_le_qua_trinh + điểm thi × (1 − ty_le_qua_trinh), 1)
--   đạt học phần khi điểm tổng kết ≥ 4.0; diem_thi IS NULL = chưa thi (học kỳ đang học).
--   Chỉ điểm của lớp ĐÃ CÔNG BỐ (lop_hoc_phan.diem_cong_bo_luc IS NOT NULL) mới được dùng
--   để xét điều kiện và tính GPA (UC17, BR14, BR15).
--   Điểm tổng kết / điểm chữ KHÔNG lưu trong bảng (tránh phụ thuộc bắc cầu — xem tài liệu 3NF),
--   mà được tính khi truy vấn.
-- =============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;
-- Lưu ý: biến chuỗi được gán kèm COLLATE utf8mb4_unicode_ci để trùng collation của bảng,
-- tránh lỗi 1267 "Illegal mix of collations" khi client mặc định utf8mb4_0900_ai_ci.


-- =============================================================================
-- Q01. Tình hình lấp đầy các lớp học phần đang mở đăng ký
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong học kỳ @ma_hk (mặc định 20262 – đang mở đăng ký), liệt kê mọi lớp
--   học phần đang mở/đã khóa đăng ký kèm: học phần, số tín chỉ, giảng viên (chưa phân công
--   thì ghi rõ), lịch học, sức chứa, số SV đã đăng ký (đếm thực tế từ dang_ky), bộ đếm
--   si_so_hien_tai và cột đối soát (BR08: hai số phải bằng nhau), số chỗ còn trống, tỷ lệ
--   lấp đầy, tình trạng (Đã đầy / Chưa đủ sĩ số tối thiểu / Còn chỗ). Lớp đầy nhất lên
--   trước để phòng đào tạo quyết định mở thêm nhóm (UC09, UC11).
-- KỸ THUẬT:
--   • CTE (WITH) gom số lượt đăng ký theo lớp TRƯỚC khi JOIN → tránh nhân dòng khi
--     JOIN thêm bảng lịch học (lỗi "fan-out" làm COUNT bị sai).
--   • Đếm có điều kiện: SUM(trang_thai = 'DA_DANG_KY') — biểu thức so sánh trả 1/0.
--   • Đối soát dữ liệu phi chuẩn có kiểm soát (bộ đếm si_so_hien_tai) với số đếm thực tế.
--   • LEFT JOIN + COALESCE để giữ lớp chưa có ai đăng ký (0 SV) và lớp chưa có giảng viên.
--   • Truy vấn con vô hướng tương quan + GROUP_CONCAT(... ORDER BY ... SEPARATOR) để
--     ghép nhiều buổi học (bảng thực thể yếu lich_hoc) thành một chuỗi.
--   • CASE phân loại tình trạng; biểu thức tính toán; ORDER BY nhiều khóa.
-- GIẢI THÍCH: dk_lop tính sẵn số lượt còn hiệu lực / đã hủy cho từng lớp; câu chính nối
--   lop_hoc_phan với hoc_ky (lọc kỳ), hoc_phan (tên, TC), giang_vien (LEFT), dk_lop (LEFT);
--   cột lich_hoc lấy từ truy vấn con theo lop_hp_id. Chỉ số ix_dk_lhp_tt (lop_hp_id, trang_thai)
--   giúp CTE quét bảng dang_ky theo chỉ mục phủ (covering index).
-- =============================================================================
SET @ma_hk = '20262' COLLATE utf8mb4_unicode_ci;

WITH dk_lop AS (
    SELECT lop_hp_id,
           SUM(trang_thai = 'DA_DANG_KY') AS da_dang_ky,
           SUM(trang_thai = 'DA_HUY')     AS da_huy
    FROM dang_ky
    GROUP BY lop_hp_id
)
SELECT  lhp.ma_lop_hp,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi                                                   AS so_tc,
        COALESCE(CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten), '(Chưa phân công)') AS giang_vien,
        (SELECT GROUP_CONCAT(
                    CONCAT(IF(lh.thu = 8, 'CN', CONCAT('T', lh.thu)),
                           ' tiết ', lh.tiet_bat_dau, '-', lh.tiet_bat_dau + lh.so_tiet - 1,
                           ' (', p.ma_phong, ')')
                    ORDER BY lh.buoi_so SEPARATOR '; ')
         FROM lich_hoc lh JOIN phong_hoc p ON p.phong_id = lh.phong_id
         WHERE lh.lop_hp_id = lhp.lop_hp_id)                            AS lich_hoc,
        lhp.si_so_toi_da                                                AS suc_chua,
        COALESCE(dk.da_dang_ky, 0)                                      AS da_dang_ky,
        lhp.si_so_hien_tai                                              AS bo_dem_si_so,
        IF(lhp.si_so_hien_tai = COALESCE(dk.da_dang_ky, 0), 'Khớp', 'LỆCH')   AS doi_soat_br08,
        COALESCE(dk.da_huy, 0)                                          AS luot_da_huy,
        GREATEST(lhp.si_so_toi_da - COALESCE(dk.da_dang_ky, 0), 0)      AS con_trong,
        ROUND(100 * COALESCE(dk.da_dang_ky, 0) / lhp.si_so_toi_da, 1)   AS ty_le_lap_day,
        CASE
            WHEN lhp.trang_thai = 'DA_KHOA_DK' OR COALESCE(dk.da_dang_ky, 0) >= lhp.si_so_toi_da
                 THEN 'Đã đầy'
            WHEN COALESCE(dk.da_dang_ky, 0) < lhp.si_so_toi_thieu
                 THEN 'Chưa đủ sĩ số tối thiểu'
            ELSE 'Còn chỗ'
        END                                                             AS tinh_trang
FROM lop_hoc_phan lhp
JOIN hoc_ky       hk ON hk.hoc_ky_id   = lhp.hoc_ky_id
JOIN hoc_phan     hp ON hp.hoc_phan_id = lhp.hoc_phan_id
LEFT JOIN giang_vien gv ON gv.giang_vien_id = lhp.giang_vien_id
LEFT JOIN dk_lop  dk ON dk.lop_hp_id   = lhp.lop_hp_id
WHERE hk.ma_hoc_ky = @ma_hk
  AND lhp.trang_thai IN ('MO_DANG_KY', 'DA_KHOA_DK')
ORDER BY ty_le_lap_day DESC, lhp.ma_lop_hp;


-- =============================================================================
-- Q02. Thời khóa biểu cá nhân của một sinh viên trong một học kỳ
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Cho mã sinh viên @ma_sv và học kỳ @ma_hk_tkb, in thời khóa biểu theo tuần (UC14):
--   thứ, giờ học (tính từ tiết), tiết, học phần, số TC, nhóm lớp, phòng, loại buổi
--   (lý thuyết/thực hành), tuần học, giảng viên; kèm tổng số tín chỉ trong kỳ.
--   Chỉ tính lượt đăng ký còn hiệu lực (DA_DANG_KY).
--   Bộ demo: SV 2401010001 – Nguyễn Văn An, HK 20261. (Bộ 10k/100k: đổi @ma_sv,
--   ví dụ lấy bằng: SELECT ma_sv FROM sinh_vien WHERE ma_sv LIKE '24%' LIMIT 1;)
-- KỸ THUẬT:
--   • JOIN nhiều bảng (8 bảng) theo chuỗi khóa ngoại: sinh_vien → dang_ky → lop_hoc_phan
--     → lich_hoc (thực thể yếu, nối bằng phần khóa lop_hp_id) → phong_hoc, hoc_phan, giang_vien, hoc_ky.
--   • CTE tính tổng tín chỉ rồi CROSS JOIN 1 dòng vào kết quả.
--   • ELT/CASE đổi số thứ → tên thứ; hàm thời gian SEC_TO_TIME/TIME_FORMAT tính giờ
--     bắt đầu – kết thúc từ số tiết (tiết 1 = 07:00, tiết 7 = 13:00, mỗi tiết 50 phút).
--   • Bảng dẫn xuất LATERAL (MySQL 8.0.14+) tính giờ bắt đầu cho từng buổi.
--   • ORDER BY theo thứ rồi tiết để ra đúng trình tự trong tuần.
-- GIẢI THÍCH: điều kiện lọc đặt trên khóa duy nhất (ma_sv, ma_hoc_ky) nên MySQL đọc rất ít
--   dòng: uq_sv_ma → uq_dk_sv_lhp (sinh_vien_id là cột đầu) → PK các bảng còn lại.
-- =============================================================================
SET @ma_sv = '2401010001' COLLATE utf8mb4_unicode_ci;
SET @ma_hk_tkb = '20261' COLLATE utf8mb4_unicode_ci;

WITH dk_hieu_luc AS (
    SELECT d.lop_hp_id, l.hoc_phan_id
    FROM sinh_vien sv
    JOIN dang_ky d       ON d.sinh_vien_id = sv.sinh_vien_id AND d.trang_thai = 'DA_DANG_KY'
    JOIN lop_hoc_phan l  ON l.lop_hp_id = d.lop_hp_id
    JOIN hoc_ky hk       ON hk.hoc_ky_id = l.hoc_ky_id
    WHERE sv.ma_sv = @ma_sv AND hk.ma_hoc_ky = @ma_hk_tkb
),
tong AS (
    SELECT SUM(hp.so_tin_chi) AS tong_tc, COUNT(*) AS so_hoc_phan
    FROM dk_hieu_luc x JOIN hoc_phan hp ON hp.hoc_phan_id = x.hoc_phan_id
)
SELECT  ELT(lh.thu - 1, 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật') AS thu,
        CONCAT(TIME_FORMAT(SEC_TO_TIME(t.bat_dau), '%H:%i'), ' – ',
               TIME_FORMAT(SEC_TO_TIME(t.bat_dau + lh.so_tiet * 50 * 60), '%H:%i'))          AS gio_hoc,
        CONCAT(lh.tiet_bat_dau, '–', lh.tiet_bat_dau + lh.so_tiet - 1)                      AS tiet,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi                                                                       AS so_tc,
        l.ma_lop_hp,
        p.ma_phong,
        CASE p.loai_phong WHEN 'THUC_HANH' THEN 'Thực hành' WHEN 'HOI_TRUONG' THEN 'Hội trường'
                          ELSE 'Lý thuyết' END                                              AS loai_buoi,
        CONCAT('Tuần ', lh.tuan_bat_dau, '–', lh.tuan_ket_thuc)                             AS tuan_hoc,
        COALESCE(CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten), '(Chưa phân công)')        AS giang_vien,
        tong.so_hoc_phan,
        tong.tong_tc
FROM dk_hieu_luc x
JOIN lop_hoc_phan l  ON l.lop_hp_id = x.lop_hp_id
JOIN hoc_phan hp     ON hp.hoc_phan_id = l.hoc_phan_id
JOIN lich_hoc lh     ON lh.lop_hp_id = l.lop_hp_id
JOIN phong_hoc p     ON p.phong_id = lh.phong_id
LEFT JOIN giang_vien gv ON gv.giang_vien_id = l.giang_vien_id
CROSS JOIN tong
CROSS JOIN LATERAL (
    SELECT IF(lh.tiet_bat_dau <= 6,
              7 * 3600  + (lh.tiet_bat_dau - 1) * 50 * 60,
              13 * 3600 + (lh.tiet_bat_dau - 7) * 50 * 60) AS bat_dau
) AS t
ORDER BY lh.thu, lh.tiet_bat_dau, hp.ma_hp;


-- =============================================================================
-- Q06. Rà soát đăng ký vi phạm điều kiện học phần (tiên quyết / học trước / song hành)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong học kỳ @ma_hk_xet (mặc định 20262), tìm các lượt đăng ký (chưa hủy) mà
--   sinh viên CHƯA thỏa điều kiện của học phần (BR06), theo 3 loại trong hoc_phan_dieu_kien:
--     TIEN_QUYET – phải ĐẠT (điểm tổng kết ≥ 4.0) học phần điều kiện ở một kỳ trước;
--     HOC_TRUOC  – phải ĐÃ HỌC (có điểm thi, đạt hay không) ở một kỳ trước;
--     SONG_HANH  – phải đã học ở kỳ trước HOẶC đang đăng ký cùng kỳ.
--   Phân biệt mức độ: "VI PHẠM" (chưa từng học / đã học nhưng trượt / đã hủy) với
--   "CHỜ KẾT QUẢ" (học phần điều kiện đang học ở kỳ trước, điểm chưa công bố).
--   Bộ demo: SV Trần Thị Bình trượt IT2008 nhưng đăng ký SE3204 → VI PHẠM.
--   Dùng để kiểm toán dữ liệu / đối chiếu với kiểm tra BR06 trong thủ tục đăng ký (UC12).
-- KỸ THUẬT:
--   • Nhiều CTE nối tiếp (hk_xet → lich_su → dk_ky), CTE dk_ky được tham chiếu 2 lần.
--   • Tổng hợp có điều kiện MAX(CASE ...) để "gập" nhiều lần học (học lại) của cùng
--     một học phần thành các cờ da_dat / da_co_diem / dang_cho_diem.
--   • JOIN bảng tự tham chiếu hoc_phan_dieu_kien với hoc_phan 2 lần (2 vai trò, 2 bí danh).
--   • LEFT JOIN + kiểm tra NULL (anti-join) và NOT EXISTS tương quan cho loại SONG_HANH.
--   • Điều kiện WHERE kết hợp OR theo từng loại điều kiện; CASE sinh lý do và mức độ.
-- GIẢI THÍCH: lich_su chỉ xét các kỳ bắt đầu TRƯỚC kỳ đang xét (so sánh ngay_bat_dau) nên
--   câu lệnh dùng được cho bất kỳ học kỳ nào, kể cả để kiểm toán dữ liệu quá khứ.
-- =============================================================================
SET @ma_hk_xet = '20262' COLLATE utf8mb4_unicode_ci;

WITH hk_xet AS (
    SELECT hoc_ky_id, ngay_bat_dau FROM hoc_ky WHERE ma_hoc_ky = @ma_hk_xet
),
lich_su AS (            -- quá trình học ở các kỳ TRƯỚC kỳ xét, gộp theo (SV, học phần)
    SELECT d.sinh_vien_id,
           l.hoc_phan_id,
           MAX(CASE WHEN kq.diem_thi IS NOT NULL
                     AND ROUND(kq.diem_qua_trinh * hp.ty_le_qua_trinh
                               + kq.diem_thi * (1 - hp.ty_le_qua_trinh), 1) >= 4.0
                    THEN 1 ELSE 0 END)                       AS da_dat,
           MAX(kq.diem_thi IS NOT NULL)                       AS da_co_diem,
           MAX(kq.diem_thi IS NULL)                           AS dang_cho_diem
    FROM dang_ky d
    JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
    JOIN hoc_ky h       ON h.hoc_ky_id = l.hoc_ky_id
    JOIN hoc_phan hp    ON hp.hoc_phan_id = l.hoc_phan_id
    LEFT JOIN ket_qua_hoc_tap kq ON kq.dang_ky_id = d.dang_ky_id
                                AND l.diem_cong_bo_luc IS NOT NULL     -- chỉ điểm đã công bố
    WHERE d.trang_thai <> 'DA_HUY'
      AND h.ngay_bat_dau < (SELECT ngay_bat_dau FROM hk_xet)
    GROUP BY d.sinh_vien_id, l.hoc_phan_id
),
dk_ky AS (              -- các lượt đăng ký còn hiệu lực trong kỳ xét
    SELECT d.dang_ky_id, d.sinh_vien_id, d.trang_thai, l.hoc_phan_id, l.ma_lop_hp
    FROM dang_ky d
    JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
    WHERE l.hoc_ky_id = (SELECT hoc_ky_id FROM hk_xet)
      AND d.trang_thai <> 'DA_HUY'
)
SELECT  sv.ma_sv,
        CONCAT(sv.ho_dem, ' ', sv.ten)          AS ho_ten,
        lhc.ma_lop                              AS lop_hanh_chinh,
        dk.ma_lop_hp,
        hp.ma_hp,
        hp.ten_hp,
        dkien.ma_hp                             AS ma_hp_dieu_kien,
        dkien.ten_hp                            AS ten_hp_dieu_kien,
        hpdk.loai_dieu_kien,
        CASE
            WHEN ls.sinh_vien_id IS NULL                       THEN 'Chưa từng học học phần điều kiện'
            WHEN ls.da_co_diem = 0 AND ls.dang_cho_diem = 1    THEN 'Đang học / chưa công bố điểm'
            WHEN ls.da_dat = 0                                 THEN 'Đã học nhưng chưa đạt (< 4.0)'
        END                                     AS ly_do,
        CASE
            WHEN ls.da_co_diem = 0 AND ls.dang_cho_diem = 1 THEN 'CHỜ KẾT QUẢ'
            ELSE 'VI PHẠM'
        END                                     AS muc_do,
        dk.trang_thai                           AS trang_thai_dang_ky
FROM dk_ky dk
JOIN hoc_phan_dieu_kien hpdk ON hpdk.hoc_phan_id = dk.hoc_phan_id
JOIN hoc_phan hp             ON hp.hoc_phan_id   = dk.hoc_phan_id
JOIN hoc_phan dkien          ON dkien.hoc_phan_id = hpdk.hoc_phan_dk_id
JOIN sinh_vien sv            ON sv.sinh_vien_id  = dk.sinh_vien_id
JOIN lop_hanh_chinh lhc      ON lhc.lop_id       = sv.lop_id
LEFT JOIN lich_su ls         ON ls.sinh_vien_id  = dk.sinh_vien_id
                            AND ls.hoc_phan_id   = hpdk.hoc_phan_dk_id
WHERE (hpdk.loai_dieu_kien = 'TIEN_QUYET' AND COALESCE(ls.da_dat, 0) = 0)
   OR (hpdk.loai_dieu_kien = 'HOC_TRUOC'  AND COALESCE(ls.da_co_diem, 0) = 0)
   OR (hpdk.loai_dieu_kien = 'SONG_HANH'  AND ls.sinh_vien_id IS NULL
       AND NOT EXISTS (SELECT 1 FROM dk_ky x
                       WHERE x.sinh_vien_id = dk.sinh_vien_id
                         AND x.hoc_phan_id  = hpdk.hoc_phan_dk_id))
ORDER BY muc_do DESC, lhc.ma_lop, sv.ma_sv, hp.ma_hp;


-- =============================================================================
-- Q20. Xếp hạng GPA tích lũy (thang 4) trong từng lớp hành chính — Top 3 mỗi lớp
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Với mỗi lớp hành chính có ít nhất @si_so_min sinh viên đang học đã có điểm,
--   lấy 3 hạng đầu theo GPA tích lũy thang 4 (học phần học lại chỉ lấy LẦN ĐIỂM CAO NHẤT;
--   không tính Giáo dục thể chất – mã PE; chỉ tính điểm đã công bố — BR15). Hiển thị:
--   hạng, GPA, số TC tích lũy (đạt), GPA trung bình của lớp, chênh lệch so với trung bình
--   lớp, xếp loại học lực (UC18, UC20).
-- KỸ THUẬT:
--   • Chuỗi 5 CTE (pipeline): diem → diem_tot_nhat → quy_doi → gpa → xep_hang.
--   • Hàm cửa sổ ROW_NUMBER() OVER (PARTITION BY sv, hp ORDER BY diem DESC) để khử
--     trùng lần học lại; DENSE_RANK(), COUNT() OVER, AVG() OVER (PARTITION BY lớp) để
--     xếp hạng và so sánh với trung bình lớp mà KHÔNG phải GROUP BY làm mất chi tiết.
--   • CASE quy đổi thang 10 → thang 4 → xếp loại; trung bình có trọng số
--     SUM(tc × điểm) / SUM(tc); tổng có điều kiện cho TC tích lũy.
--   • Lọc trên kết quả hàm cửa sổ ở truy vấn ngoài (không đặt được trong WHERE cùng cấp).
-- =============================================================================
SET @si_so_min = 5;

WITH diem AS (
    SELECT d.sinh_vien_id,
           l.hoc_phan_id,
           hp.so_tin_chi,
           ROUND(kq.diem_qua_trinh * hp.ty_le_qua_trinh
                 + kq.diem_thi * (1 - hp.ty_le_qua_trinh), 1) AS diem_10
    FROM ket_qua_hoc_tap kq
    JOIN dang_ky d      ON d.dang_ky_id = kq.dang_ky_id
    JOIN lop_hoc_phan l ON l.lop_hp_id  = d.lop_hp_id
    JOIN hoc_phan hp    ON hp.hoc_phan_id = l.hoc_phan_id
    WHERE kq.diem_thi IS NOT NULL
      AND l.diem_cong_bo_luc IS NOT NULL
      AND d.trang_thai = 'DA_DANG_KY'
      AND hp.ma_hp NOT LIKE 'PE%'
),
diem_tot_nhat AS (
    SELECT diem.*,
           ROW_NUMBER() OVER (PARTITION BY sinh_vien_id, hoc_phan_id ORDER BY diem_10 DESC) AS lan
    FROM diem
),
quy_doi AS (
    SELECT sinh_vien_id, so_tin_chi, diem_10,
           CASE WHEN diem_10 >= 8.5 THEN 4.0
                WHEN diem_10 >= 8.0 THEN 3.5
                WHEN diem_10 >= 7.0 THEN 3.0
                WHEN diem_10 >= 6.5 THEN 2.5
                WHEN diem_10 >= 5.5 THEN 2.0
                WHEN diem_10 >= 5.0 THEN 1.5
                WHEN diem_10 >= 4.0 THEN 1.0
                ELSE 0.0 END AS diem_4
    FROM diem_tot_nhat
    WHERE lan = 1
),
gpa AS (
    SELECT sinh_vien_id,
           SUM(so_tin_chi * diem_4) / SUM(so_tin_chi)              AS gpa4,
           SUM(CASE WHEN diem_10 >= 4.0 THEN so_tin_chi ELSE 0 END) AS tc_tich_luy
    FROM quy_doi
    GROUP BY sinh_vien_id
),
xep_hang AS (
    SELECT lhc.ma_lop,
           sv.ma_sv,
           CONCAT(sv.ho_dem, ' ', sv.ten)                                    AS ho_ten,
           g.gpa4,
           g.tc_tich_luy,
           DENSE_RANK() OVER (PARTITION BY sv.lop_id ORDER BY g.gpa4 DESC) AS hang,
           COUNT(*)     OVER (PARTITION BY sv.lop_id)                       AS so_sv_co_diem,
           AVG(g.gpa4)  OVER (PARTITION BY sv.lop_id)                       AS gpa_tb_lop
    FROM gpa g
    JOIN sinh_vien sv       ON sv.sinh_vien_id = g.sinh_vien_id
    JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id
    WHERE sv.trang_thai = 'DANG_HOC'
)
SELECT  ma_lop,
        hang,
        ma_sv,
        ho_ten,
        ROUND(gpa4, 2)                    AS gpa_he_4,
        tc_tich_luy,
        so_sv_co_diem,
        ROUND(gpa_tb_lop, 2)              AS gpa_tb_lop,
        ROUND(gpa4 - gpa_tb_lop, 2)       AS chenh_lech_tb_lop,
        CASE WHEN gpa4 >= 3.6 THEN 'Xuất sắc'
             WHEN gpa4 >= 3.2 THEN 'Giỏi'
             WHEN gpa4 >= 2.5 THEN 'Khá'
             WHEN gpa4 >= 2.0 THEN 'Trung bình'
             WHEN gpa4 >= 1.0 THEN 'Yếu'
             ELSE 'Kém' END               AS xep_loai
FROM xep_hang
WHERE hang <= 3
  AND so_sv_co_diem >= @si_so_min
ORDER BY ma_lop, hang, ma_sv;
