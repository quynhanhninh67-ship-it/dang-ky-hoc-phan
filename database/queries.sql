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
