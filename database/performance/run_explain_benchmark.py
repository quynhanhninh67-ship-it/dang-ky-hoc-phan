# -*- coding: utf-8 -*-
"""
database/performance/run_explain_benchmark.py — Đo EXPLAIN / EXPLAIN ANALYZE TRƯỚC và SAU khi tạo chỉ mục.
Người thực hiện: Lê Duy Anh (DBA)

Yêu cầu: Python 3.8+, lệnh `mysql` trong PATH, CSDL đã nạp bộ 04_seed_100k.sql.
Cách chạy (tài khoản cần quyền DDL, ví dụ db_migrator hoặc root):
    MYSQL_PWD=... python database/performance/run_explain_benchmark.py -u db_migrator -H 127.0.0.1
In ra bảng Markdown (dán vào explain_benchmark.md).

Quy trình: (1) gỡ các chỉ mục bổ sung của indexes.sql → trạng thái "TRƯỚC" (chỉ còn chỉ mục của migration);
(2) với mỗi truy vấn: EXPLAIN (type, key, rows ước lượng) + EXPLAIN ANALYZE 5 lần, lấy trung vị thời gian
thực của nút gốc; (3) chạy indexes.sql; (4) đo lại "SAU".
"""
import argparse
import os
import re
import statistics
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

QUERIES = {
    "P1": ("Lượt đăng ký theo ngày/giờ trong Đợt 1 HK 20262 (Q07)",
           "SELECT DATE(thoi_gian_dang_ky) AS ngay, HOUR(thoi_gian_dang_ky) AS gio, COUNT(*) AS so_luot "
           "FROM dang_ky WHERE thoi_gian_dang_ky BETWEEN '2026-11-25 08:00:00' AND '2026-11-30 23:59:59' "
           "AND trang_thai = 'DA_DANG_KY' GROUP BY ngay, gio"),
    "P2": ("Báo cáo hủy đăng ký trong 2 tuần điều chỉnh HK 20261",
           "SELECT DATE(thoi_gian_huy) AS ngay, COUNT(*) AS so_huy FROM dang_ky "
           "WHERE trang_thai = 'DA_HUY' AND thoi_gian_huy BETWEEN '2026-08-17 00:00:00' AND '2026-08-30 23:59:59' "
           "GROUP BY ngay"),
    "P3": ("Nhật ký hệ thống mới nhất – 50 dòng từ đầu ngày 30/11 (A01)",
           "SELECT audit_id, thoi_gian, tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi FROM audit_logs "
           "WHERE thoi_gian >= '2026-11-30 00:00:00' ORDER BY thoi_gian DESC LIMIT 50"),
    "P4": ("Tiến độ nhập điểm theo tài khoản trong 7 ngày (UC16)",
           "SELECT nguoi_nhap_id, COUNT(*) AS so_dong_diem FROM ket_qua_hoc_tap "
           "WHERE ngay_nhap_diem >= '2026-11-23 00:00:00' GROUP BY nguoi_nhap_id"),
}
PREP = ""

UNDO = """
DROP PROCEDURE IF EXISTS _bo_index;
DELIMITER $$
CREATE PROCEDURE _bo_index(p_bang VARCHAR(64), p_ten VARCHAR(64))
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE()
             AND TABLE_NAME = p_bang AND INDEX_NAME = p_ten) THEN
    SET @d = CONCAT('DROP INDEX ', p_ten, ' ON ', p_bang); PREPARE s FROM @d; EXECUTE s; DEALLOCATE PREPARE s;
  END IF;
END$$
DELIMITER ;
CALL _bo_index('dang_ky', 'ix_dk_thoi_gian');
CALL _bo_index('dang_ky', 'ix_dk_tt_huy');
CALL _bo_index('audit_logs', 'ix_audit_thoi_gian');
CALL _bo_index('ket_qua_hoc_tap', 'ix_kq_ngay_nhap');
DROP PROCEDURE _bo_index;
ANALYZE TABLE dang_ky, audit_logs, ket_qua_hoc_tap;
"""


def mysql(args, sql, table=False):
    cmd = ["mysql", "-h", args.host, "-P", str(args.port), "-u", args.user, "--default-character-set=utf8mb4",
           args.db] + (["-t"] if table else ["-N", "-B", "-r"])
    r = subprocess.run(cmd, input=sql, capture_output=True, text=True)
    err = "\n".join(l for l in r.stderr.splitlines() if "Using a password" not in l)
    if err.strip():
        raise RuntimeError(err)
    return r.stdout


def measure(args):
    res = {}
    for k, (_, q) in QUERIES.items():
        plan = mysql(args, PREP + "EXPLAIN " + q + ";", table=True)
        times, tree = [], ""
        for _ in range(5):
            tree = mysql(args, PREP + "EXPLAIN ANALYZE " + q + ";")
            m = re.search(r"actual time=[\d.]+\.\.([\d.]+)", tree)
            times.append(float(m.group(1)))
        res[k] = dict(plan=plan.strip(), ms=statistics.median(times),
                      tree=tree.replace("\\n", "\n").strip())
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-u", "--user", default="root")
    ap.add_argument("-H", "--host", default="127.0.0.1")
    ap.add_argument("-P", "--port", default=3306, type=int)
    ap.add_argument("-d", "--db", default="dang_ky_hoc_phan")
    args = ap.parse_args()

    mysql(args, UNDO)
    truoc = measure(args)
    with open(os.path.join(ROOT, "database", "performance", "indexes.sql"), encoding="utf-8") as f:
        mysql(args, f.read())
    sau = measure(args)

    print("| Mã | Truy vấn | Thời gian TRƯỚC (ms) | Thời gian SAU (ms) | Nhanh hơn |")
    print("|---|---|---:|---:|---:|")
    for k, (ten, _) in QUERIES.items():
        a, b = truoc[k]["ms"], sau[k]["ms"]
        print(f"| {k} | {ten} | {a:.2f} | {b:.2f} | {a / b if b else float('inf'):.1f}× |")
    for k, (ten, q) in QUERIES.items():
        print(f"\n### {k}. {ten}\n\n```sql\n{q};\n```\n")
        for nhan, r in (("TRƯỚC", truoc[k]), ("SAU", sau[k])):
            print(f"**{nhan}** — EXPLAIN:\n\n```\n{r['plan']}\n```\n\nEXPLAIN ANALYZE (lần đo cuối):\n\n```\n{r['tree']}\n```\n")


if __name__ == "__main__":
    main()
