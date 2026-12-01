 quynhanhninh67-ship-it-patch-25
-- =====================================================================
-- BO TRUY VAN CA NHAN (#5): Q03, Q04, Q11, Q16
-- Luu y: Doi chieu ten bang/cot voi schema thuc te truoc khi chay tren MySQL.
-- =====================================================================

-- [Q03] Danh sach lop hoc phan dang mo kem so cho con lai trong 1 hoc ky
-- Tham so mau: @semester_id = 1
SELECT
    cs.id                 AS class_section_id,
    cs.class_code,
    s.subject_code,
    s.subject_name,
    s.credits,
    cs.max_capacity,
    cs.enrolled_count,
    GREATEST(cs.max_capacity - cs.enrolled_count, 0) AS remaining_seats,
    cs.status
FROM class_sections cs
JOIN subjects s ON s.id = cs.subject_id
WHERE cs.semester_id = 1
  AND cs.status = 'OPEN'
ORDER BY s.subject_code, cs.class_code;

-- [Q04] Kiem tra sinh vien co bi trung lich hoc hay khong khi dang ky lop moi
-- Tham so mau: @student_id = 1, @target_class_section_id = 10
SELECT
    existing_sch.day_of_week,
    existing_sch.start_period,
    existing_sch.end_period,
    existing_cs.class_code AS conflicting_class_code,
    existing_sub.subject_name AS conflicting_subject_name
FROM enrollments e
JOIN class_sections existing_cs ON existing_cs.id = e.class_section_id
JOIN subjects existing_sub ON existing_sub.id = existing_cs.subject_id
JOIN class_schedules existing_sch ON existing_sch.class_section_id = existing_cs.id
JOIN class_schedules target_sch ON target_sch.class_section_id = 10
JOIN class_sections target_cs ON target_cs.id = 10
WHERE e.student_id = 1
  AND e.status = 'REGISTERED'
  AND existing_cs.semester_id = target_cs.semester_id
  AND existing_sch.day_of_week = target_sch.day_of_week
  AND existing_sch.start_period <= target_sch.end_period
  AND existing_sch.end_period >= target_sch.start_period;

-- [Q11] Danh sach lop hoc phan duoc phan cong giang day trong hoc ky
-- Tham so mau: @lecturer_id = 1, @semester_id = 1
SELECT
    cs.id             AS class_section_id,
    cs.class_code,
    s.subject_code,
    s.subject_name,
    s.credits,
    cs.max_capacity,
    cs.enrolled_count,
    cs.status
FROM class_sections cs
JOIN subjects s ON s.id = cs.subject_id
WHERE cs.lecturer_id = 1
  AND cs.semester_id = 1
ORDER BY s.subject_code, cs.class_code;

-- [Q16] Nhap / cap nhat diem qua trinh va cuoi ky cho sinh vien (truoc khi cong bo)
-- Tham so mau: @enrollment_id = 1, @midterm_score = 8.0, @final_score = 8.5
UPDATE grades g
JOIN enrollments e ON e.id = g.enrollment_id
SET
    g.midterm_score = 8.0,
    g.final_score   = 8.5,
    g.updated_at    = CURRENT_TIMESTAMP
WHERE g.enrollment_id = 1
  AND g.is_published = 0;
=======
-- File lưu các câu truy vấn SQL phục vụ báo cáo, thống kê và kiểm tra dữ liệu
-- =============================================================================
-- database/queries.sql — Hệ thống Đăng ký Học phần (DT04, CSDL dang_ky_hoc_phan, MySQL 8.0.16+)
-- Phân công (CONTRIBUTING.md):
--   Nguyễn Hoàng Anh : Q01, Q02, Q06, Q20  (đã có trong file này)
--   Ninh Quỳnh Anh   : Q03, Q04, Q11, Q16
--   Lê Duy Anh       : Q07, Q09, Q10, Q18  (đã có trong file này)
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
--   "CHỜ KẾT QUẢ" (học phần điều kiện đang học ở kỳ trước, điểm chưa công bố — kể cả học lại).
--   Định nghĩa này trùng với hàm fn_check_prerequisites (database/programmability/functions.sql):
--   lượt đăng ký có mức "VI PHẠM" ⇔ fn_check_prerequisites(...) khác NULL.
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
           MAX(l.diem_cong_bo_luc IS NULL)                    AS dang_cho_diem   -- đang học, chưa công bố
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
            WHEN ls.dang_cho_diem = 1                          THEN 'Đang học / chưa công bố điểm'
            WHEN ls.da_dat = 0                                 THEN 'Đã học nhưng chưa đạt (< 4.0)'
        END                                     AS ly_do,
        CASE
            WHEN ls.dang_cho_diem = 1 THEN 'CHỜ KẾT QUẢ'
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
-- Q07. Thống kê lượt đăng ký theo ngày × khóa trong đợt đăng ký – tìm giờ cao điểm
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong Đợt 1 của học kỳ @ma_hk_tk (mặc định 20262 – đang mở), mỗi ngày mỗi khóa có bao
--   nhiêu lượt đăng ký, bao nhiêu sinh viên, bao nhiêu lượt bị hủy; tổng phụ theo ngày và tổng
--   toàn đợt; mỗi ngày giờ nào cao điểm nhất (để DBA/phòng đào tạo chuẩn bị tài nguyên, giãn đợt).
-- KỸ THUẬT:
--   • GROUP BY … WITH ROLLUP + hàm GROUPING() để sinh dòng tổng phụ / tổng cộng và gắn nhãn.
--   • Hàm cửa sổ ROW_NUMBER() OVER (PARTITION BY ngày ORDER BY số lượt DESC) chọn giờ cao điểm;
--     SUM() OVER () tính tỷ lệ % so với toàn đợt.
--   • Lọc theo khoảng thời gian của đợt (thoi_gian_dang_ky BETWEEN …) → dùng chỉ mục phủ
--     ix_dk_thoi_gian (database/performance/indexes.sql, truy vấn P1 trong explain_benchmark.md).
--   • COUNT(DISTINCT), SUM(điều kiện), DATE()/HOUR(), CTE nhiều bước.
-- GIẢI THÍCH: dot lấy khung thời gian Đợt 1 của mọi khóa; dk lọc lượt đăng ký trong khung đó thuộc
--   đúng học kỳ; tk gom theo (ngày, khóa) WITH ROLLUP; cao_diem xếp hạng giờ trong từng ngày; câu
--   cuối ghép giờ cao điểm vào dòng tổng phụ của ngày.
-- =============================================================================
SET @ma_hk_tk = '20262' COLLATE utf8mb4_unicode_ci;

WITH dot AS (
    SELECT h.hoc_ky_id, MIN(t.bat_dau) AS tu, MAX(t.ket_thuc) AS den
    FROM dot_dang_ky t JOIN hoc_ky h ON h.hoc_ky_id = t.hoc_ky_id
    WHERE h.ma_hoc_ky = @ma_hk_tk AND t.khoa_ap_dung IS NOT NULL          -- Đợt 1: riêng từng khóa
    GROUP BY h.hoc_ky_id
),
dk AS (
    SELECT d.sinh_vien_id, d.trang_thai, d.thoi_gian_dang_ky, lhc.nam_nhap_hoc
    FROM dot
    JOIN dang_ky d          ON d.thoi_gian_dang_ky BETWEEN dot.tu AND dot.den
    JOIN lop_hoc_phan l     ON l.lop_hp_id = d.lop_hp_id AND l.hoc_ky_id = dot.hoc_ky_id
    JOIN sinh_vien s        ON s.sinh_vien_id = d.sinh_vien_id
    JOIN lop_hanh_chinh lhc ON lhc.lop_id = s.lop_id
),
tk AS (
    SELECT DATE(thoi_gian_dang_ky)          AS ngay,
           nam_nhap_hoc                     AS khoa,
           GROUPING(DATE(thoi_gian_dang_ky)) AS g_ngay,
           GROUPING(nam_nhap_hoc)           AS g_khoa,
           COUNT(*)                         AS so_luot,
           COUNT(DISTINCT sinh_vien_id)     AS so_sv,
           SUM(trang_thai = 'DA_HUY')       AS so_huy
    FROM dk
    GROUP BY DATE(thoi_gian_dang_ky), nam_nhap_hoc WITH ROLLUP
),
cao_diem AS (
    SELECT DATE(thoi_gian_dang_ky) AS ngay, HOUR(thoi_gian_dang_ky) AS gio, COUNT(*) AS so_luot_gio,
           ROW_NUMBER() OVER (PARTITION BY DATE(thoi_gian_dang_ky) ORDER BY COUNT(*) DESC, HOUR(thoi_gian_dang_ky)) AS hang
    FROM dk
    GROUP BY DATE(thoi_gian_dang_ky), HOUR(thoi_gian_dang_ky)
)
SELECT  IF(tk.g_ngay = 1, 'TỔNG CỘNG', DATE_FORMAT(tk.ngay, '%d/%m/%Y'))           AS ngay,
        CASE WHEN tk.g_ngay = 1 THEN 'Toàn đợt'
             WHEN tk.g_khoa = 1 THEN 'Cả ngày'
             ELSE CONCAT('K', tk.khoa) END                                        AS khoa,
        tk.so_luot,
        tk.so_sv,
        tk.so_huy,
        ROUND(100 * tk.so_luot / SUM(IF(tk.g_ngay = 1, tk.so_luot, 0)) OVER (), 1) AS ty_le_phan_tram,
        IF(tk.g_khoa = 1 AND tk.g_ngay = 0,
           CONCAT(LPAD(cd.gio, 2, '0'), 'h–', LPAD(cd.gio + 1, 2, '0'), 'h (', cd.so_luot_gio, ' lượt)'), NULL) AS gio_cao_diem
FROM tk
LEFT JOIN cao_diem cd ON cd.ngay = tk.ngay AND cd.hang = 1
ORDER BY tk.g_ngay, tk.ngay, tk.g_khoa, tk.khoa;


-- =============================================================================
-- Q09. Sinh viên đang bị khóa đăng ký và mức ảnh hưởng tới học kỳ đang mở (UC10, BR04)
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Tại thời điểm @thoi_diem_xet, sinh viên nào đang bị khóa đăng ký (student_holds còn hiệu
--   lực)? Cho biết loại khóa, lý do, cán bộ khóa, đã khóa bao nhiêu ngày, đã từng bị khóa mấy lần
--   trước đó, số tín chỉ bắt buộc của học kỳ @ma_hk_mo theo CTĐT mà sinh viên đang bỏ lỡ, và mức ưu
--   tiên xử lý — để phòng đào tạo liên hệ gỡ khóa trước khi hết đợt đăng ký.
-- KỸ THUẬT:
--   • Điều kiện "còn hiệu lực" theo thời gian: thoi_gian_go IS NULL AND bat_dau <= t AND (ket_thuc IS NULL OR ket_thuc > t).
--   • JOIN 6 bảng + LEFT JOIN tai_khoan (người khóa); TIMESTAMPDIFF tính số ngày.
--   • Truy vấn con tương quan: số lần khóa trước đó; số TC bắt buộc trong CTĐT ở "kỳ thứ k" của SV
--     (k tính từ năm nhập học và mã học kỳ) mà SV chưa đăng ký.
--   • Hàm cửa sổ COUNT() OVER (PARTITION BY loai_khoa) — số SV cùng loại khóa, không mất chi tiết dòng.
--   • CASE xếp mức ưu tiên; ORDER BY theo mức ưu tiên rồi số TC bỏ lỡ.
-- =============================================================================
SET @thoi_diem_xet = '2026-12-01 10:00:00';
SET @ma_hk_mo = '20262' COLLATE utf8mb4_unicode_ci;

WITH hk AS (
    SELECT hoc_ky_id, CAST(LEFT(ma_hoc_ky, 4) AS UNSIGNED) AS nam, so_thu_tu FROM hoc_ky WHERE ma_hoc_ky = @ma_hk_mo
),
khoa_hieu_luc AS (
    SELECT h.*
    FROM student_holds h
    WHERE h.thoi_gian_go IS NULL
      AND h.bat_dau <= @thoi_diem_xet
      AND (h.ket_thuc IS NULL OR h.ket_thuc > @thoi_diem_xet)
),
chi_tiet AS (
    SELECT  sv.ma_sv,
            CONCAT(sv.ho_dem, ' ', sv.ten)                                        AS ho_ten,
            lhc.ma_lop,
            kh.loai_khoa,
            kh.ly_do,
            COALESCE(tk.ten_hien_thi, '(hệ thống)')                               AS nguoi_khoa,
            DATE_FORMAT(kh.bat_dau, '%d/%m/%Y')                                   AS ngay_khoa,
            TIMESTAMPDIFF(DAY, kh.bat_dau, @thoi_diem_xet)                        AS so_ngay_da_khoa,
            IFNULL(DATE_FORMAT(kh.ket_thuc, '%d/%m/%Y'), 'Đến khi gỡ')             AS het_han,
            (SELECT COUNT(*) FROM student_holds h2
              WHERE h2.sinh_vien_id = kh.sinh_vien_id AND h2.hold_id <> kh.hold_id) AS so_lan_khoa_truoc,
            (SELECT COALESCE(SUM(hp.so_tin_chi), 0)
               FROM chuong_trinh_dao_tao c JOIN hoc_phan hp ON hp.hoc_phan_id = c.hoc_phan_id
              WHERE c.nganh_id = lhc.nganh_id AND c.loai_hp = 'BAT_BUOC'
                AND c.hoc_ky_goi_y = (hk.nam - lhc.nam_nhap_hoc) * 2 + hk.so_thu_tu
                AND NOT EXISTS (SELECT 1 FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                                 WHERE d.sinh_vien_id = sv.sinh_vien_id AND d.trang_thai = 'DA_DANG_KY'
                                   AND l.hoc_ky_id = hk.hoc_ky_id AND l.hoc_phan_id = c.hoc_phan_id)) AS tc_bat_buoc_bo_lo,
            COUNT(*) OVER (PARTITION BY kh.loai_khoa)                             AS so_sv_cung_loai
    FROM khoa_hieu_luc kh
    CROSS JOIN hk
    JOIN sinh_vien sv       ON sv.sinh_vien_id = kh.sinh_vien_id
    JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id
    LEFT JOIN tai_khoan tk  ON tk.tai_khoan_id = kh.nguoi_tao_id
)
SELECT  chi_tiet.*,
        CASE WHEN loai_khoa = 'KY_LUAT'                          THEN '4 - Theo quyết định kỷ luật'
             WHEN tc_bat_buoc_bo_lo >= 10                        THEN '1 - Gấp: bỏ lỡ nhiều TC bắt buộc'
             WHEN loai_khoa IN ('HOC_PHI', 'HANH_CHINH')         THEN '2 - Nhắc hoàn thành nghĩa vụ'
             ELSE                                                     '3 - Tư vấn học vụ' END AS muc_uu_tien
FROM chi_tiet
ORDER BY muc_uu_tien, tc_bat_buoc_bo_lo DESC, ma_sv;


-- =============================================================================
-- Q10. Lịch sử điều chỉnh điểm sau công bố (UC19, BR14) – đọc nhật ký JSON
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong khoảng [@tu_ngay, @den_ngay), liệt kê mọi lần sửa điểm SAU khi đã công bố:
--   sinh viên, học phần, lớp, điểm thi/điểm QT trước → sau, điểm tổng kết trước → sau, kết quả có
--   đổi từ "Không đạt" sang "Đạt" (hoặc ngược lại) không, ai sửa, lý do; kèm số lần mỗi cán bộ đã sửa
--   trong kỳ báo cáo — phục vụ thanh tra/kiểm soát việc sửa điểm.
-- KỸ THUẬT:
--   • Hàm JSON: toán tử ->> (JSON_UNQUOTE(JSON_EXTRACT())) đọc du_lieu_cu / du_lieu_moi của audit_logs,
--     CAST(... AS DECIMAL(4,2)); COALESCE khi bản ghi cũ không lưu điểm QT.
--   • JOIN theo khóa lưu dạng chuỗi: d.dang_ky_id = CAST(a.khoa_ban_ghi AS UNSIGNED).
--   • Lọc hanh_dong + khoảng thời gian dùng chỉ mục ix_audit_hd_tg (hanh_dong, thoi_gian).
--   • Biểu thức tính điểm tổng kết từ trọng số học phần; CASE so sánh trạng thái đạt;
--     COUNT() OVER (PARTITION BY người sửa) — số lần sửa của từng cán bộ.
-- =============================================================================
SET @tu_ngay  = '2023-01-01 00:00:00';
SET @den_ngay = '2027-01-01 00:00:00';

WITH sua AS (
    SELECT  a.audit_id, a.thoi_gian, a.tai_khoan_id, a.ly_do,
            CAST(a.khoa_ban_ghi AS UNSIGNED)                                   AS dang_ky_id,
            CAST(a.du_lieu_cu  ->> '$.diem_thi' AS DECIMAL(4,2))              AS thi_cu,
            CAST(a.du_lieu_moi ->> '$.diem_thi' AS DECIMAL(4,2))              AS thi_moi,
            CAST(a.du_lieu_cu  ->> '$.diem_qua_trinh' AS DECIMAL(4,2))        AS qt_cu_json,
            CAST(a.du_lieu_moi ->> '$.diem_qua_trinh' AS DECIMAL(4,2))        AS qt_moi_json
    FROM audit_logs a
    WHERE a.hanh_dong = 'SUA_DIEM_SAU_CONG_BO'
      AND a.thoi_gian >= @tu_ngay AND a.thoi_gian < @den_ngay
),
tinh AS (
    SELECT  s.*, sv.ma_sv, CONCAT(sv.ho_dem, ' ', sv.ten) AS ho_ten, hp.ma_hp, hp.ten_hp, l.ma_lop_hp,
            COALESCE(s.qt_cu_json,  k.diem_qua_trinh) AS qt_cu,
            COALESCE(s.qt_moi_json, k.diem_qua_trinh) AS qt_moi,
            hp.ty_le_qua_trinh AS w,
            COALESCE(t.ten_hien_thi, t.ten_dang_nhap, '(hệ thống)') AS nguoi_sua
    FROM sua s
    JOIN dang_ky d          ON d.dang_ky_id = s.dang_ky_id
    JOIN ket_qua_hoc_tap k  ON k.dang_ky_id = d.dang_ky_id
    JOIN sinh_vien sv       ON sv.sinh_vien_id = d.sinh_vien_id
    JOIN lop_hoc_phan l     ON l.lop_hp_id = d.lop_hp_id
    JOIN hoc_phan hp        ON hp.hoc_phan_id = l.hoc_phan_id
    LEFT JOIN tai_khoan t   ON t.tai_khoan_id = s.tai_khoan_id
)
SELECT  DATE_FORMAT(thoi_gian, '%d/%m/%Y %H:%i')                              AS thoi_gian_sua,
        ma_sv, ho_ten, ma_hp, ten_hp, ma_lop_hp,
        CONCAT(qt_cu, ' → ', qt_moi)                                          AS diem_qt,
        CONCAT(thi_cu, ' → ', thi_moi)                                        AS diem_thi,
        ROUND(qt_cu * w + thi_cu * (1 - w), 1)                                AS tong_ket_cu,
        ROUND(qt_moi * w + thi_moi * (1 - w), 1)                              AS tong_ket_moi,
        CASE WHEN ROUND(qt_cu * w + thi_cu * (1 - w), 1) < 4 AND ROUND(qt_moi * w + thi_moi * (1 - w), 1) >= 4
                  THEN 'Không đạt → Đạt'
             WHEN ROUND(qt_cu * w + thi_cu * (1 - w), 1) >= 4 AND ROUND(qt_moi * w + thi_moi * (1 - w), 1) < 4
                  THEN 'Đạt → Không đạt'
             ELSE 'Không đổi kết quả' END                                     AS thay_doi_ket_qua,
        nguoi_sua,
        COUNT(*) OVER (PARTITION BY nguoi_sua)                                AS so_lan_sua_cua_can_bo,
        ly_do
FROM tinh
ORDER BY thoi_gian DESC;


-- =============================================================================
-- Q18. Chuỗi học phần điều kiện (đệ quy) của một học phần và tình trạng của sinh viên (BR06)
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Muốn học @ma_hp_dich (mặc định IT3107 – Xử lý ngôn ngữ tự nhiên) thì phải qua những học
--   phần nào, trực tiếp và gián tiếp, ở cấp nào, theo đường đi nào? Với sinh viên @ma_sv_xet, từng
--   học phần trong chuỗi đã đạt / đang học / chưa học — để cố vấn học tập lập lộ trình.
-- KỸ THUẬT:
--   • CTE ĐỆ QUY (WITH RECURSIVE): phần neo = điều kiện trực tiếp; phần đệ quy nối hoc_phan_dieu_kien
--     với chính kết quả cấp trước (đồ thị tự tham chiếu N–N).
--   • Ghi đường đi (CONCAT chuỗi), độ sâu (cap); chặn vòng lặp bằng FIND_IN_SET trên chuỗi id đã đi
--     qua và giới hạn độ sâu – phòng khi dữ liệu cũ lỡ có chu trình (trigger trg_hpdk_bi đã chặn mới).
--   • Gom các đường đi tới cùng 1 học phần: MIN(cap), GROUP_CONCAT(DISTINCT …).
--   • LEFT JOIN view v_bang_diem (điểm đã công bố) + EXISTS kiểm tra đang học → CASE tình trạng.
-- =============================================================================
SET @ma_hp_dich = 'IT3107' COLLATE utf8mb4_unicode_ci;
SET @ma_sv_xet  = '2301010001' COLLATE utf8mb4_unicode_ci;   -- bộ demo: dùng '2401010001'

WITH RECURSIVE chuoi (hoc_phan_id, cap, loai_dieu_kien, duong_di, da_qua) AS (
    SELECT c.hoc_phan_dk_id, 1, c.loai_dieu_kien,
           CAST(CONCAT(goc.ma_hp, ' ← ', dk.ma_hp) AS CHAR(500)),
           CAST(CONCAT(goc.hoc_phan_id, ',', dk.hoc_phan_id) AS CHAR(500))
    FROM hoc_phan goc
    JOIN hoc_phan_dieu_kien c ON c.hoc_phan_id = goc.hoc_phan_id
    JOIN hoc_phan dk          ON dk.hoc_phan_id = c.hoc_phan_dk_id
    WHERE goc.ma_hp = @ma_hp_dich
    UNION ALL
    SELECT c.hoc_phan_dk_id, ch.cap + 1, c.loai_dieu_kien,
           CONCAT(ch.duong_di, ' ← ', dk.ma_hp),
           CONCAT(ch.da_qua, ',', dk.hoc_phan_id)
    FROM chuoi ch
    JOIN hoc_phan_dieu_kien c ON c.hoc_phan_id = ch.hoc_phan_id
    JOIN hoc_phan dk          ON dk.hoc_phan_id = c.hoc_phan_dk_id
    WHERE FIND_IN_SET(c.hoc_phan_dk_id, ch.da_qua) = 0     -- chặn vòng lặp
      AND ch.cap < 15                                      -- chặn độ sâu bất thường
),
gom AS (
    SELECT hoc_phan_id, MIN(cap) AS cap_gan_nhat,
           GROUP_CONCAT(DISTINCT loai_dieu_kien ORDER BY loai_dieu_kien) AS loai,
           GROUP_CONCAT(duong_di ORDER BY cap SEPARATOR ' | ')            AS cac_duong_di
    FROM chuoi
-- File lưu các câu truy vấn SQL phục vụ báo cáo, thống kê và kiểm tra dữ liệu
-- =============================================================================
-- database/queries.sql — Hệ thống Đăng ký Học phần (DT04, CSDL dang_ky_hoc_phan, MySQL 8.0.16+)
-- Phân công (CONTRIBUTING.md):
--   Nguyễn Hoàng Anh : Q01, Q02, Q06, Q20  (đã có trong file này)
--   Ninh Quỳnh Anh   : Q03, Q04, Q11, Q16
--   Lê Duy Anh       : Q07, Q09, Q10, Q18  (đã có trong file này)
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
--   "CHỜ KẾT QUẢ" (học phần điều kiện đang học ở kỳ trước, điểm chưa công bố — kể cả học lại).
--   Định nghĩa này trùng với hàm fn_check_prerequisites (database/programmability/functions.sql):
--   lượt đăng ký có mức "VI PHẠM" ⇔ fn_check_prerequisites(...) khác NULL.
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
           MAX(l.diem_cong_bo_luc IS NULL)                    AS dang_cho_diem   -- đang học, chưa công bố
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
            WHEN ls.dang_cho_diem = 1                          THEN 'Đang học / chưa công bố điểm'
            WHEN ls.da_dat = 0                                 THEN 'Đã học nhưng chưa đạt (< 4.0)'
        END                                     AS ly_do,
        CASE
            WHEN ls.dang_cho_diem = 1 THEN 'CHỜ KẾT QUẢ'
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
-- Q07. Thống kê lượt đăng ký theo ngày × khóa trong đợt đăng ký – tìm giờ cao điểm
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong Đợt 1 của học kỳ @ma_hk_tk (mặc định 20262 – đang mở), mỗi ngày mỗi khóa có bao
--   nhiêu lượt đăng ký, bao nhiêu sinh viên, bao nhiêu lượt bị hủy; tổng phụ theo ngày và tổng
--   toàn đợt; mỗi ngày giờ nào cao điểm nhất (để DBA/phòng đào tạo chuẩn bị tài nguyên, giãn đợt).
-- KỸ THUẬT:
--   • GROUP BY … WITH ROLLUP + hàm GROUPING() để sinh dòng tổng phụ / tổng cộng và gắn nhãn.
--   • Hàm cửa sổ ROW_NUMBER() OVER (PARTITION BY ngày ORDER BY số lượt DESC) chọn giờ cao điểm;
--     SUM() OVER () tính tỷ lệ % so với toàn đợt.
--   • Lọc theo khoảng thời gian của đợt (thoi_gian_dang_ky BETWEEN …) → dùng chỉ mục phủ
--     ix_dk_thoi_gian (database/performance/indexes.sql, truy vấn P1 trong explain_benchmark.md).
--   • COUNT(DISTINCT), SUM(điều kiện), DATE()/HOUR(), CTE nhiều bước.
-- GIẢI THÍCH: dot lấy khung thời gian Đợt 1 của mọi khóa; dk lọc lượt đăng ký trong khung đó thuộc
--   đúng học kỳ; tk gom theo (ngày, khóa) WITH ROLLUP; cao_diem xếp hạng giờ trong từng ngày; câu
--   cuối ghép giờ cao điểm vào dòng tổng phụ của ngày.
-- =============================================================================
SET @ma_hk_tk = '20262' COLLATE utf8mb4_unicode_ci;

WITH dot AS (
    SELECT h.hoc_ky_id, MIN(t.bat_dau) AS tu, MAX(t.ket_thuc) AS den
    FROM dot_dang_ky t JOIN hoc_ky h ON h.hoc_ky_id = t.hoc_ky_id
    WHERE h.ma_hoc_ky = @ma_hk_tk AND t.khoa_ap_dung IS NOT NULL          -- Đợt 1: riêng từng khóa
    GROUP BY h.hoc_ky_id
),
dk AS (
    SELECT d.sinh_vien_id, d.trang_thai, d.thoi_gian_dang_ky, lhc.nam_nhap_hoc
    FROM dot
    JOIN dang_ky d          ON d.thoi_gian_dang_ky BETWEEN dot.tu AND dot.den
    JOIN lop_hoc_phan l     ON l.lop_hp_id = d.lop_hp_id AND l.hoc_ky_id = dot.hoc_ky_id
    JOIN sinh_vien s        ON s.sinh_vien_id = d.sinh_vien_id
    JOIN lop_hanh_chinh lhc ON lhc.lop_id = s.lop_id
),
tk AS (
    SELECT DATE(thoi_gian_dang_ky)          AS ngay,
           nam_nhap_hoc                     AS khoa,
           GROUPING(DATE(thoi_gian_dang_ky)) AS g_ngay,
           GROUPING(nam_nhap_hoc)           AS g_khoa,
           COUNT(*)                         AS so_luot,
           COUNT(DISTINCT sinh_vien_id)     AS so_sv,
           SUM(trang_thai = 'DA_HUY')       AS so_huy
    FROM dk
    GROUP BY DATE(thoi_gian_dang_ky), nam_nhap_hoc WITH ROLLUP
),
cao_diem AS (
    SELECT DATE(thoi_gian_dang_ky) AS ngay, HOUR(thoi_gian_dang_ky) AS gio, COUNT(*) AS so_luot_gio,
           ROW_NUMBER() OVER (PARTITION BY DATE(thoi_gian_dang_ky) ORDER BY COUNT(*) DESC, HOUR(thoi_gian_dang_ky)) AS hang
    FROM dk
    GROUP BY DATE(thoi_gian_dang_ky), HOUR(thoi_gian_dang_ky)
)
SELECT  IF(tk.g_ngay = 1, 'TỔNG CỘNG', DATE_FORMAT(tk.ngay, '%d/%m/%Y'))           AS ngay,
        CASE WHEN tk.g_ngay = 1 THEN 'Toàn đợt'
             WHEN tk.g_khoa = 1 THEN 'Cả ngày'
             ELSE CONCAT('K', tk.khoa) END                                        AS khoa,
        tk.so_luot,
        tk.so_sv,
        tk.so_huy,
        ROUND(100 * tk.so_luot / SUM(IF(tk.g_ngay = 1, tk.so_luot, 0)) OVER (), 1) AS ty_le_phan_tram,
        IF(tk.g_khoa = 1 AND tk.g_ngay = 0,
           CONCAT(LPAD(cd.gio, 2, '0'), 'h–', LPAD(cd.gio + 1, 2, '0'), 'h (', cd.so_luot_gio, ' lượt)'), NULL) AS gio_cao_diem
FROM tk
LEFT JOIN cao_diem cd ON cd.ngay = tk.ngay AND cd.hang = 1
ORDER BY tk.g_ngay, tk.ngay, tk.g_khoa, tk.khoa;


-- =============================================================================
-- Q09. Sinh viên đang bị khóa đăng ký và mức ảnh hưởng tới học kỳ đang mở (UC10, BR04)
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Tại thời điểm @thoi_diem_xet, sinh viên nào đang bị khóa đăng ký (student_holds còn hiệu
--   lực)? Cho biết loại khóa, lý do, cán bộ khóa, đã khóa bao nhiêu ngày, đã từng bị khóa mấy lần
--   trước đó, số tín chỉ bắt buộc của học kỳ @ma_hk_mo theo CTĐT mà sinh viên đang bỏ lỡ, và mức ưu
--   tiên xử lý — để phòng đào tạo liên hệ gỡ khóa trước khi hết đợt đăng ký.
-- KỸ THUẬT:
--   • Điều kiện "còn hiệu lực" theo thời gian: thoi_gian_go IS NULL AND bat_dau <= t AND (ket_thuc IS NULL OR ket_thuc > t).
--   • JOIN 6 bảng + LEFT JOIN tai_khoan (người khóa); TIMESTAMPDIFF tính số ngày.
--   • Truy vấn con tương quan: số lần khóa trước đó; số TC bắt buộc trong CTĐT ở "kỳ thứ k" của SV
--     (k tính từ năm nhập học và mã học kỳ) mà SV chưa đăng ký.
--   • Hàm cửa sổ COUNT() OVER (PARTITION BY loai_khoa) — số SV cùng loại khóa, không mất chi tiết dòng.
--   • CASE xếp mức ưu tiên; ORDER BY theo mức ưu tiên rồi số TC bỏ lỡ.
-- =============================================================================
SET @thoi_diem_xet = '2026-12-01 10:00:00';
SET @ma_hk_mo = '20262' COLLATE utf8mb4_unicode_ci;

WITH hk AS (
    SELECT hoc_ky_id, CAST(LEFT(ma_hoc_ky, 4) AS UNSIGNED) AS nam, so_thu_tu FROM hoc_ky WHERE ma_hoc_ky = @ma_hk_mo
),
khoa_hieu_luc AS (
    SELECT h.*
    FROM student_holds h
    WHERE h.thoi_gian_go IS NULL
      AND h.bat_dau <= @thoi_diem_xet
      AND (h.ket_thuc IS NULL OR h.ket_thuc > @thoi_diem_xet)
),
chi_tiet AS (
    SELECT  sv.ma_sv,
            CONCAT(sv.ho_dem, ' ', sv.ten)                                        AS ho_ten,
            lhc.ma_lop,
            kh.loai_khoa,
            kh.ly_do,
            COALESCE(tk.ten_hien_thi, '(hệ thống)')                               AS nguoi_khoa,
            DATE_FORMAT(kh.bat_dau, '%d/%m/%Y')                                   AS ngay_khoa,
            TIMESTAMPDIFF(DAY, kh.bat_dau, @thoi_diem_xet)                        AS so_ngay_da_khoa,
            IFNULL(DATE_FORMAT(kh.ket_thuc, '%d/%m/%Y'), 'Đến khi gỡ')             AS het_han,
            (SELECT COUNT(*) FROM student_holds h2
              WHERE h2.sinh_vien_id = kh.sinh_vien_id AND h2.hold_id <> kh.hold_id) AS so_lan_khoa_truoc,
            (SELECT COALESCE(SUM(hp.so_tin_chi), 0)
               FROM chuong_trinh_dao_tao c JOIN hoc_phan hp ON hp.hoc_phan_id = c.hoc_phan_id
              WHERE c.nganh_id = lhc.nganh_id AND c.loai_hp = 'BAT_BUOC'
                AND c.hoc_ky_goi_y = (hk.nam - lhc.nam_nhap_hoc) * 2 + hk.so_thu_tu
                AND NOT EXISTS (SELECT 1 FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                                 WHERE d.sinh_vien_id = sv.sinh_vien_id AND d.trang_thai = 'DA_DANG_KY'
                                   AND l.hoc_ky_id = hk.hoc_ky_id AND l.hoc_phan_id = c.hoc_phan_id)) AS tc_bat_buoc_bo_lo,
            COUNT(*) OVER (PARTITION BY kh.loai_khoa)                             AS so_sv_cung_loai
    FROM khoa_hieu_luc kh
    CROSS JOIN hk
    JOIN sinh_vien sv       ON sv.sinh_vien_id = kh.sinh_vien_id
    JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id
    LEFT JOIN tai_khoan tk  ON tk.tai_khoan_id = kh.nguoi_tao_id
)
SELECT  chi_tiet.*,
        CASE WHEN loai_khoa = 'KY_LUAT'                          THEN '4 - Theo quyết định kỷ luật'
             WHEN tc_bat_buoc_bo_lo >= 10                        THEN '1 - Gấp: bỏ lỡ nhiều TC bắt buộc'
             WHEN loai_khoa IN ('HOC_PHI', 'HANH_CHINH')         THEN '2 - Nhắc hoàn thành nghĩa vụ'
             ELSE                                                     '3 - Tư vấn học vụ' END AS muc_uu_tien
FROM chi_tiet
ORDER BY muc_uu_tien, tc_bat_buoc_bo_lo DESC, ma_sv;


-- =============================================================================
-- Q10. Lịch sử điều chỉnh điểm sau công bố (UC19, BR14) – đọc nhật ký JSON
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong khoảng [@tu_ngay, @den_ngay), liệt kê mọi lần sửa điểm SAU khi đã công bố:
--   sinh viên, học phần, lớp, điểm thi/điểm QT trước → sau, điểm tổng kết trước → sau, kết quả có
--   đổi từ "Không đạt" sang "Đạt" (hoặc ngược lại) không, ai sửa, lý do; kèm số lần mỗi cán bộ đã sửa
--   trong kỳ báo cáo — phục vụ thanh tra/kiểm soát việc sửa điểm.
-- KỸ THUẬT:
--   • Hàm JSON: toán tử ->> (JSON_UNQUOTE(JSON_EXTRACT())) đọc du_lieu_cu / du_lieu_moi của audit_logs,
--     CAST(... AS DECIMAL(4,2)); COALESCE khi bản ghi cũ không lưu điểm QT.
--   • JOIN theo khóa lưu dạng chuỗi: d.dang_ky_id = CAST(a.khoa_ban_ghi AS UNSIGNED).
--   • Lọc hanh_dong + khoảng thời gian dùng chỉ mục ix_audit_hd_tg (hanh_dong, thoi_gian).
--   • Biểu thức tính điểm tổng kết từ trọng số học phần; CASE so sánh trạng thái đạt;
--     COUNT() OVER (PARTITION BY người sửa) — số lần sửa của từng cán bộ.
-- =============================================================================
SET @tu_ngay  = '2023-01-01 00:00:00';
SET @den_ngay = '2027-01-01 00:00:00';

WITH sua AS (
    SELECT  a.audit_id, a.thoi_gian, a.tai_khoan_id, a.ly_do,
            CAST(a.khoa_ban_ghi AS UNSIGNED)                                   AS dang_ky_id,
            CAST(a.du_lieu_cu  ->> '$.diem_thi' AS DECIMAL(4,2))              AS thi_cu,
            CAST(a.du_lieu_moi ->> '$.diem_thi' AS DECIMAL(4,2))              AS thi_moi,
            CAST(a.du_lieu_cu  ->> '$.diem_qua_trinh' AS DECIMAL(4,2))        AS qt_cu_json,
            CAST(a.du_lieu_moi ->> '$.diem_qua_trinh' AS DECIMAL(4,2))        AS qt_moi_json
    FROM audit_logs a
    WHERE a.hanh_dong = 'SUA_DIEM_SAU_CONG_BO'
      AND a.thoi_gian >= @tu_ngay AND a.thoi_gian < @den_ngay
),
tinh AS (
    SELECT  s.*, sv.ma_sv, CONCAT(sv.ho_dem, ' ', sv.ten) AS ho_ten, hp.ma_hp, hp.ten_hp, l.ma_lop_hp,
            COALESCE(s.qt_cu_json,  k.diem_qua_trinh) AS qt_cu,
            COALESCE(s.qt_moi_json, k.diem_qua_trinh) AS qt_moi,
            hp.ty_le_qua_trinh AS w,
            COALESCE(t.ten_hien_thi, t.ten_dang_nhap, '(hệ thống)') AS nguoi_sua
    FROM sua s
    JOIN dang_ky d          ON d.dang_ky_id = s.dang_ky_id
    JOIN ket_qua_hoc_tap k  ON k.dang_ky_id = d.dang_ky_id
    JOIN sinh_vien sv       ON sv.sinh_vien_id = d.sinh_vien_id
    JOIN lop_hoc_phan l     ON l.lop_hp_id = d.lop_hp_id*
    JOIN hoc_phan hp        ON hp.hoc_phan_id = l.hoc_phan_id
    LEFT JOIN tai_khoan t   ON t.tai_khoan_id = s.tai_khoan_id
)
SELECT  DATE_FORMAT(thoi_gian, '%d/%m/%Y %H:%i')                              AS thoi_gian_sua,
        ma_sv, ho_ten, ma_hp, ten_hp, ma_lop_hp,
        CONCAT(qt_cu, ' → ', qt_moi)                                          AS diem_qt,
        CONCAT(thi_cu, ' → ', thi_moi)                                        AS diem_thi,
        ROUND(qt_cu * w + thi_cu * (1 - w), 1)                                AS tong_ket_cu,
        ROUND(qt_moi * w + thi_moi * (1 - w), 1)                              AS tong_ket_moi,
        CASE WHEN ROUND(qt_cu * w + thi_cu * (1 - w), 1) < 4 AND ROUND(qt_moi * w + thi_moi * (1 - w), 1) >= 4
                  THEN 'Không đạt → Đạt'
             WHEN ROUND(qt_cu * w + thi_cu * (1 - w), 1) >= 4 AND ROUND(qt_moi * w + thi_moi * (1 - w), 1) < 4
                  THEN 'Đạt → Không đạt'
             ELSE 'Không đổi kết quả' END                                     AS thay_doi_ket_qua,
        nguoi_sua,
        COUNT(*) OVER (PARTITION BY nguoi_sua)                                AS so_lan_sua_cua_can_bo,
        ly_do
FROM tinh
ORDER BY thoi_gian DESC;


-- =============================================================================
-- Q18. Chuỗi học phần điều kiện (đệ quy) của một học phần và tình trạng của sinh viên (BR06)
-- (Lê Duy Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Muốn học @ma_hp_dich (mặc định IT3107 – Xử lý ngôn ngữ tự nhiên) thì phải qua những học
--   phần nào, trực tiếp và gián tiếp, ở cấp nào, theo đường đi nào? Với sinh viên @ma_sv_xet, từng
--   học phần trong chuỗi đã đạt / đang học / chưa học — để cố vấn học tập lập lộ trình.
-- KỸ THUẬT:
--   • CTE ĐỆ QUY (WITH RECURSIVE): phần neo = điều kiện trực tiếp; phần đệ quy nối hoc_phan_dieu_kien
--     với chính kết quả cấp trước (đồ thị tự tham chiếu N–N).
--   • Ghi đường đi (CONCAT chuỗi), độ sâu (cap); chặn vòng lặp bằng FIND_IN_SET trên chuỗi id đã đi
--     qua và giới hạn độ sâu – phòng khi dữ liệu cũ lỡ có chu trình (trigger trg_hpdk_bi đã chặn mới).
--   • Gom các đường đi tới cùng 1 học phần: MIN(cap), GROUP_CONCAT(DISTINCT …).
--   • LEFT JOIN view v_bang_diem (điểm đã công bố) + EXISTS kiểm tra đang học → CASE tình trạng.
-- =============================================================================
SET @ma_hp_dich = 'IT3107' COLLATE utf8mb4_unicode_ci;
SET @ma_sv_xet  = '2301010001' COLLATE utf8mb4_unicode_ci;   -- bộ demo: dùng '2401010001'

WITH RECURSIVE chuoi (hoc_phan_id, cap, loai_dieu_kien, duong_di, da_qua) AS (
    SELECT c.hoc_phan_dk_id, 1, c.loai_dieu_kien,
           CAST(CONCAT(goc.ma_hp, ' ← ', dk.ma_hp) AS CHAR(500)),
           CAST(CONCAT(goc.hoc_phan_id, ',', dk.hoc_phan_id) AS CHAR(500))
    FROM hoc_phan goc
    JOIN hoc_phan_dieu_kien c ON c.hoc_phan_id = goc.hoc_phan_id
    JOIN hoc_phan dk          ON dk.hoc_phan_id = c.hoc_phan_dk_id
    WHERE goc.ma_hp = @ma_hp_dich
    UNION ALL
    SELECT c.hoc_phan_dk_id, ch.cap + 1, c.loai_dieu_kien,
           CONCAT(ch.duong_di, ' ← ', dk.ma_hp),
           CONCAT(ch.da_qua, ',', dk.hoc_phan_id)
    FROM chuoi ch
    JOIN hoc_phan_dieu_kien c ON c.hoc_phan_id = ch.hoc_phan_id
    JOIN hoc_phan dk          ON dk.hoc_phan_id = c.hoc_phan_dk_id
    WHERE FIND_IN_SET(c.hoc_phan_dk_id, ch.da_qua) = 0     -- chặn vòng lặp
      AND ch.cap < 15                                      -- chặn độ sâu bất thường
),
gom AS (
    SELECT hoc_phan_id, MIN(cap) AS cap_gan_nhat,
           GROUP_CONCAT(DISTINCT loai_dieu_kien ORDER BY loai_dieu_kien) AS loai,
           GROUP_CONCAT(duong_di ORDER BY cap SEPARATOR ' | ')            AS cac_duong_di
    FROM chuoi
    GROUP BY hoc_phan_id
),
sv AS (SELECT sinh_vien_id FROM sinh_vien WHERE ma_sv = @ma_sv_xet)
SELECT  g.cap_gan_nhat AS cap,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi,
        g.loai          AS loai_dieu_kien,
        g.cac_duong_di  AS duong_di,
        CASE WHEN bd.diem_tot_nhat >= 4.0 THEN CONCAT('Đã đạt (', bd.diem_tot_nhat, ')')
             WHEN EXISTS (SELECT 1 FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                           WHERE d.sinh_vien_id = (SELECT sinh_vien_id FROM sv) AND d.trang_thai = 'DA_DANG_KY'
                             AND l.hoc_phan_id = hp.hoc_phan_id AND l.diem_cong_bo_luc IS NULL)
                  THEN 'Đang học / chờ công bố'
             WHEN bd.diem_tot_nhat IS NOT NULL THEN CONCAT('Chưa đạt (', bd.diem_tot_nhat, ')')
             ELSE 'Chưa học' END                                           AS tinh_trang_sinh_vien
FROM gom g
JOIN hoc_phan hp ON hp.hoc_phan_id = g.hoc_phan_id
LEFT JOIN (SELECT ma_hp, MAX(diem_tong_ket) AS diem_tot_nhat
             FROM v_bang_diem WHERE sinh_vien_id = (SELECT sinh_vien_id FROM sv)
            GROUP BY ma_hp) bd ON bd.ma_hp = hp.ma_hp
ORDER BY g.cap_gan_nhat, hp.ma_hp;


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


-- =============================================================================
-- Q03. Danh sách lớp học phần đang mở đăng ký kèm số chỗ còn trống trong học kỳ
-- (Ninh Quỳnh Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Trong học kỳ có mã @ma_hoc_ky, liệt kê các lớp học phần đang mở đăng ký
--   (trang_thai = 'MO_DANG_KY') kèm mã/tên học phần, số tín chỉ, sức chứa tối đa,
--   sĩ số hiện tại, số chỗ còn trống và trạng thái lớp.
-- KỸ THUẬT SQL:
--   • JOIN lop_hoc_phan với hoc_phan và hoc_ky để lấy thông tin môn học và lọc theo mã học kỳ.
--   • GREATEST(si_so_toi_da - si_so_hien_tai, 0) đảm bảo số chỗ trống không âm.
--   • Biến phiên @ma_hoc_ky kèm COLLATE utf8mb4_unicode_ci để tránh lệch collation.
-- GIẢI THÍCH: Lọc đúng học kỳ và trạng thái MO_DANG_KY giúp phòng đào tạo và sinh viên
--   xem nhanh các lớp còn nhận đăng ký cùng số chỗ trống thực tế theo bộ đếm của lớp.
-- =============================================================================
SET @ma_hoc_ky = '20262' COLLATE utf8mb4_unicode_ci;

SELECT  lhp.lop_hp_id,
        lhp.ma_lop_hp,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi                                           AS so_tc,
        lhp.si_so_toi_da                                        AS suc_chua,
        lhp.si_so_hien_tai                                      AS da_dang_ky,
        GREATEST(lhp.si_so_toi_da - lhp.si_so_hien_tai, 0)    AS con_trong,
        lhp.trang_thai
FROM lop_hoc_phan lhp
JOIN hoc_phan hp ON hp.hoc_phan_id = lhp.hoc_phan_id
JOIN hoc_ky   hk ON hk.hoc_ky_id   = lhp.hoc_ky_id
WHERE hk.ma_hoc_ky = @ma_hoc_ky
  AND lhp.trang_thai = 'MO_DANG_KY'
ORDER BY hp.ma_hp, lhp.ma_lop_hp;


-- =============================================================================
-- Q04. Kiểm tra trùng lịch học khi sinh viên đăng ký lớp học phần mới
-- (Ninh Quỳnh Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Cho sinh viên @sinh_vien_id và lớp học phần dự kiến đăng ký @lop_hp_dich_id,
--   kiểm tra xem sinh viên có buổi học nào đã đăng ký hiệu lực (DA_DANG_KY) trong cùng
--   học kỳ bị trùng thứ và giao nhau khoảng tiết với lịch học của lớp mục tiêu hay không.
-- KỸ THUẬT SQL:
--   • JOIN bảng thực thể yếu lich_hoc hai lần (cho lớp đã đăng ký và lớp mục tiêu) theo
--     lop_hp_id, cùng hoc_ky_id, cùng thu và điều kiện giao khoảng tiết:
--     start_1 <= end_2 AND end_1 >= start_2 (với tiết kết thúc = tiet_bat_dau + so_tiet - 1).
--   • Lọc lượt đăng ký đang hiệu lực (d.trang_thai = 'DA_DANG_KY') và loại trừ chính lớp đích.
-- GIẢI THÍCH: Hai khoảng tiết [s1, e1] và [s2, e2] giao nhau khi s1 <= e2 và e1 >= s2;
--   truy vấn trả về các buổi bị trùng kèm mã lớp và tên học phần đang trùng để cảnh báo sớm.
-- =============================================================================
SET @sinh_vien_id = 1;
SET @lop_hp_dich_id = 10;

SELECT  lh_cu.thu,
        lh_cu.tiet_bat_dau                                      AS tiet_bat_dau_cu,
        (lh_cu.tiet_bat_dau + lh_cu.so_tiet - 1)                AS tiet_ket_thuc_cu,
        lhp_cu.ma_lop_hp                                        AS ma_lop_trung,
        hp_cu.ten_hp                                            AS ten_hp_trung
FROM dang_ky d
JOIN lop_hoc_phan lhp_cu   ON lhp_cu.lop_hp_id  = d.lop_hp_id
JOIN hoc_phan hp_cu        ON hp_cu.hoc_phan_id = lhp_cu.hoc_phan_id
JOIN lich_hoc lh_cu        ON lh_cu.lop_hp_id   = lhp_cu.lop_hp_id
JOIN lop_hoc_phan lhp_dich ON lhp_dich.lop_hp_id = @lop_hp_dich_id
JOIN lich_hoc lh_dich      ON lh_dich.lop_hp_id = lhp_dich.lop_hp_id
WHERE d.sinh_vien_id = @sinh_vien_id
  AND d.trang_thai = 'DA_DANG_KY'
  AND lhp_cu.lop_hp_id <> lhp_dich.lop_hp_id
  AND lhp_cu.hoc_ky_id = lhp_dich.hoc_ky_id
  AND lh_cu.thu = lh_dich.thu
  AND lh_cu.tiet_bat_dau <= (lh_dich.tiet_bat_dau + lh_dich.so_tiet - 1)
  AND (lh_cu.tiet_bat_dau + lh_cu.so_tiet - 1) >= lh_dich.tiet_bat_dau;


-- =============================================================================
-- Q11. Danh sách lớp học phần được phân công giảng dạy trong học kỳ
-- (Ninh Quỳnh Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Cho giảng viên @giang_vien_id và mã học kỳ @ma_hoc_ky, liệt kê các
--   lớp học phần được phân công giảng dạy trong học kỳ đó kèm thông tin học phần,
--   số tín chỉ, sức chứa tối đa, sĩ số hiện tại và trạng thái lớp.
-- KỸ THUẬT SQL:
--   • JOIN lop_hoc_phan với hoc_phan và hoc_ky theo khóa ngoại chuẩn.
--   • Lọc theo @giang_vien_id và @ma_hoc_ky (có COLLATE utf8mb4_unicode_ci).
--   • Sắp xếp theo mã học phần và mã lớp học phần.
-- GIẢI THÍCH: Nối lop_hoc_phan với hoc_phan và hoc_ky để lấy tên/mã học phần, số tín chỉ
--   và mã học kỳ, giúp giảng viên và bộ môn tra cứu nhanh danh sách lớp phụ trách trong kỳ.
-- =============================================================================
SET @giang_vien_id = 1;
SET @ma_hoc_ky = '20262' COLLATE utf8mb4_unicode_ci;

SELECT  lhp.lop_hp_id,
        lhp.ma_lop_hp,
        hp.ma_hp,
        hp.ten_hp,
        hp.so_tin_chi                                           AS so_tc,
        lhp.si_so_toi_da                                        AS suc_chua,
        lhp.si_so_hien_tai                                      AS da_dang_ky,
        lhp.trang_thai
FROM lop_hoc_phan lhp
JOIN hoc_phan hp ON hp.hoc_phan_id = lhp.hoc_phan_id
JOIN hoc_ky   hk ON hk.hoc_ky_id   = lhp.hoc_ky_id
WHERE lhp.giang_vien_id = @giang_vien_id
  AND hk.ma_hoc_ky = @ma_hoc_ky
ORDER BY hp.ma_hp, lhp.ma_lop_hp;


-- =============================================================================
-- Q16. Cập nhật điểm quá trình và điểm thi cho sinh viên (trước khi công bố điểm)
-- (Ninh Quỳnh Anh)
-- -----------------------------------------------------------------------------
-- CÂU HỎI: Cho @dang_ky_id, @diem_qua_trinh và @diem_thi, cập nhật điểm quá
--   trinh và điểm thi trong ket_qua_hoc_tap khi lớp học phần chưa công bố điểm
--   (lop_hoc_phan.diem_cong_bo_luc IS NULL).
-- KỸ THUẬT SQL:
--   • UPDATE kết hợp JOIN dang_ky và lop_hoc_phan để kiểm tra điều kiện lớp chưa công bố.
--   • Sử dụng biến phiên tham số (@dang_ky_id, @diem_qua_trinh, @diem_thi).
-- GIẢI THÍCH: Chỉ cập nhật khi lop_hoc_phan.diem_cong_bo_luc IS NULL để đảm bảo
--   đúng quy ước điểm chưa công bố và không can thiệp trái quy trình vào lớp đã khóa điểm.
-- =============================================================================
SET @dang_ky_id = 1;
SET @diem_qua_trinh = 8.00;
SET @diem_thi = 8.50;

UPDATE ket_qua_hoc_tap kq
JOIN dang_ky d      ON d.dang_ky_id = kq.dang_ky_id
JOIN lop_hoc_phan lhp ON lhp.lop_hp_id = d.lop_hp_id
SET kq.diem_qua_trinh = @diem_qua_trinh,
    kq.diem_thi       = @diem_thi
WHERE kq.dang_ky_id = @dang_ky_id
  AND lhp.diem_cong_bo_luc IS NULL;