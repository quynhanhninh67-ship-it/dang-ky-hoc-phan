-- DU LIEU BO SUNG KIEM THU BR07, BR08, BR09
-- CHI SU DUNG TREN CSDL DEMO

USE dang_ky_hoc_phan;
SET NAMES utf8mb4;

START TRANSACTION;

SET @HK = (
    SELECT hoc_ky_id FROM hoc_ky
    WHERE ma_hoc_ky = '20262'
);

-- BR09: LOP TRUNG LICH

INSERT INTO lop_hoc_phan
(ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom,
giang_vien_id, si_so_toi_da, si_so_toi_thieu,
trang_thai)
SELECT 'IT3109-20262-91', H.hoc_phan_id,
@HK, 91, NULL, 40, 1, 'MO_DANG_KY'
FROM hoc_phan H
WHERE H.ma_hp = 'IT3109'
AND NOT EXISTS (
    SELECT 1 FROM lop_hoc_phan L
    WHERE L.ma_lop_hp = 'IT3109-20262-91'
);

SET @LOP91 = (
    SELECT lop_hp_id FROM lop_hoc_phan
    WHERE ma_lop_hp = 'IT3109-20262-91'
);

INSERT INTO lich_hoc
(lop_hp_id, buoi_so, thu, tiet_bat_dau,
so_tiet, phong_id)
SELECT @LOP91, 1, 2, 1, 3, P.phong_id
FROM phong_hoc P
WHERE P.is_active = TRUE
AND P.suc_chua >= 40
AND NOT EXISTS (
    SELECT 1 FROM lich_hoc X
    JOIN lop_hoc_phan L
        ON X.lop_hp_id = L.lop_hp_id
    WHERE L.hoc_ky_id = @HK
    AND X.phong_id = P.phong_id
    AND X.thu = 2
    AND X.tiet_bat_dau <= 3
)
AND NOT EXISTS (
    SELECT 1 FROM lich_hoc
    WHERE lop_hp_id = @LOP91
    AND buoi_so = 1
)
ORDER BY P.phong_id
LIMIT 1;

-- BR08: LOP CHI CO 1 CHO

INSERT INTO lop_hoc_phan
(ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom,
giang_vien_id, si_so_toi_da, si_so_toi_thieu,
trang_thai)
SELECT 'IT3108-20262-92', H.hoc_phan_id,
@HK, 92, NULL, 1, 1, 'MO_DANG_KY'
FROM hoc_phan H
WHERE H.ma_hp = 'IT3108'
AND NOT EXISTS (
    SELECT 1 FROM lop_hoc_phan L
    WHERE L.ma_lop_hp = 'IT3108-20262-92'
);

SET @LOP92 = (
    SELECT lop_hp_id FROM lop_hoc_phan
    WHERE ma_lop_hp = 'IT3108-20262-92'
);

INSERT INTO lich_hoc
(lop_hp_id, buoi_so, thu, tiet_bat_dau,
so_tiet, phong_id)
SELECT @LOP92, 1, 8, 13, 3, P.phong_id
FROM phong_hoc P
WHERE P.is_active = TRUE
AND NOT EXISTS (
    SELECT 1 FROM lich_hoc X
    JOIN lop_hoc_phan L
        ON X.lop_hp_id = L.lop_hp_id
    WHERE L.hoc_ky_id = @HK
    AND X.phong_id = P.phong_id
    AND X.thu = 8
    AND X.tiet_bat_dau <= 15
    AND X.tiet_bat_dau + X.so_tiet - 1 >= 13
)
AND NOT EXISTS (
    SELECT 1 FROM lich_hoc
    WHERE lop_hp_id = @LOP92
    AND buoi_so = 1
)
ORDER BY P.phong_id
LIMIT 1;

-- BR07: CUNG HOC PHAN, KHAC NHOM

INSERT INTO lop_hoc_phan
(ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom,
giang_vien_id, si_so_toi_da, si_so_toi_thieu,
trang_thai)
SELECT 'IT3102-20262-93', H.hoc_phan_id,
@HK, 93, NULL, 40, 1, 'MO_DANG_KY'
FROM hoc_phan H
WHERE H.ma_hp = 'IT3102'
AND NOT EXISTS (
    SELECT 1 FROM lop_hoc_phan L
    WHERE L.ma_lop_hp = 'IT3102-20262-93'
);

COMMIT;

-- KIEM TRA DU LIEU VUA BO SUNG

SELECT L.lop_hp_id, L.ma_lop_hp, H.ten_hp,
       L.si_so_hien_tai, L.si_so_toi_da,
       L.trang_thai,
       LH.thu, LH.tiet_bat_dau, LH.so_tiet
FROM lop_hoc_phan L
JOIN hoc_phan H
    ON L.hoc_phan_id = H.hoc_phan_id
LEFT JOIN lich_hoc LH
    ON L.lop_hp_id = LH.lop_hp_id
WHERE L.hoc_ky_id = @HK
AND L.nhom IN (91, 92, 93);
