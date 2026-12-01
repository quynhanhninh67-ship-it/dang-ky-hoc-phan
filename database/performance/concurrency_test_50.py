# -*- coding: utf-8 -*-
"""
database/performance/concurrency_test_50.py — Kịch bản test đồng thời: 50 sinh viên tranh 1 chỗ (BR08, BR16)
Người thực hiện: Lê Duy Anh (DBA)

Yêu cầu: Python 3.8+, `pip install pymysql`, CSDL đã nạp 04_seed_100k.sql + programmability + security.
CHẠY TRÊN CSDL THỬ: script tạo lớp thử và lượt đăng ký thật (không xóa được do BR17) — nạp lại seed sau khi chạy.

    DB_MIGRATOR_PASSWORD=... DB_APP_PASSWORD=... python database/performance/concurrency_test_50.py

Kịch bản (mỗi luồng 1 kết nối riêng bằng tài khoản ứng dụng app_rw, cùng chờ ở 1 barrier rồi gọi đồng loạt):
  K1  50 SV khác nhau cùng gọi sp_register_course vào lớp chỉ còn 1 chỗ
      → đúng 1 THANH_CONG, 49 LOI_BR08_HET_CHO, si_so_hien_tai = 1, không lỗi/deadlock.
  K2  50 SV tranh lớp 10 chỗ → đúng 10 THANH_CONG, 40 HET_CHO.
  K3  1 SV bấm "Đăng ký" 20 lần cùng lúc với CÙNG Idempotency-Key
      → 1 THANH_CONG, 19 DA_XU_LY, chỉ 1 dòng dang_ky, sĩ số tăng đúng 1 (BR16).
  K4  1 SV gửi 10 yêu cầu hủy cùng lúc → 1 THANH_CONG, 9 DA_XU_LY, sĩ số giảm đúng 1 (BR11).
Đối tượng thử: SV khóa K2026 (HK 20262 là kỳ 2 của họ, chưa học ML1004 – môn đại cương có trong CTĐT mọi
ngành, không có tiên quyết). Lớp thử xếp vào Chủ nhật tiết 13–15 nên không trùng lịch với ai.
Thời điểm giả lập @ctx_thoi_diem = 2026-12-01 10:00 (trong Đợt 1 của K2026).
"""
import os
import statistics
import threading
import time
import uuid
from collections import Counter

import pymysql

HOST = os.getenv("DB_HOST", "127.0.0.1")
PORT = int(os.getenv("DB_PORT", "3306"))
DB = os.getenv("DB_NAME", "dang_ky_hoc_phan")
ADMIN = (os.getenv("DB_MIGRATOR_USER", "db_migrator"), os.getenv("DB_MIGRATOR_PASSWORD", "change_me_migrator_password"))
APP = (os.getenv("DB_APP_USER", "app_rw"), os.getenv("DB_APP_PASSWORD", "change_me_app_password"))
THOI_DIEM = "2026-12-01 10:00:00"


def ket_noi(tk):
    return pymysql.connect(host=HOST, port=PORT, user=tk[0], password=tk[1], database=DB,
                           charset="utf8mb4", autocommit=True)


def tao_lop(cur, nhom, suc_chua, tiet):
    cur.execute("SELECT hoc_phan_id FROM hoc_phan WHERE ma_hp = 'ML1004'")
    hp = cur.fetchone()[0]
    cur.execute("SELECT hoc_ky_id FROM hoc_ky WHERE ma_hoc_ky = '20262'")
    hk = cur.fetchone()[0]
    ma = f"ML1004-20262-{nhom}"
    cur.execute("SELECT lop_hp_id FROM lop_hoc_phan WHERE ma_lop_hp = %s", (ma,))
    if cur.fetchone():
        raise SystemExit(f"Lớp thử {ma} đã tồn tại – hãy nạp lại 04_seed_100k.sql rồi chạy lại.")
    cur.execute("INSERT INTO lop_hoc_phan (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, si_so_toi_da, si_so_toi_thieu, trang_thai)"
                " VALUES (%s, %s, %s, %s, %s, 1, 'MO_DANG_KY')", (ma, hp, hk, nhom, suc_chua))
    lop = cur.lastrowid
    cur.execute("SELECT MIN(phong_id) FROM phong_hoc WHERE is_active AND loai_phong = 'LY_THUYET' AND suc_chua >= 60")
    cur.execute("INSERT INTO lich_hoc (lop_hp_id, buoi_so, thu, tiet_bat_dau, so_tiet, phong_id) VALUES (%s, 1, 8, %s, 3, %s)",
                (lop, tiet, cur.fetchone()[0]))
    return lop


def chon_sinh_vien(cur, so_luong, bo_qua=()):
    cur.execute("""
        SELECT s.sinh_vien_id, t.tai_khoan_id
          FROM sinh_vien s
          JOIN lop_hanh_chinh c ON c.lop_id = s.lop_id
          JOIN tai_khoan t      ON t.sinh_vien_id = s.sinh_vien_id AND t.trang_thai = 'HOAT_DONG'
         WHERE c.nam_nhap_hoc = 2026 AND s.trang_thai = 'DANG_HOC'
           AND NOT EXISTS (SELECT 1 FROM student_holds h WHERE h.sinh_vien_id = s.sinh_vien_id AND h.thoi_gian_go IS NULL)
         ORDER BY s.sinh_vien_id""")
    ds = [r for r in cur.fetchall() if r[0] not in bo_qua]
    return ds[:so_luong]


def chay_dong_thoi(viec, so_luong):
    """viec(i, conn) -> (ket_qua, thoi_gian_ms). Mỗi luồng tự mở kết nối trước, rồi chờ barrier."""
    barrier = threading.Barrier(so_luong)
    kq = [None] * so_luong

    def luong(i):
        conn = ket_noi(APP)
        cur = conn.cursor()
        cur.execute("SET @ctx_thoi_diem = %s", (THOI_DIEM,))
        barrier.wait()
        t0 = time.perf_counter()
        try:
            r = viec(i, cur)
        except Exception as e:  # deadlock / lỗi hệ thống
            r = f"LOI_HE_THONG: {e}"
        kq[i] = (r, (time.perf_counter() - t0) * 1000)
        conn.close()

    ths = [threading.Thread(target=luong, args=(i,)) for i in range(so_luong)]
    t0 = time.perf_counter()
    for t in ths:
        t.start()
    for t in ths:
        t.join()
    return kq, (time.perf_counter() - t0) * 1000


def goi_dang_ky(cur, sv, lop, tk, key):
    cur.execute("CALL sp_register_course(%s, %s, %s, %s, @id, @kq, @tb)", (sv, lop, key, tk))
    cur.execute("SELECT @kq")
    return cur.fetchone()[0]


def kiem_tra_lop(cur, lop):
    cur.execute("SELECT si_so_toi_da, si_so_hien_tai, (SELECT COUNT(*) FROM dang_ky WHERE lop_hp_id = %s AND trang_thai = 'DA_DANG_KY')"
                " FROM lop_hoc_phan WHERE lop_hp_id = %s", (lop, lop))
    return cur.fetchone()


def in_ket_qua(ten, kq, tong_ms, mong_doi, lop_info=None):
    dem = Counter(r for r, _ in kq)
    tg = sorted(ms for _, ms in kq)
    p95 = tg[int(len(tg) * 0.95) - 1]
    dat = all(dem.get(k, 0) == v for k, v in mong_doi.items()) and sum(dem.values()) == sum(mong_doi.values())
    if lop_info:
        dat = dat and lop_info[1] == lop_info[2] <= lop_info[0]
    print(f"\n{ten}")
    print(f"  Kết quả  : {dict(dem)}")
    print(f"  Mong đợi : {mong_doi}")
    if lop_info:
        print(f"  Lớp      : sức chứa={lop_info[0]}, si_so_hien_tai={lop_info[1]}, đếm DA_DANG_KY={lop_info[2]}")
    print(f"  Thời gian: tổng {tong_ms:.0f} ms · trung vị {statistics.median(tg):.1f} ms · p95 {p95:.1f} ms · max {tg[-1]:.1f} ms")
    print(f"  => {'PASS' if dat else 'FAIL'}")
    return dat


def main():
    admin = ket_noi(ADMIN)
    cur = admin.cursor()
    lop1 = tao_lop(cur, 97, 40, 13)     # K1: sẽ khóa còn đúng 1 chỗ
    lop10 = tao_lop(cur, 98, 10, 10)    # K2: 10 chỗ (Chủ nhật tiết 10–12)
    # K1: chiếm trước 39 chỗ bằng chính thủ tục → còn đúng 1 chỗ
    ds = chon_sinh_vien(cur, 39 + 50 + 50 + 1)
    chiem, nhom1, nhom2, sv_k3 = ds[:39], ds[39:89], ds[89:139], ds[139]
    cur.execute("SET @ctx_thoi_diem = %s", (THOI_DIEM,))
    for sv, tk in chiem:
        assert goi_dang_ky(cur, sv, lop1, tk, None) == "THANH_CONG"
    print(f"Chuẩn bị: lớp thử {lop1} còn {40 - kiem_tra_lop(cur, lop1)[1]} chỗ; lớp {lop10} có 10 chỗ; "
          f"{len(nhom1)} + {len(nhom2)} SV K2026 đủ điều kiện.")

    ok = True
    kq, ms = chay_dong_thoi(lambda i, c: goi_dang_ky(c, nhom1[i][0], lop1, nhom1[i][1], str(uuid.uuid4())), 50)
    ok &= in_ket_qua("K1 – 50 SV tranh 1 chỗ cuối cùng", kq, ms, {"THANH_CONG": 1, "LOI_BR08_HET_CHO": 49},
                     kiem_tra_lop(cur, lop1))

    kq, ms = chay_dong_thoi(lambda i, c: goi_dang_ky(c, nhom2[i][0], lop10, nhom2[i][1], str(uuid.uuid4())), 50)
    ok &= in_ket_qua("K2 – 50 SV tranh lớp 10 chỗ", kq, ms, {"THANH_CONG": 10, "LOI_BR08_HET_CHO": 40},
                     kiem_tra_lop(cur, lop10))

    # K3: một SV gửi lặp 20 lần cùng Idempotency-Key vào lớp 99 (40 chỗ)
    lop99 = tao_lop(cur, 99, 40, 7)
    key = str(uuid.uuid4())
    kq, ms = chay_dong_thoi(lambda i, c: goi_dang_ky(c, sv_k3[0], lop99, sv_k3[1], key), 20)
    cur.execute("SELECT COUNT(*) FROM dang_ky WHERE idempotency_key = %s", (key,))
    so_dong = cur.fetchone()[0]
    ok &= in_ket_qua("K3 – 1 SV gửi lặp 20 lần cùng Idempotency-Key", kq, ms, {"THANH_CONG": 1, "DA_XU_LY": 19},
                     kiem_tra_lop(cur, lop99))
    print(f"  Số dòng dang_ky mang khóa này: {so_dong} (mong đợi 1)")
    ok &= so_dong == 1

    # K4: SV vừa đăng ký ở K3 gửi 10 yêu cầu hủy cùng lúc
    cur.execute("SELECT dang_ky_id FROM dang_ky WHERE idempotency_key = %s", (key,))
    dk = cur.fetchone()[0]

    def huy(i, c):
        c.execute("CALL sp_drop_course(%s, 'Test đồng thời', %s, @kq, @tb)", (dk, sv_k3[1]))
        c.execute("SELECT @kq")
        return c.fetchone()[0]
    kq, ms = chay_dong_thoi(huy, 10)
    ok &= in_ket_qua("K4 – 1 SV gửi 10 yêu cầu hủy cùng lúc", kq, ms, {"THANH_CONG": 1, "DA_XU_LY": 9},
                     kiem_tra_lop(cur, lop99))

    cur.execute("SELECT COUNT(*) FROM lop_hoc_phan l WHERE l.si_so_hien_tai <> "
                "(SELECT COUNT(*) FROM dang_ky d WHERE d.lop_hp_id = l.lop_hp_id AND d.trang_thai = 'DA_DANG_KY')")
    lech = cur.fetchone()[0]
    print(f"\nĐối soát toàn CSDL: số lớp lệch bộ đếm sĩ số = {lech}")
    ok &= lech == 0
    print("\nTỔNG KẾT:", "TẤT CẢ PASS" if ok else "CÓ CA FAIL")
    admin.close()
    raise SystemExit(0 if ok else 1)


if __name__ == "__main__":
    main()
