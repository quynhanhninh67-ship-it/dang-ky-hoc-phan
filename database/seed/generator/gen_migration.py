# -*- coding: utf-8 -*-
"""Sinh database/migrations/01_create_tables_mysql.sql từ schema.py."""
import os
from schema import TABLES, DB_NAME, CHARSET, COLLATE

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "database", "migrations", "01_create_tables_mysql.sql")


def col_sql(c):
    s = f"  {c.name:<22} {c.type}"
    s += " NULL" if c.null else " NOT NULL"
    if c.ai:
        s += " AUTO_INCREMENT"
    if c.default is not None:
        s += f" DEFAULT {c.default}"
    if c.on_update:
        s += f" ON UPDATE {c.on_update}"
    s += " COMMENT '" + c.desc.replace("'", "''") + "'"
    return s


def table_sql(i, t):
    lines = [col_sql(c) for c in t.cols]
    lines.append(f"  CONSTRAINT pk_{t.name} PRIMARY KEY ({', '.join(t.pk)})")
    for n, cols in t.uniques:
        lines.append(f"  CONSTRAINT {n} UNIQUE ({', '.join(cols)})")
    for fk in t.fks:
        n = f"fk_{t.name}_{fk.cols[0]}"
        lines.append(f"  CONSTRAINT {n} FOREIGN KEY ({', '.join(fk.cols)}) "
                     f"REFERENCES {fk.ref_table} ({', '.join(fk.ref_cols)}) "
                     f"ON DELETE {fk.on_delete} ON UPDATE {fk.on_update}")
    for n, expr, _ in t.checks:
        lines.append(f"  CONSTRAINT {n} CHECK ({expr})")
    for n, cols in t.indexes:
        lines.append(f"  INDEX {n} ({', '.join(cols)})")
    head = (f"-- ---------------------------------------------------------------------------\n"
            f"-- {i:02d}. {t.name} — {t.title} [{t.kind}]\n"
            f"--     {t.desc}\n"
            f"-- ---------------------------------------------------------------------------\n")
    return (head + f"CREATE TABLE {t.name} (\n" + ",\n".join(lines) +
            f"\n) ENGINE=InnoDB DEFAULT CHARSET={CHARSET} COLLATE={COLLATE}\n"
            f"  COMMENT='{t.title}: " + t.desc.replace("'", "''")[:900] + "';\n")


def main():
    out = [f"""-- =============================================================================
-- 01_create_tables_mysql.sql
-- Hệ thống ĐĂNG KÝ HỌC PHẦN (đề tài DT04) — tạo 20 bảng (chuẩn 3NF)
-- Người thực hiện : Nguyễn Hoàng Anh (DB Architect)
-- Yêu cầu        : MySQL 8.0.16+ (CHECK được thực thi), InnoDB, {CHARSET}
-- Cách chạy      : mysql -u root -p --default-character-set=utf8mb4 < database/migrations/01_create_tables_mysql.sql
-- Ghi chú        : File được sinh từ database/seed/generator/schema.py
--                  (python gen_migration.py). Sửa lược đồ ở schema.py rồi sinh lại.
-- Ràng buộc dùng : PRIMARY KEY, FOREIGN KEY (ON DELETE/UPDATE), UNIQUE, CHECK,
--                  NOT NULL, DEFAULT, AUTO_INCREMENT, INDEX, COMMENT.
-- Quan hệ có mặt :
--   1–1  : sinh_vien–ho_so_sinh_vien, dang_ky–ket_qua_hoc_tap,
--          tai_khoan–sinh_vien, tai_khoan–giang_vien (FK + UNIQUE)
--   1–N  : khoa–bo_mon, khoa–nganh, nganh–lop_hanh_chinh, lop_hanh_chinh–sinh_vien,
--          hoc_ky–lop_hoc_phan, sinh_vien–student_holds, tai_khoan–audit_logs, ... (xem ERD)
--   N–N  : sinh_vien–lop_hoc_phan (dang_ky), nganh–hoc_phan (chuong_trinh_dao_tao),
--          hoc_phan–hoc_phan (hoc_phan_dieu_kien)
--   Tự tham chiếu / phân cấp : giang_vien.quan_ly_id (Trưởng khoa → Trưởng BM → GV),
--          hoc_phan_dieu_kien (đồ thị môn tiên quyết); cây Khoa → Bộ môn → Giảng viên
--   Thực thể yếu : lich_hoc (PK = lop_hp_id + buoi_so, ON DELETE CASCADE)
-- Bám đặc tả docs/dac-ta-nghiep-vu.md (DT04): student_holds (BR04), audit_logs (BR14),
--   dang_ky.idempotency_key (BR16), dot_dang_ky.khoa_ap_dung (BR03), hoc_ky.tin_chi_toi_da (BR10),
--   hoc_ky.han_huy_dang_ky (BR11), lop_hoc_phan.si_so_hien_tai (BR08), lop_hoc_phan.diem_cong_bo_luc (BR14),
--   is_active cho danh mục (BR17). Các quy tắc cần trigger/thủ tục (BR06 chống chu trình, BR07, BR09,
--   BR12, BR13, BR14 chặn sửa điểm) thuộc phần lập trình CSDL (database/programmability).
-- =============================================================================

SET NAMES {CHARSET} COLLATE {COLLATE};
SET sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

CREATE DATABASE IF NOT EXISTS {DB_NAME}
  DEFAULT CHARACTER SET {CHARSET} DEFAULT COLLATE {COLLATE};
USE {DB_NAME};

-- Xóa bảng cũ theo thứ tự ngược phụ thuộc để chạy lại được nhiều lần
SET FOREIGN_KEY_CHECKS = 0;
"""]
    for t in reversed(TABLES):
        out.append(f"DROP TABLE IF EXISTS {t.name};\n")
    out.append("SET FOREIGN_KEY_CHECKS = 1;\n\n")
    for i, t in enumerate(TABLES, 1):
        out.append(table_sql(i, t) + "\n")
    out.append("""-- Kiểm tra nhanh: phải ra đúng 20 bảng
SELECT COUNT(*) AS so_bang
FROM information_schema.tables
WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE';
""")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("".join(out))
    print("Đã ghi", OUT)


if __name__ == "__main__":
    main()
