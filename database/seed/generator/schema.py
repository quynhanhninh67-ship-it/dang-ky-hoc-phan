# -*- coding: utf-8 -*-
"""
Nguồn mô tả DUY NHẤT của lược đồ CSDL "Hệ thống Đăng ký Học phần" (đề tài DT04, 20 bảng).

Từ file này sinh ra:
  - database/migrations/01_create_tables_mysql.sql   (gen_migration.py)
  - docs/hoang-anh/tu-dien-du-lieu.xlsx              (gen_docs.py)
  - docs/hoang-anh/erd-20-bang.pdf / .png            (gen_docs.py)
=> Sửa lược đồ thì sửa ở đây rồi chạy lại generator, tránh lệch giữa tài liệu và SQL.

Quy ước đặt tên: tiếng Việt không dấu; riêng các định danh đặc tả gọi đích danh
(student_holds, audit_logs, idempotency_key, is_active) giữ nguyên như đặc tả.
"""

DB_NAME = "dang_ky_hoc_phan"
CHARSET = "utf8mb4"
COLLATE = "utf8mb4_unicode_ci"


class Col:
    def __init__(self, name, type_, desc, null=False, default=None, ai=False,
                 on_update=None, example=""):
        self.name, self.type, self.desc = name, type_, desc
        self.null, self.default, self.ai = null, default, ai
        self.on_update, self.example = on_update, example


class FK:
    def __init__(self, cols, ref_table, ref_cols, on_delete="RESTRICT", on_update="CASCADE"):
        self.cols = cols if isinstance(cols, list) else [cols]
        self.ref_table = ref_table
        self.ref_cols = ref_cols if isinstance(ref_cols, list) else [ref_cols]
        self.on_delete, self.on_update = on_delete, on_update


class Table:
    def __init__(self, name, title, desc, cols, pk, uniques=(), fks=(), checks=(),
                 indexes=(), kind="Thực thể mạnh"):
        self.name, self.title, self.desc = name, title, desc
        self.cols, self.pk = cols, pk
        self.uniques = list(uniques)   # [(ten_rang_buoc, [cot,...])]
        self.fks = list(fks)
        self.checks = list(checks)     # [(ten_rang_buoc, bieu_thuc, giai_thich)]
        self.indexes = list(indexes)   # [(ten_index, [cot,...])]
        self.kind = kind

    def col(self, name):
        return next(c for c in self.cols if c.name == name)


# Ghi chú MySQL 8.0.16+: cột đã nằm trong CHECK thì KHÔNG được dùng
# ON DELETE/ON UPDATE CASCADE | SET NULL (lỗi 3823). Vì vậy các FK nằm trong CHECK
# dùng RESTRICT cho cả ON DELETE và ON UPDATE.

TS = "CURRENT_TIMESTAMP"
EMAIL_CHK = "LIKE '%_@_%._%'"
PHONE_CHK = "REGEXP '^0[0-9]{9,10}$'"
GT = "gioi_tinh IN ('Nam','Nữ')"


def ACTIVE(what):
    return Col("is_active", "BOOLEAN", f"{what} còn sử dụng? BR17: không xóa vật lý, ngừng dùng thì đặt FALSE",
               default="TRUE", example="1")


TABLES = [
    # 1 ---------------------------------------------------------------
    Table("khoa", "Khoa", "Đơn vị đào tạo cấp khoa (gốc của cây tổ chức Khoa → Bộ môn → Giảng viên) — UC03.",
          [Col("khoa_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="1"),
           Col("ma_khoa", "VARCHAR(10)", "Mã khoa (chữ in hoa/số)", example="CNTT"),
           Col("ten_khoa", "VARCHAR(150)", "Tên đầy đủ của khoa", example="Khoa Công nghệ thông tin"),
           Col("ngay_thanh_lap", "DATE", "Ngày thành lập khoa", null=True, example="2005-09-01"),
           Col("dien_thoai", "VARCHAR(11)", "Số điện thoại văn phòng khoa", null=True, example="02437654321"),
           Col("email", "VARCHAR(100)", "Email văn phòng khoa", null=True, example="cntt@dkhp.edu.vn"),
           ACTIVE("Khoa"),
           Col("ngay_tao", "DATETIME", "Thời điểm tạo bản ghi", default=TS, example="2024-08-01 08:00:00")],
          pk=["khoa_id"],
          uniques=[("uq_khoa_ma", ["ma_khoa"]), ("uq_khoa_ten", ["ten_khoa"]), ("uq_khoa_email", ["email"])],
          checks=[("chk_khoa_ma", "REGEXP_LIKE(ma_khoa, '^[A-Z0-9]{2,10}$', 'c')", "Mã khoa 2–10 ký tự in hoa/số"),
                  ("chk_khoa_email", f"email IS NULL OR email {EMAIL_CHK}", "Email đúng dạng a@b.c"),
                  ("chk_khoa_dt", f"dien_thoai IS NULL OR dien_thoai {PHONE_CHK}", "SĐT 10–11 số, bắt đầu bằng 0")]),

    # 2 ---------------------------------------------------------------
    Table("bo_mon", "Bộ môn", "Bộ môn trực thuộc khoa; quản lý học phần và giảng viên.",
          [Col("bo_mon_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="3"),
           Col("ma_bo_mon", "VARCHAR(10)", "Mã bộ môn", example="KHMT"),
           Col("ten_bo_mon", "VARCHAR(150)", "Tên bộ môn", example="Bộ môn Khoa học máy tính"),
           Col("khoa_id", "INT UNSIGNED", "Khoa quản lý bộ môn (FK → khoa)", example="2"),
           ACTIVE("Bộ môn"),
           Col("ngay_tao", "DATETIME", "Thời điểm tạo bản ghi", default=TS, example="2024-08-01 08:00:00")],
          pk=["bo_mon_id"],
          uniques=[("uq_bo_mon_ma", ["ma_bo_mon"]), ("uq_bo_mon_khoa_ten", ["khoa_id", "ten_bo_mon"])],
          fks=[FK("khoa_id", "khoa", "khoa_id")],
          checks=[("chk_bo_mon_ma", "REGEXP_LIKE(ma_bo_mon, '^[A-Z0-9]{2,10}$', 'c')", "Mã bộ môn 2–10 ký tự in hoa/số")]),

    # 3 ---------------------------------------------------------------
    Table("nganh", "Ngành đào tạo", "Ngành đào tạo do khoa quản lý (UC03).",
          [Col("nganh_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="1"),
           Col("ma_nganh", "VARCHAR(10)", "Mã ngành theo danh mục của Bộ GD&ĐT", example="7480201"),
           Col("ten_nganh", "VARCHAR(150)", "Tên ngành", example="Công nghệ thông tin"),
           Col("khoa_id", "INT UNSIGNED", "Khoa quản lý ngành (FK → khoa)", example="2"),
           Col("trinh_do", "VARCHAR(10)", "Trình độ đào tạo", default="'DAI_HOC'", example="DAI_HOC"),
           Col("tong_tin_chi_ctdt", "SMALLINT UNSIGNED", "Tổng số tín chỉ của chương trình đào tạo", default="150", example="150"),
           ACTIVE("Ngành")],
          pk=["nganh_id"],
          uniques=[("uq_nganh_ma", ["ma_nganh"]), ("uq_nganh_ten_trinh_do", ["ten_nganh", "trinh_do"])],
          fks=[FK("khoa_id", "khoa", "khoa_id")],
          checks=[("chk_nganh_ma", "ma_nganh REGEXP '^[0-9]{7}$'", "Mã ngành gồm đúng 7 chữ số"),
                  ("chk_nganh_trinh_do", "trinh_do IN ('DAI_HOC','CAO_DANG')", "Chỉ nhận Đại học/Cao đẳng"),
                  ("chk_nganh_tc", "tong_tin_chi_ctdt BETWEEN 90 AND 200", "Tổng TC hợp lệ 90–200")]),

    # 4 ---------------------------------------------------------------
    Table("giang_vien", "Giảng viên", "Giảng viên thuộc bộ môn (UC08). Cột quan_ly_id tự tham chiếu tạo cây phân cấp Trưởng khoa → Trưởng bộ môn → Giảng viên.",
          [Col("giang_vien_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="15"),
           Col("ma_gv", "VARCHAR(10)", "Mã giảng viên", example="GV0015"),
           Col("ho_dem", "VARCHAR(50)", "Họ và tên đệm", example="Nguyễn Thị"),
           Col("ten", "VARCHAR(30)", "Tên", example="Hương"),
           Col("gioi_tinh", "VARCHAR(3)", "Giới tính", example="Nữ"),
           Col("hoc_vi", "VARCHAR(10)", "Học hàm/học vị", default="'ThS'", example="TS"),
           Col("email", "VARCHAR(100)", "Email công vụ", example="gv0015@dkhp.edu.vn"),
           Col("dien_thoai", "VARCHAR(11)", "Số điện thoại di động", null=True, example="0912345678"),
           Col("bo_mon_id", "INT UNSIGNED", "Bộ môn công tác (FK → bo_mon)", example="3"),
           Col("quan_ly_id", "INT UNSIGNED", "Giảng viên quản lý trực tiếp (FK tự tham chiếu → giang_vien); NULL = cấp cao nhất", null=True, example="4"),
           Col("ngay_vao_lam", "DATE", "Ngày bắt đầu công tác", example="2015-09-01"),
           Col("trang_thai", "VARCHAR(15)", "Trạng thái công tác", default="'DANG_CONG_TAC'", example="DANG_CONG_TAC")],
          pk=["giang_vien_id"],
          uniques=[("uq_gv_ma", ["ma_gv"]), ("uq_gv_email", ["email"])],
          fks=[FK("bo_mon_id", "bo_mon", "bo_mon_id"),
               FK("quan_ly_id", "giang_vien", "giang_vien_id", on_delete="SET NULL")],
          checks=[("chk_gv_gioi_tinh", GT, "Chỉ nhận 'Nam' hoặc 'Nữ'"),
                  ("chk_gv_hoc_vi", "hoc_vi IN ('CN','ThS','TS','PGS.TS','GS.TS')", "Danh mục học vị"),
                  ("chk_gv_email", f"email {EMAIL_CHK}", "Email đúng dạng"),
                  ("chk_gv_dt", f"dien_thoai IS NULL OR dien_thoai {PHONE_CHK}", "SĐT hợp lệ"),
                  ("chk_gv_trang_thai", "trang_thai IN ('DANG_CONG_TAC','NGHI_HUU','THOI_VIEC')", "Danh mục trạng thái")],
          indexes=[("ix_gv_ten", ["ten", "ho_dem"])]),

    # 5 ---------------------------------------------------------------
    Table("lop_hanh_chinh", "Lớp hành chính", "Lớp sinh hoạt (lớp khóa) của sinh viên, thuộc một ngành, có cố vấn học tập. nam_nhap_hoc xác định khóa (dùng cho BR03).",
          [Col("lop_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="7"),
           Col("ma_lop", "VARCHAR(15)", "Mã lớp hành chính", example="CNTT-K24A"),
           Col("ten_lop", "VARCHAR(100)", "Tên lớp", example="Công nghệ thông tin K24A"),
           Col("nganh_id", "INT UNSIGNED", "Ngành của lớp (FK → nganh)", example="1"),
           Col("nam_nhap_hoc", "SMALLINT UNSIGNED", "Năm nhập học (khóa)", example="2024"),
           Col("co_van_id", "INT UNSIGNED", "Cố vấn học tập (FK → giang_vien)", null=True, example="15"),
           Col("si_so_toi_da", "SMALLINT UNSIGNED", "Sĩ số tối đa của lớp", default="60", example="60")],
          pk=["lop_id"],
          uniques=[("uq_lop_ma", ["ma_lop"])],
          fks=[FK("nganh_id", "nganh", "nganh_id"),
               FK("co_van_id", "giang_vien", "giang_vien_id", on_delete="SET NULL")],
          checks=[("chk_lop_nam", "nam_nhap_hoc BETWEEN 2000 AND 2100", "Năm nhập học hợp lệ"),
                  ("chk_lop_si_so", "si_so_toi_da BETWEEN 10 AND 200", "Sĩ số 10–200")]),

    # 6 ---------------------------------------------------------------
    Table("sinh_vien", "Sinh viên", "Thông tin định danh và học vụ của sinh viên (UC08). Ngành/khoa/khóa suy ra qua lớp hành chính (không lưu lặp để đạt 3NF). trang_thai DANG_HOC ≙ ACTIVE trong đặc tả (BR04).",
          [Col("sinh_vien_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="101"),
           Col("ma_sv", "CHAR(10)", "Mã sinh viên", example="2401010001"),
           Col("ho_dem", "VARCHAR(50)", "Họ và tên đệm", example="Trần Minh"),
           Col("ten", "VARCHAR(30)", "Tên", example="Khôi"),
           Col("ngay_sinh", "DATE", "Ngày sinh", example="2006-03-15"),
           Col("gioi_tinh", "VARCHAR(3)", "Giới tính", example="Nam"),
           Col("email", "VARCHAR(100)", "Email sinh viên do trường cấp", example="2401010001@sv.dkhp.edu.vn"),
           Col("dien_thoai", "VARCHAR(11)", "Số điện thoại", null=True, example="0987654321"),
           Col("lop_id", "INT UNSIGNED", "Lớp hành chính (FK → lop_hanh_chinh)", example="7"),
           Col("trang_thai", "VARCHAR(15)", "Tình trạng học tập (DANG_HOC ≙ ACTIVE)", default="'DANG_HOC'", example="DANG_HOC"),
           Col("ngay_tao", "DATETIME", "Thời điểm tạo bản ghi", default=TS, example="2024-08-20 09:00:00")],
          pk=["sinh_vien_id"],
          uniques=[("uq_sv_ma", ["ma_sv"]), ("uq_sv_email", ["email"])],
          fks=[FK("lop_id", "lop_hanh_chinh", "lop_id")],
          checks=[("chk_sv_ma", "ma_sv REGEXP '^[0-9]{10}$'", "Mã SV gồm 10 chữ số"),
                  ("chk_sv_gioi_tinh", GT, "Chỉ nhận 'Nam' hoặc 'Nữ'"),
                  ("chk_sv_ngay_sinh", "ngay_sinh BETWEEN '1950-01-01' AND '2015-12-31'", "Ngày sinh hợp lý"),
                  ("chk_sv_email", f"email {EMAIL_CHK}", "Email đúng dạng"),
                  ("chk_sv_dt", f"dien_thoai IS NULL OR dien_thoai {PHONE_CHK}", "SĐT hợp lệ"),
                  ("chk_sv_trang_thai", "trang_thai IN ('DANG_HOC','BAO_LUU','THOI_HOC','DA_TOT_NGHIEP')", "Danh mục trạng thái")],
          indexes=[("ix_sv_ten", ["ten", "ho_dem"])]),

    # 7 ---------------------------------------------------------------
    Table("ho_so_sinh_vien", "Hồ sơ sinh viên", "Thông tin nhân thân mở rộng (UC08) — quan hệ 1–1 với sinh_vien (khóa chính đồng thời là khóa ngoại).",
          [Col("sinh_vien_id", "INT UNSIGNED", "Khóa chính, đồng thời FK → sinh_vien (quan hệ 1–1)", example="101"),
           Col("so_cccd", "CHAR(12)", "Số căn cước công dân", example="001206012345"),
           Col("ngay_cap_cccd", "DATE", "Ngày cấp CCCD", null=True, example="2021-05-10"),
           Col("noi_sinh", "VARCHAR(100)", "Nơi sinh (tỉnh/thành)", null=True, example="Hà Nội"),
           Col("que_quan", "VARCHAR(100)", "Quê quán", null=True, example="Nghệ An"),
           Col("dia_chi_thuong_tru", "VARCHAR(255)", "Địa chỉ thường trú", null=True, example="Số 12 đường Lê Lợi, phường An Phú, Nghệ An"),
           Col("dan_toc", "VARCHAR(30)", "Dân tộc", default="'Kinh'", example="Kinh"),
           Col("ton_giao", "VARCHAR(30)", "Tôn giáo", default="'Không'", example="Không"),
           Col("ho_ten_phu_huynh", "VARCHAR(100)", "Họ tên phụ huynh/người giám hộ", null=True, example="Trần Văn Hùng"),
           Col("dien_thoai_phu_huynh", "VARCHAR(11)", "SĐT phụ huynh", null=True, example="0912000111"),
           Col("ngay_cap_nhat", "DATETIME", "Thời điểm cập nhật gần nhất (tự cập nhật)", default=TS, on_update=TS, example="2025-01-05 10:00:00")],
          pk=["sinh_vien_id"],
          uniques=[("uq_hoso_cccd", ["so_cccd"])],
          fks=[FK("sinh_vien_id", "sinh_vien", "sinh_vien_id", on_delete="CASCADE")],
          checks=[("chk_hoso_cccd", "so_cccd REGEXP '^[0-9]{12}$'", "CCCD gồm đúng 12 chữ số"),
                  ("chk_hoso_dt_ph", f"dien_thoai_phu_huynh IS NULL OR dien_thoai_phu_huynh {PHONE_CHK}", "SĐT hợp lệ")],
          kind="Thực thể phụ thuộc tồn tại (1–1)"),

    # 8 ---------------------------------------------------------------
    Table("tai_khoan", "Tài khoản", "Tài khoản đăng nhập hệ thống (UC01, UC02); 1–1 tùy chọn với sinh_vien hoặc giang_vien tùy vai trò.",
          [Col("tai_khoan_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="1"),
           Col("ten_dang_nhap", "VARCHAR(50)", "Tên đăng nhập", example="2401010001"),
           Col("mat_khau_hash", "CHAR(60)", "Mật khẩu đã băm bcrypt (không lưu mật khẩu gốc)", example="$2b$10$...(60 ký tự)"),
           Col("vai_tro", "VARCHAR(15)", "Vai trò: QUAN_TRI (A01), PHONG_DAO_TAO (A02), GIANG_VIEN (A03), SINH_VIEN (A04)", example="SINH_VIEN"),
           Col("ten_hien_thi", "VARCHAR(100)", "Họ tên cán bộ — chỉ dùng cho QUAN_TRI/PHONG_DAO_TAO (SV, GV lấy tên từ bảng gốc)", null=True, example="Phạm Thu Hà"),
           Col("sinh_vien_id", "INT UNSIGNED", "Sinh viên sở hữu (FK → sinh_vien, UNIQUE ⇒ 1–1)", null=True, example="101"),
           Col("giang_vien_id", "INT UNSIGNED", "Giảng viên sở hữu (FK → giang_vien, UNIQUE ⇒ 1–1)", null=True, example="NULL"),
           Col("trang_thai", "VARCHAR(10)", "Trạng thái tài khoản", default="'HOAT_DONG'", example="HOAT_DONG"),
           Col("lan_dang_nhap_cuoi", "DATETIME", "Lần đăng nhập gần nhất", null=True, example="2026-11-28 20:15:00"),
           Col("ngay_tao", "DATETIME", "Thời điểm tạo tài khoản", default=TS, example="2024-08-20 09:00:00")],
          pk=["tai_khoan_id"],
          uniques=[("uq_tk_ten", ["ten_dang_nhap"]), ("uq_tk_sv", ["sinh_vien_id"]), ("uq_tk_gv", ["giang_vien_id"])],
          fks=[FK("sinh_vien_id", "sinh_vien", "sinh_vien_id", on_delete="RESTRICT", on_update="RESTRICT"),
               FK("giang_vien_id", "giang_vien", "giang_vien_id", on_delete="RESTRICT", on_update="RESTRICT")],
          checks=[("chk_tk_vai_tro", "vai_tro IN ('QUAN_TRI','PHONG_DAO_TAO','GIANG_VIEN','SINH_VIEN')", "Danh mục vai trò A01–A04 (BR01)"),
                  ("chk_tk_chu_so_huu",
                   "(vai_tro = 'SINH_VIEN'  AND sinh_vien_id IS NOT NULL AND giang_vien_id IS NULL) OR "
                   "(vai_tro = 'GIANG_VIEN' AND giang_vien_id IS NOT NULL AND sinh_vien_id IS NULL) OR "
                   "(vai_tro IN ('QUAN_TRI','PHONG_DAO_TAO') AND sinh_vien_id IS NULL AND giang_vien_id IS NULL)",
                   "Vai trò phải khớp đúng một chủ sở hữu"),
                  ("chk_tk_ten_hien_thi", "(vai_tro IN ('QUAN_TRI','PHONG_DAO_TAO')) = (ten_hien_thi IS NOT NULL)",
                   "Chỉ tài khoản cán bộ mới lưu tên hiển thị (tránh lặp tên SV/GV)"),
                  ("chk_tk_trang_thai", "trang_thai IN ('HOAT_DONG','KHOA')", "Danh mục trạng thái"),
                  ("chk_tk_hash", "CHAR_LENGTH(mat_khau_hash) = 60", "Chuỗi bcrypt dài 60 ký tự")]),

    # 9 ---------------------------------------------------------------
    Table("hoc_phan", "Học phần", "Danh mục học phần (môn học) do bộ môn phụ trách (UC04).",
          [Col("hoc_phan_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="20"),
           Col("ma_hp", "VARCHAR(10)", "Mã học phần", example="IT2001"),
           Col("ten_hp", "VARCHAR(150)", "Tên học phần", example="Cấu trúc dữ liệu và giải thuật"),
           Col("so_tin_chi", "TINYINT UNSIGNED", "Số tín chỉ", example="3"),
           Col("so_tiet_lt", "SMALLINT UNSIGNED", "Số tiết lý thuyết", default="0", example="30"),
           Col("so_tiet_th", "SMALLINT UNSIGNED", "Số tiết thực hành", default="0", example="30"),
           Col("ty_le_qua_trinh", "DECIMAL(3,2)", "Trọng số điểm quá trình (phần còn lại là điểm thi)", default="0.40", example="0.40"),
           Col("bo_mon_id", "INT UNSIGNED", "Bộ môn phụ trách (FK → bo_mon)", example="3"),
           Col("mo_ta", "TEXT", "Mô tả tóm tắt học phần", null=True, example="Danh sách, ngăn xếp, cây, đồ thị..."),
           ACTIVE("Học phần")],
          pk=["hoc_phan_id"],
          uniques=[("uq_hp_ma", ["ma_hp"])],
          fks=[FK("bo_mon_id", "bo_mon", "bo_mon_id")],
          checks=[("chk_hp_ma", "REGEXP_LIKE(ma_hp, '^[A-Z]{2,4}[0-9]{4}$', 'c')", "Mã HP: 2–4 chữ + 4 số"),
                  ("chk_hp_tc", "so_tin_chi BETWEEN 1 AND 10", "Số TC 1–10"),
                  ("chk_hp_tiet", "so_tiet_lt + so_tiet_th > 0", "Phải có ít nhất 1 tiết"),
                  ("chk_hp_ty_le", "ty_le_qua_trinh BETWEEN 0 AND 1", "Trọng số trong [0;1]")],
          indexes=[("ix_hp_ten", ["ten_hp"])]),

    # 10 --------------------------------------------------------------
    Table("hoc_phan_dieu_kien", "Học phần điều kiện", "Quan hệ N–N tự tham chiếu trên hoc_phan (UC05, BR06): học phần A cần học phần B là tiên quyết / học trước / song hành. Chống chu trình bằng thủ tục/trigger (phần DBA).",
          [Col("hoc_phan_id", "INT UNSIGNED", "Học phần cần điều kiện (FK → hoc_phan)", example="20"),
           Col("hoc_phan_dk_id", "INT UNSIGNED", "Học phần điều kiện (FK → hoc_phan)", example="18"),
           Col("loai_dieu_kien", "VARCHAR(10)", "TIEN_QUYET: phải đạt; HOC_TRUOC: phải đã học; SONG_HANH: học trước hoặc cùng kỳ", default="'TIEN_QUYET'", example="TIEN_QUYET")],
          pk=["hoc_phan_id", "hoc_phan_dk_id"],
          fks=[FK("hoc_phan_id", "hoc_phan", "hoc_phan_id", on_delete="RESTRICT", on_update="RESTRICT"),
               FK("hoc_phan_dk_id", "hoc_phan", "hoc_phan_id", on_delete="RESTRICT", on_update="RESTRICT")],
          checks=[("chk_hpdk_khac_nhau", "hoc_phan_id <> hoc_phan_dk_id", "Không tự làm điều kiện của chính mình"),
                  ("chk_hpdk_loai", "loai_dieu_kien IN ('TIEN_QUYET','HOC_TRUOC','SONG_HANH')", "Danh mục loại")],
          indexes=[("ix_hpdk_dk", ["hoc_phan_dk_id"])],
          kind="Bảng liên kết N–N (tự tham chiếu)"),

    # 11 --------------------------------------------------------------
    Table("hoc_ky", "Học kỳ", "Học kỳ (UC06, UC20). Năm học được gộp vào đây (cột nam_hoc). Giữ hạn hủy (BR11), giới hạn tín chỉ (BR10) và trạng thái chốt học kỳ.",
          [Col("hoc_ky_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="8"),
           Col("ma_hoc_ky", "CHAR(5)", "Mã học kỳ = năm bắt đầu + số thứ tự (khóa dự tuyển)", example="20262"),
           Col("nam_hoc", "CHAR(9)", "Năm học dạng YYYY-YYYY", example="2026-2027"),
           Col("so_thu_tu", "TINYINT UNSIGNED", "Số thứ tự học kỳ trong năm (1, 2; 3 = hè)", example="2"),
           Col("ngay_bat_dau", "DATE", "Ngày bắt đầu học", example="2027-01-18"),
           Col("ngay_ket_thuc", "DATE", "Ngày kết thúc học kỳ", example="2027-06-06"),
           Col("han_huy_dang_ky", "DATETIME", "Hạn cuối được hủy đăng ký (BR11)", example="2027-01-31 23:59:59"),
           Col("tin_chi_toi_thieu", "TINYINT UNSIGNED", "Số tín chỉ tối thiểu phải đăng ký", default="10", example="10"),
           Col("tin_chi_toi_da", "TINYINT UNSIGNED", "Số tín chỉ tối đa được đăng ký (BR10)", default="25", example="25"),
           Col("trang_thai", "VARCHAR(12)", "Trạng thái: CHUAN_BI → MO_DANG_KY → DANG_HOC → DA_CHOT (UC20)", default="'CHUAN_BI'", example="MO_DANG_KY")],
          pk=["hoc_ky_id"],
          uniques=[("uq_hoc_ky_ma", ["ma_hoc_ky"]), ("uq_hoc_ky_nam_stt", ["nam_hoc", "so_thu_tu"])],
          checks=[("chk_hk_nam_hoc", "REGEXP_LIKE(nam_hoc, '^[0-9]{4}-[0-9]{4}$') AND "
                   "CAST(RIGHT(nam_hoc,4) AS UNSIGNED) = CAST(LEFT(nam_hoc,4) AS UNSIGNED) + 1",
                   "Dạng YYYY-YYYY, năm sau = năm trước + 1"),
                  ("chk_hk_stt", "so_thu_tu IN (1,2,3)", "Kỳ 1, 2 hoặc 3 (hè)"),
                  ("chk_hk_ma", "ma_hoc_ky = CONCAT(LEFT(nam_hoc,4), so_thu_tu)", "Mã HK khớp năm học + số thứ tự"),
                  ("chk_hk_ngay", "ngay_ket_thuc > ngay_bat_dau", "Ngày kết thúc sau ngày bắt đầu"),
                  ("chk_hk_han_huy", "han_huy_dang_ky < ngay_ket_thuc", "Hạn hủy nằm trước khi kết thúc kỳ"),
                  ("chk_hk_tin_chi", "tin_chi_toi_thieu <= tin_chi_toi_da AND tin_chi_toi_da <= 40", "0 ≤ min ≤ max ≤ 40"),
                  ("chk_hk_trang_thai", "trang_thai IN ('CHUAN_BI','MO_DANG_KY','DANG_HOC','DA_CHOT')", "Danh mục trạng thái")]),

    # 12 --------------------------------------------------------------
    Table("phong_hoc", "Phòng học", "Phòng học/phòng máy dùng xếp lịch (UC07).",
          [Col("phong_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="12"),
           Col("ma_phong", "VARCHAR(10)", "Mã phòng", example="A2-301"),
           Col("toa_nha", "VARCHAR(10)", "Tòa nhà", example="A2"),
           Col("tang", "TINYINT UNSIGNED", "Tầng", default="1", example="3"),
           Col("suc_chua", "SMALLINT UNSIGNED", "Sức chứa (chỗ ngồi)", example="80"),
           Col("loai_phong", "VARCHAR(10)", "Loại phòng", default="'LY_THUYET'", example="LY_THUYET"),
           ACTIVE("Phòng học")],
          pk=["phong_id"],
          uniques=[("uq_phong_ma", ["ma_phong"])],
          checks=[("chk_phong_suc_chua", "suc_chua BETWEEN 10 AND 500", "Sức chứa 10–500"),
                  ("chk_phong_tang", "tang BETWEEN 1 AND 30", "Tầng 1–30"),
                  ("chk_phong_loai", "loai_phong IN ('LY_THUYET','THUC_HANH','HOI_TRUONG')", "Danh mục loại phòng")]),

    # 13 --------------------------------------------------------------
    Table("lop_hoc_phan", "Lớp học phần", "Nhóm lớp của học phần mở trong học kỳ (UC09). si_so_hien_tai là bộ đếm cập nhật cùng giao dịch đăng ký/hủy với SELECT ... FOR UPDATE (BR08, BR11); diem_cong_bo_luc khóa điểm của lớp (UC17, BR14).",
          [Col("lop_hp_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="350"),
           Col("ma_lop_hp", "VARCHAR(20)", "Mã lớp học phần = mã HP + mã HK + nhóm", example="IT2010-20262-02"),
           Col("hoc_phan_id", "INT UNSIGNED", "Học phần (FK → hoc_phan)", example="20"),
           Col("hoc_ky_id", "INT UNSIGNED", "Học kỳ mở lớp (FK → hoc_ky)", example="8"),
           Col("nhom", "TINYINT UNSIGNED", "Số thứ tự nhóm lớp của học phần trong kỳ (BR02)", default="1", example="2"),
           Col("giang_vien_id", "INT UNSIGNED", "Giảng viên phụ trách (FK → giang_vien); NULL = chưa phân công", null=True, example="15"),
           Col("si_so_toi_da", "SMALLINT UNSIGNED", "Sức chứa tối đa của lớp (BR08)", default="60", example="60"),
           Col("si_so_toi_thieu", "SMALLINT UNSIGNED", "Sĩ số tối thiểu để duy trì lớp", default="15", example="15"),
           Col("si_so_hien_tai", "SMALLINT UNSIGNED", "Số lượt đăng ký còn hiệu lực — tăng/giảm trong cùng giao dịch đăng ký/hủy (BR08, BR11)", default="0", example="42"),
           Col("trang_thai", "VARCHAR(12)", "Trạng thái lớp", default="'MO_DANG_KY'", example="MO_DANG_KY"),
           Col("diem_cong_bo_luc", "DATETIME", "Thời điểm giảng viên công bố điểm; khác NULL ⇒ điểm của lớp bị khóa (BR14)", null=True, example="2026-06-25 16:00:00"),
           Col("ngay_tao", "DATETIME", "Thời điểm tạo lớp", default=TS, example="2026-11-10 08:00:00")],
          pk=["lop_hp_id"],
          uniques=[("uq_lhp_ma", ["ma_lop_hp"]), ("uq_lhp_hp_hk_nhom", ["hoc_phan_id", "hoc_ky_id", "nhom"])],
          fks=[FK("hoc_phan_id", "hoc_phan", "hoc_phan_id"),
               FK("hoc_ky_id", "hoc_ky", "hoc_ky_id"),
               FK("giang_vien_id", "giang_vien", "giang_vien_id", on_delete="SET NULL")],
          checks=[("chk_lhp_nhom", "nhom BETWEEN 1 AND 99", "Nhóm 1–99"),
                  ("chk_lhp_si_so", "si_so_toi_thieu > 0 AND si_so_toi_thieu <= si_so_toi_da AND si_so_toi_da <= 300",
                   "0 < tối thiểu ≤ tối đa ≤ 300"),
                  ("chk_lhp_suc_chua", "si_so_hien_tai <= si_so_toi_da", "Không vượt sức chứa (BR08)"),
                  ("chk_lhp_trang_thai", "trang_thai IN ('MO_DANG_KY','DA_KHOA_DK','DANG_HOC','KET_THUC','HUY')", "Danh mục trạng thái")],
          indexes=[("ix_lhp_hoc_ky", ["hoc_ky_id", "trang_thai"]), ("ix_lhp_gv", ["giang_vien_id"])]),

    # 14 --------------------------------------------------------------
    Table("lich_hoc", "Lịch học (buổi học)", "THỰC THỂ YẾU: buổi học trong tuần của lớp học phần, định danh bởi (lop_hp_id, buoi_so); bị xóa theo lớp học phần. Dùng kiểm tra trùng lịch (BR09, BR12).",
          [Col("lop_hp_id", "INT UNSIGNED", "Lớp học phần sở hữu (FK định danh → lop_hoc_phan)", example="350"),
           Col("buoi_so", "TINYINT UNSIGNED", "Khóa bộ phận: số thứ tự buổi trong tuần của lớp", example="1"),
           Col("thu", "TINYINT UNSIGNED", "Thứ trong tuần (2 = Thứ Hai … 8 = Chủ nhật)", example="3"),
           Col("tiet_bat_dau", "TINYINT UNSIGNED", "Tiết bắt đầu (1–15)", example="1"),
           Col("so_tiet", "TINYINT UNSIGNED", "Số tiết liên tiếp", example="3"),
           Col("phong_id", "INT UNSIGNED", "Phòng học (FK → phong_hoc)", example="12"),
           Col("tuan_bat_dau", "TINYINT UNSIGNED", "Tuần học bắt đầu (tính từ ngày bắt đầu học kỳ)", default="1", example="1"),
           Col("tuan_ket_thuc", "TINYINT UNSIGNED", "Tuần học kết thúc", default="15", example="15")],
          pk=["lop_hp_id", "buoi_so"],
          uniques=[("uq_lich_lop_thu_tiet", ["lop_hp_id", "thu", "tiet_bat_dau"])],
          fks=[FK("lop_hp_id", "lop_hoc_phan", "lop_hp_id", on_delete="CASCADE"),
               FK("phong_id", "phong_hoc", "phong_id")],
          checks=[("chk_lich_buoi", "buoi_so BETWEEN 1 AND 7", "Tối đa 7 buổi/tuần"),
                  ("chk_lich_thu", "thu BETWEEN 2 AND 8", "Thứ 2 … Chủ nhật (8)"),
                  ("chk_lich_tiet", "tiet_bat_dau BETWEEN 1 AND 15 AND so_tiet BETWEEN 1 AND 6 AND tiet_bat_dau + so_tiet - 1 <= 15",
                   "Ca học nằm trong tiết 1–15, tối đa 6 tiết"),
                  ("chk_lich_tuan", "tuan_bat_dau BETWEEN 1 AND 25 AND tuan_ket_thuc BETWEEN tuan_bat_dau AND 25", "Tuần hợp lệ")],
          indexes=[("ix_lich_phong", ["phong_id", "thu", "tiet_bat_dau"])],
          kind="Thực thể yếu"),

    # 15 --------------------------------------------------------------
    Table("dot_dang_ky", "Đợt đăng ký", "Khoảng thời gian mở đăng ký của học kỳ (UC06), riêng cho từng khóa sinh viên (BR03); khoa_ap_dung NULL = áp dụng mọi khóa.",
          [Col("dot_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="31"),
           Col("hoc_ky_id", "INT UNSIGNED", "Học kỳ được đăng ký (FK → hoc_ky)", example="8"),
           Col("ten_dot", "VARCHAR(100)", "Tên đợt", example="Đợt 1 – K2024"),
           Col("khoa_ap_dung", "SMALLINT UNSIGNED", "Khóa sinh viên được đăng ký (năm nhập học); NULL = mọi khóa", null=True, example="2024"),
           Col("bat_dau", "DATETIME", "Thời điểm mở cổng", example="2026-11-26 08:00:00"),
           Col("ket_thuc", "DATETIME", "Thời điểm đóng cổng", example="2026-12-10 23:59:59")],
          pk=["dot_id"],
          uniques=[("uq_dot_hk_ten", ["hoc_ky_id", "ten_dot"])],
          fks=[FK("hoc_ky_id", "hoc_ky", "hoc_ky_id")],
          checks=[("chk_dot_thoi_gian", "ket_thuc > bat_dau", "Đóng sau khi mở"),
                  ("chk_dot_khoa", "khoa_ap_dung IS NULL OR khoa_ap_dung BETWEEN 2000 AND 2100", "Năm nhập học hợp lệ")],
          indexes=[("ix_dot_hk_khoa", ["hoc_ky_id", "khoa_ap_dung"])]),

    # 16 --------------------------------------------------------------
    Table("dang_ky", "Đăng ký (lượt đăng ký)", "Bảng liên kết N–N giữa sinh_vien và lop_hoc_phan (UC12, UC13); mỗi dòng là một lượt đăng ký. Không xóa vật lý — hủy thì đổi trạng thái (BR17).",
          [Col("dang_ky_id", "BIGINT UNSIGNED", "Khóa chính tự tăng", ai=True, example="100245"),
           Col("sinh_vien_id", "INT UNSIGNED", "Sinh viên đăng ký (FK → sinh_vien)", example="101"),
           Col("lop_hp_id", "INT UNSIGNED", "Lớp học phần được đăng ký (FK → lop_hoc_phan)", example="350"),
           Col("dot_id", "INT UNSIGNED", "Đợt đăng ký ghi nhận lượt này (FK → dot_dang_ky)", example="31"),
           Col("thoi_gian_dang_ky", "DATETIME", "Thời điểm đăng ký", default=TS, example="2026-11-26 08:03:12"),
           Col("trang_thai", "VARCHAR(10)", "DA_DANG_KY (= REGISTERED trong đặc tả) hoặc DA_HUY", default="'DA_DANG_KY'", example="DA_DANG_KY"),
           Col("thoi_gian_huy", "DATETIME", "Thời điểm hủy (chỉ khi trạng thái DA_HUY)", null=True, example="NULL"),
           Col("ly_do_huy", "VARCHAR(255)", "Lý do hủy", null=True, example="Trùng lịch học"),
           Col("idempotency_key", "CHAR(36)", "Khóa chống gửi lặp (UUID) do client sinh cho mỗi yêu cầu đăng ký (BR16); NULL với dữ liệu chuyển đổi", null=True, example="3f2b8c1e-9d4a-4e7b-a1c2-5b6d7e8f9a0b")],
          pk=["dang_ky_id"],
          uniques=[("uq_dk_sv_lhp", ["sinh_vien_id", "lop_hp_id"]), ("uq_dk_idempotency", ["idempotency_key"])],
          fks=[FK("sinh_vien_id", "sinh_vien", "sinh_vien_id"),
               FK("lop_hp_id", "lop_hoc_phan", "lop_hp_id"),
               FK("dot_id", "dot_dang_ky", "dot_id")],
          checks=[("chk_dk_trang_thai", "trang_thai IN ('DA_DANG_KY','DA_HUY')", "Danh mục trạng thái"),
                  ("chk_dk_huy",
                   "(trang_thai = 'DA_HUY' AND thoi_gian_huy IS NOT NULL) OR "
                   "(trang_thai <> 'DA_HUY' AND thoi_gian_huy IS NULL AND ly_do_huy IS NULL)",
                   "Có thời gian hủy ⇔ trạng thái DA_HUY"),
                  ("chk_dk_thoi_gian_huy", "thoi_gian_huy IS NULL OR thoi_gian_huy >= thoi_gian_dang_ky", "Hủy sau khi đăng ký"),
                  ("chk_dk_idem", "idempotency_key IS NULL OR REGEXP_LIKE(idempotency_key, '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', 'c')",
                   "Đúng định dạng UUID chữ thường")],
          indexes=[("ix_dk_lhp_tt", ["lop_hp_id", "trang_thai"]), ("ix_dk_dot", ["dot_id"])],
          kind="Bảng liên kết N–N (có thuộc tính)"),

    # 17 --------------------------------------------------------------
    Table("ket_qua_hoc_tap", "Kết quả học tập", "Điểm của một lượt đăng ký (UC16) — quan hệ 1–1 với dang_ky. Điểm tổng kết/điểm chữ/GPA KHÔNG lưu (suy ra) để tránh phụ thuộc bắc cầu. Trạng thái công bố nằm ở lop_hoc_phan.",
          [Col("dang_ky_id", "BIGINT UNSIGNED", "Khóa chính, đồng thời FK → dang_ky (quan hệ 1–1)", example="100245"),
           Col("diem_qua_trinh", "DECIMAL(4,2)", "Điểm quá trình thang 10 (BR13)", null=True, example="7.50"),
           Col("diem_thi", "DECIMAL(4,2)", "Điểm thi kết thúc học phần thang 10 (BR13)", null=True, example="6.00"),
           Col("lan_thi", "TINYINT UNSIGNED", "Lần thi (1 = chính thức, 2 = thi lại)", default="1", example="1"),
           Col("nguoi_nhap_id", "INT UNSIGNED", "Tài khoản nhập/sửa điểm gần nhất (FK → tai_khoan)", null=True, example="5"),
           Col("ngay_nhap_diem", "DATETIME", "Thời điểm nhập/sửa điểm gần nhất", default=TS, example="2026-06-20 14:00:00"),
           Col("ghi_chu", "VARCHAR(255)", "Ghi chú (vắng thi, phúc khảo…)", null=True, example="NULL")],
          pk=["dang_ky_id"],
          fks=[FK("dang_ky_id", "dang_ky", "dang_ky_id", on_delete="CASCADE"),
               FK("nguoi_nhap_id", "tai_khoan", "tai_khoan_id", on_delete="SET NULL")],
          checks=[("chk_kq_diem_qt", "diem_qua_trinh IS NULL OR diem_qua_trinh BETWEEN 0 AND 10", "Điểm 0–10 (BR13)"),
                  ("chk_kq_diem_thi", "diem_thi IS NULL OR diem_thi BETWEEN 0 AND 10", "Điểm 0–10 (BR13)"),
                  ("chk_kq_lan_thi", "lan_thi IN (1,2)", "Tối đa 2 lần thi")],
          kind="Thực thể phụ thuộc tồn tại (1–1)"),

    # 18 --------------------------------------------------------------
    Table("chuong_trinh_dao_tao", "Chương trình đào tạo", "Bảng liên kết N–N giữa nganh và hoc_phan (UC03, BR05): học phần thuộc CTĐT của ngành nào, học kỳ gợi ý, bắt buộc/tự chọn.",
          [Col("nganh_id", "INT UNSIGNED", "Ngành (FK → nganh)", example="1"),
           Col("hoc_phan_id", "INT UNSIGNED", "Học phần (FK → hoc_phan)", example="20"),
           Col("hoc_ky_goi_y", "TINYINT UNSIGNED", "Học kỳ gợi ý trong lộ trình (1–10)", example="3"),
           Col("loai_hp", "VARCHAR(10)", "Bắt buộc hay tự chọn", default="'BAT_BUOC'", example="BAT_BUOC"),
           Col("khoi_kien_thuc", "VARCHAR(15)", "Khối kiến thức", example="CO_SO_NGANH")],
          pk=["nganh_id", "hoc_phan_id"],
          fks=[FK("nganh_id", "nganh", "nganh_id", on_delete="CASCADE"),
               FK("hoc_phan_id", "hoc_phan", "hoc_phan_id")],
          checks=[("chk_ctdt_hk", "hoc_ky_goi_y BETWEEN 1 AND 10", "Học kỳ 1–10"),
                  ("chk_ctdt_loai", "loai_hp IN ('BAT_BUOC','TU_CHON')", "Danh mục loại"),
                  ("chk_ctdt_khoi", "khoi_kien_thuc IN ('DAI_CUONG','CO_SO_NGANH','CHUYEN_NGANH','TOT_NGHIEP')", "Danh mục khối")],
          indexes=[("ix_ctdt_hp", ["hoc_phan_id"])],
          kind="Bảng liên kết N–N (có thuộc tính)"),

    # 19 --------------------------------------------------------------
    Table("student_holds", "Khóa đăng ký sinh viên", "Lệnh khóa đăng ký của sinh viên (UC10, BR04) — tên bảng theo đặc tả. Lệnh đang hiệu lực: thoi_gian_go IS NULL và (ket_thuc IS NULL hoặc ket_thuc > NOW()). Không xóa, gỡ khóa thì ghi người/thời điểm gỡ.",
          [Col("hold_id", "INT UNSIGNED", "Khóa chính tự tăng", ai=True, example="12"),
           Col("sinh_vien_id", "INT UNSIGNED", "Sinh viên bị khóa (FK → sinh_vien)", example="101"),
           Col("loai_khoa", "VARCHAR(12)", "Phân loại: HOC_PHI, HOC_VU, KY_LUAT, HANH_CHINH", example="HOC_PHI"),
           Col("ly_do", "VARCHAR(255)", "Diễn giải lý do khóa", example="Chưa hoàn thành học phí học kỳ 20261"),
           Col("bat_dau", "DATETIME", "Thời điểm bắt đầu khóa", default=TS, example="2026-10-20 08:00:00"),
           Col("ket_thuc", "DATETIME", "Thời điểm tự hết hiệu lực; NULL = đến khi được gỡ", null=True, example="NULL"),
           Col("nguoi_tao_id", "INT UNSIGNED", "Cán bộ tạo lệnh khóa (FK → tai_khoan)", example="2"),
           Col("thoi_gian_go", "DATETIME", "Thời điểm gỡ khóa; NULL = chưa gỡ", null=True, example="NULL"),
           Col("nguoi_go_id", "INT UNSIGNED", "Cán bộ gỡ khóa (FK → tai_khoan)", null=True, example="NULL")],
          pk=["hold_id"],
          fks=[FK("sinh_vien_id", "sinh_vien", "sinh_vien_id"),
               FK("nguoi_tao_id", "tai_khoan", "tai_khoan_id"),
               FK("nguoi_go_id", "tai_khoan", "tai_khoan_id", on_delete="RESTRICT", on_update="RESTRICT")],
          checks=[("chk_hold_loai", "loai_khoa IN ('HOC_PHI','HOC_VU','KY_LUAT','HANH_CHINH')", "Danh mục loại khóa"),
                  ("chk_hold_ket_thuc", "ket_thuc IS NULL OR ket_thuc > bat_dau", "Kết thúc sau khi bắt đầu"),
                  ("chk_hold_go", "(thoi_gian_go IS NULL) = (nguoi_go_id IS NULL) AND (thoi_gian_go IS NULL OR thoi_gian_go >= bat_dau)",
                   "Gỡ khóa phải ghi đủ người gỡ và thời điểm gỡ")],
          indexes=[("ix_hold_sv", ["sinh_vien_id", "thoi_gian_go"])]),

    # 20 --------------------------------------------------------------
    Table("audit_logs", "Nhật ký hệ thống", "Nhật ký thao tác (A01, BR14, BR17) — tên bảng theo đặc tả. Ghi đăng ký/hủy, nhập/công bố/sửa điểm, khóa đăng ký, chốt học kỳ…; chỉ thêm, không sửa/xóa.",
          [Col("audit_id", "BIGINT UNSIGNED", "Khóa chính tự tăng", ai=True, example="5021"),
           Col("thoi_gian", "DATETIME(3)", "Thời điểm thao tác (đến mili giây)", default="CURRENT_TIMESTAMP(3)", example="2026-11-26 08:03:12.345"),
           Col("tai_khoan_id", "INT UNSIGNED", "Tài khoản thực hiện (FK → tai_khoan); NULL = tác vụ hệ thống", null=True, example="57"),
           Col("hanh_dong", "VARCHAR(25)", "Loại thao tác", example="SUA_DIEM_SAU_CONG_BO"),
           Col("bang_tac_dong", "VARCHAR(64)", "Bảng bị tác động", null=True, example="ket_qua_hoc_tap"),
           Col("khoa_ban_ghi", "VARCHAR(64)", "Giá trị khóa của bản ghi bị tác động", null=True, example="100245"),
           Col("du_lieu_cu", "JSON", "Giá trị trước khi thay đổi", null=True, example='{"diem_thi": 4.5}'),
           Col("du_lieu_moi", "JSON", "Giá trị sau khi thay đổi", null=True, example='{"diem_thi": 5.5}'),
           Col("ly_do", "VARCHAR(255)", "Lý do (bắt buộc khi sửa điểm sau công bố — BR14)", null=True, example="Phúc khảo bài thi"),
           Col("dia_chi_ip", "VARCHAR(45)", "Địa chỉ IP (IPv4/IPv6) của máy thực hiện", null=True, example="10.10.3.25")],
          pk=["audit_id"],
          fks=[FK("tai_khoan_id", "tai_khoan", "tai_khoan_id")],
          checks=[("chk_audit_hanh_dong",
                   "hanh_dong IN ('DANG_NHAP','DANG_KY','HUY_DANG_KY','NHAP_DIEM','CONG_BO_DIEM','SUA_DIEM_SAU_CONG_BO',"
                   "'KHOA_DANG_KY','GO_KHOA_DANG_KY','CHOT_HOC_KY','PHAN_QUYEN','KHAC')", "Danh mục thao tác"),
                  ("chk_audit_ly_do", "hanh_dong <> 'SUA_DIEM_SAU_CONG_BO' OR (ly_do IS NOT NULL AND ly_do <> '')",
                   "Sửa điểm sau công bố bắt buộc có lý do (BR14)")],
          indexes=[("ix_audit_ban_ghi", ["bang_tac_dong", "khoa_ban_ghi"]), ("ix_audit_tk_tg", ["tai_khoan_id", "thoi_gian"]),
                   ("ix_audit_hd_tg", ["hanh_dong", "thoi_gian"])]),
]

assert len(TABLES) == 20, len(TABLES)
BY_NAME = {t.name: t for t in TABLES}
