-- =============================================================================
-- 01_create_tables_mysql.sql
-- Hệ thống ĐĂNG KÝ HỌC PHẦN (đề tài DT04) — tạo 20 bảng (chuẩn 3NF)
-- Người thực hiện : Nguyễn Hoàng Anh (DB Architect)
-- Yêu cầu        : MySQL 8.0.16+ (CHECK được thực thi), InnoDB, utf8mb4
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

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
SET sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

CREATE DATABASE IF NOT EXISTS dang_ky_hoc_phan
  DEFAULT CHARACTER SET utf8mb4 DEFAULT COLLATE utf8mb4_unicode_ci;
USE dang_ky_hoc_phan;

-- Xóa bảng cũ theo thứ tự ngược phụ thuộc để chạy lại được nhiều lần
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS audit_logs;
DROP TABLE IF EXISTS student_holds;
DROP TABLE IF EXISTS chuong_trinh_dao_tao;
DROP TABLE IF EXISTS ket_qua_hoc_tap;
DROP TABLE IF EXISTS dang_ky;
DROP TABLE IF EXISTS dot_dang_ky;
DROP TABLE IF EXISTS lich_hoc;
DROP TABLE IF EXISTS lop_hoc_phan;
DROP TABLE IF EXISTS phong_hoc;
DROP TABLE IF EXISTS hoc_ky;
DROP TABLE IF EXISTS hoc_phan_dieu_kien;
DROP TABLE IF EXISTS hoc_phan;
DROP TABLE IF EXISTS tai_khoan;
DROP TABLE IF EXISTS ho_so_sinh_vien;
DROP TABLE IF EXISTS sinh_vien;
DROP TABLE IF EXISTS lop_hanh_chinh;
DROP TABLE IF EXISTS giang_vien;
DROP TABLE IF EXISTS nganh;
DROP TABLE IF EXISTS bo_mon;
DROP TABLE IF EXISTS khoa;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------------
-- 01. khoa — Khoa [Thực thể mạnh]
--     Đơn vị đào tạo cấp khoa (gốc của cây tổ chức Khoa → Bộ môn → Giảng viên) — UC03.
-- ---------------------------------------------------------------------------
CREATE TABLE khoa (
  khoa_id                INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_khoa                VARCHAR(10) NOT NULL COMMENT 'Mã khoa (chữ in hoa/số)',
  ten_khoa               VARCHAR(150) NOT NULL COMMENT 'Tên đầy đủ của khoa',
  ngay_thanh_lap         DATE NULL COMMENT 'Ngày thành lập khoa',
  dien_thoai             VARCHAR(11) NULL COMMENT 'Số điện thoại văn phòng khoa',
  email                  VARCHAR(100) NULL COMMENT 'Email văn phòng khoa',
  is_active              BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Khoa còn sử dụng? BR17: không xóa vật lý, ngừng dùng thì đặt FALSE',
  ngay_tao               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm tạo bản ghi',
  CONSTRAINT pk_khoa PRIMARY KEY (khoa_id),
  CONSTRAINT uq_khoa_ma UNIQUE (ma_khoa),
  CONSTRAINT uq_khoa_ten UNIQUE (ten_khoa),
  CONSTRAINT uq_khoa_email UNIQUE (email),
  CONSTRAINT chk_khoa_ma CHECK (REGEXP_LIKE(ma_khoa, '^[A-Z0-9]{2,10}$', 'c')),
  CONSTRAINT chk_khoa_email CHECK (email IS NULL OR email LIKE '%_@_%._%'),
  CONSTRAINT chk_khoa_dt CHECK (dien_thoai IS NULL OR dien_thoai REGEXP '^0[0-9]{9,10}$')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Khoa: Đơn vị đào tạo cấp khoa (gốc của cây tổ chức Khoa → Bộ môn → Giảng viên) — UC03.';

-- ---------------------------------------------------------------------------
-- 02. bo_mon — Bộ môn [Thực thể mạnh]
--     Bộ môn trực thuộc khoa; quản lý học phần và giảng viên.
-- ---------------------------------------------------------------------------
CREATE TABLE bo_mon (
  bo_mon_id              INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_bo_mon              VARCHAR(10) NOT NULL COMMENT 'Mã bộ môn',
  ten_bo_mon             VARCHAR(150) NOT NULL COMMENT 'Tên bộ môn',
  khoa_id                INT UNSIGNED NOT NULL COMMENT 'Khoa quản lý bộ môn (FK → khoa)',
  is_active              BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Bộ môn còn sử dụng? BR17: không xóa vật lý, ngừng dùng thì đặt FALSE',
  ngay_tao               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm tạo bản ghi',
  CONSTRAINT pk_bo_mon PRIMARY KEY (bo_mon_id),
  CONSTRAINT uq_bo_mon_ma UNIQUE (ma_bo_mon),
  CONSTRAINT uq_bo_mon_khoa_ten UNIQUE (khoa_id, ten_bo_mon),
  CONSTRAINT fk_bo_mon_khoa_id FOREIGN KEY (khoa_id) REFERENCES khoa (khoa_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_bo_mon_ma CHECK (REGEXP_LIKE(ma_bo_mon, '^[A-Z0-9]{2,10}$', 'c'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Bộ môn: Bộ môn trực thuộc khoa; quản lý học phần và giảng viên.';

-- ---------------------------------------------------------------------------
-- 03. nganh — Ngành đào tạo [Thực thể mạnh]
--     Ngành đào tạo do khoa quản lý (UC03).
-- ---------------------------------------------------------------------------
CREATE TABLE nganh (
  nganh_id               INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_nganh               VARCHAR(10) NOT NULL COMMENT 'Mã ngành theo danh mục của Bộ GD&ĐT',
  ten_nganh              VARCHAR(150) NOT NULL COMMENT 'Tên ngành',
  khoa_id                INT UNSIGNED NOT NULL COMMENT 'Khoa quản lý ngành (FK → khoa)',
  trinh_do               VARCHAR(10) NOT NULL DEFAULT 'DAI_HOC' COMMENT 'Trình độ đào tạo',
  tong_tin_chi_ctdt      SMALLINT UNSIGNED NOT NULL DEFAULT 150 COMMENT 'Tổng số tín chỉ của chương trình đào tạo',
  is_active              BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Ngành còn sử dụng? BR17: không xóa vật lý, ngừng dùng thì đặt FALSE',
  CONSTRAINT pk_nganh PRIMARY KEY (nganh_id),
  CONSTRAINT uq_nganh_ma UNIQUE (ma_nganh),
  CONSTRAINT uq_nganh_ten_trinh_do UNIQUE (ten_nganh, trinh_do),
  CONSTRAINT fk_nganh_khoa_id FOREIGN KEY (khoa_id) REFERENCES khoa (khoa_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_nganh_ma CHECK (ma_nganh REGEXP '^[0-9]{7}$'),
  CONSTRAINT chk_nganh_trinh_do CHECK (trinh_do IN ('DAI_HOC','CAO_DANG')),
  CONSTRAINT chk_nganh_tc CHECK (tong_tin_chi_ctdt BETWEEN 90 AND 200)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Ngành đào tạo: Ngành đào tạo do khoa quản lý (UC03).';

-- ---------------------------------------------------------------------------
-- 04. giang_vien — Giảng viên [Thực thể mạnh]
--     Giảng viên thuộc bộ môn (UC08). Cột quan_ly_id tự tham chiếu tạo cây phân cấp Trưởng khoa → Trưởng bộ môn → Giảng viên.
-- ---------------------------------------------------------------------------
CREATE TABLE giang_vien (
  giang_vien_id          INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_gv                  VARCHAR(10) NOT NULL COMMENT 'Mã giảng viên',
  ho_dem                 VARCHAR(50) NOT NULL COMMENT 'Họ và tên đệm',
  ten                    VARCHAR(30) NOT NULL COMMENT 'Tên',
  gioi_tinh              VARCHAR(3) NOT NULL COMMENT 'Giới tính',
  hoc_vi                 VARCHAR(10) NOT NULL DEFAULT 'ThS' COMMENT 'Học hàm/học vị',
  email                  VARCHAR(100) NOT NULL COMMENT 'Email công vụ',
  dien_thoai             VARCHAR(11) NULL COMMENT 'Số điện thoại di động',
  bo_mon_id              INT UNSIGNED NOT NULL COMMENT 'Bộ môn công tác (FK → bo_mon)',
  quan_ly_id             INT UNSIGNED NULL COMMENT 'Giảng viên quản lý trực tiếp (FK tự tham chiếu → giang_vien); NULL = cấp cao nhất',
  ngay_vao_lam           DATE NOT NULL COMMENT 'Ngày bắt đầu công tác',
  trang_thai             VARCHAR(15) NOT NULL DEFAULT 'DANG_CONG_TAC' COMMENT 'Trạng thái công tác',
  CONSTRAINT pk_giang_vien PRIMARY KEY (giang_vien_id),
  CONSTRAINT uq_gv_ma UNIQUE (ma_gv),
  CONSTRAINT uq_gv_email UNIQUE (email),
  CONSTRAINT fk_giang_vien_bo_mon_id FOREIGN KEY (bo_mon_id) REFERENCES bo_mon (bo_mon_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_giang_vien_quan_ly_id FOREIGN KEY (quan_ly_id) REFERENCES giang_vien (giang_vien_id) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT chk_gv_gioi_tinh CHECK (gioi_tinh IN ('Nam','Nữ')),
  CONSTRAINT chk_gv_hoc_vi CHECK (hoc_vi IN ('CN','ThS','TS','PGS.TS','GS.TS')),
  CONSTRAINT chk_gv_email CHECK (email LIKE '%_@_%._%'),
  CONSTRAINT chk_gv_dt CHECK (dien_thoai IS NULL OR dien_thoai REGEXP '^0[0-9]{9,10}$'),
  CONSTRAINT chk_gv_trang_thai CHECK (trang_thai IN ('DANG_CONG_TAC','NGHI_HUU','THOI_VIEC')),
  INDEX ix_gv_ten (ten, ho_dem)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Giảng viên: Giảng viên thuộc bộ môn (UC08). Cột quan_ly_id tự tham chiếu tạo cây phân cấp Trưởng khoa → Trưởng bộ môn → Giảng viên.';

-- ---------------------------------------------------------------------------
-- 05. lop_hanh_chinh — Lớp hành chính [Thực thể mạnh]
--     Lớp sinh hoạt (lớp khóa) của sinh viên, thuộc một ngành, có cố vấn học tập. nam_nhap_hoc xác định khóa (dùng cho BR03).
-- ---------------------------------------------------------------------------
CREATE TABLE lop_hanh_chinh (
  lop_id                 INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_lop                 VARCHAR(15) NOT NULL COMMENT 'Mã lớp hành chính',
  ten_lop                VARCHAR(100) NOT NULL COMMENT 'Tên lớp',
  nganh_id               INT UNSIGNED NOT NULL COMMENT 'Ngành của lớp (FK → nganh)',
  nam_nhap_hoc           SMALLINT UNSIGNED NOT NULL COMMENT 'Năm nhập học (khóa)',
  co_van_id              INT UNSIGNED NULL COMMENT 'Cố vấn học tập (FK → giang_vien)',
  si_so_toi_da           SMALLINT UNSIGNED NOT NULL DEFAULT 60 COMMENT 'Sĩ số tối đa của lớp',
  CONSTRAINT pk_lop_hanh_chinh PRIMARY KEY (lop_id),
  CONSTRAINT uq_lop_ma UNIQUE (ma_lop),
  CONSTRAINT fk_lop_hanh_chinh_nganh_id FOREIGN KEY (nganh_id) REFERENCES nganh (nganh_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_lop_hanh_chinh_co_van_id FOREIGN KEY (co_van_id) REFERENCES giang_vien (giang_vien_id) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT chk_lop_nam CHECK (nam_nhap_hoc BETWEEN 2000 AND 2100),
  CONSTRAINT chk_lop_si_so CHECK (si_so_toi_da BETWEEN 10 AND 200)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Lớp hành chính: Lớp sinh hoạt (lớp khóa) của sinh viên, thuộc một ngành, có cố vấn học tập. nam_nhap_hoc xác định khóa (dùng cho BR03).';

-- ---------------------------------------------------------------------------
-- 06. sinh_vien — Sinh viên [Thực thể mạnh]
--     Thông tin định danh và học vụ của sinh viên (UC08). Ngành/khoa/khóa suy ra qua lớp hành chính (không lưu lặp để đạt 3NF). trang_thai DANG_HOC ≙ ACTIVE trong đặc tả (BR04).
-- ---------------------------------------------------------------------------
CREATE TABLE sinh_vien (
  sinh_vien_id           INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_sv                  CHAR(10) NOT NULL COMMENT 'Mã sinh viên',
  ho_dem                 VARCHAR(50) NOT NULL COMMENT 'Họ và tên đệm',
  ten                    VARCHAR(30) NOT NULL COMMENT 'Tên',
  ngay_sinh              DATE NOT NULL COMMENT 'Ngày sinh',
  gioi_tinh              VARCHAR(3) NOT NULL COMMENT 'Giới tính',
  email                  VARCHAR(100) NOT NULL COMMENT 'Email sinh viên do trường cấp',
  dien_thoai             VARCHAR(11) NULL COMMENT 'Số điện thoại',
  lop_id                 INT UNSIGNED NOT NULL COMMENT 'Lớp hành chính (FK → lop_hanh_chinh)',
  trang_thai             VARCHAR(15) NOT NULL DEFAULT 'DANG_HOC' COMMENT 'Tình trạng học tập (DANG_HOC ≙ ACTIVE)',
  ngay_tao               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm tạo bản ghi',
  CONSTRAINT pk_sinh_vien PRIMARY KEY (sinh_vien_id),
  CONSTRAINT uq_sv_ma UNIQUE (ma_sv),
  CONSTRAINT uq_sv_email UNIQUE (email),
  CONSTRAINT fk_sinh_vien_lop_id FOREIGN KEY (lop_id) REFERENCES lop_hanh_chinh (lop_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_sv_ma CHECK (ma_sv REGEXP '^[0-9]{10}$'),
  CONSTRAINT chk_sv_gioi_tinh CHECK (gioi_tinh IN ('Nam','Nữ')),
  CONSTRAINT chk_sv_ngay_sinh CHECK (ngay_sinh BETWEEN '1950-01-01' AND '2015-12-31'),
  CONSTRAINT chk_sv_email CHECK (email LIKE '%_@_%._%'),
  CONSTRAINT chk_sv_dt CHECK (dien_thoai IS NULL OR dien_thoai REGEXP '^0[0-9]{9,10}$'),
  CONSTRAINT chk_sv_trang_thai CHECK (trang_thai IN ('DANG_HOC','BAO_LUU','THOI_HOC','DA_TOT_NGHIEP')),
  INDEX ix_sv_ten (ten, ho_dem)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Sinh viên: Thông tin định danh và học vụ của sinh viên (UC08). Ngành/khoa/khóa suy ra qua lớp hành chính (không lưu lặp để đạt 3NF). trang_thai DANG_HOC ≙ ACTIVE trong đặc tả (BR04).';

-- ---------------------------------------------------------------------------
-- 07. ho_so_sinh_vien — Hồ sơ sinh viên [Thực thể phụ thuộc tồn tại (1–1)]
--     Thông tin nhân thân mở rộng (UC08) — quan hệ 1–1 với sinh_vien (khóa chính đồng thời là khóa ngoại).
-- ---------------------------------------------------------------------------
CREATE TABLE ho_so_sinh_vien (
  sinh_vien_id           INT UNSIGNED NOT NULL COMMENT 'Khóa chính, đồng thời FK → sinh_vien (quan hệ 1–1)',
  so_cccd                CHAR(12) NOT NULL COMMENT 'Số căn cước công dân',
  ngay_cap_cccd          DATE NULL COMMENT 'Ngày cấp CCCD',
  noi_sinh               VARCHAR(100) NULL COMMENT 'Nơi sinh (tỉnh/thành)',
  que_quan               VARCHAR(100) NULL COMMENT 'Quê quán',
  dia_chi_thuong_tru     VARCHAR(255) NULL COMMENT 'Địa chỉ thường trú',
  dan_toc                VARCHAR(30) NOT NULL DEFAULT 'Kinh' COMMENT 'Dân tộc',
  ton_giao               VARCHAR(30) NOT NULL DEFAULT 'Không' COMMENT 'Tôn giáo',
  ho_ten_phu_huynh       VARCHAR(100) NULL COMMENT 'Họ tên phụ huynh/người giám hộ',
  dien_thoai_phu_huynh   VARCHAR(11) NULL COMMENT 'SĐT phụ huynh',
  ngay_cap_nhat          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'Thời điểm cập nhật gần nhất (tự cập nhật)',
  CONSTRAINT pk_ho_so_sinh_vien PRIMARY KEY (sinh_vien_id),
  CONSTRAINT uq_hoso_cccd UNIQUE (so_cccd),
  CONSTRAINT fk_ho_so_sinh_vien_sinh_vien_id FOREIGN KEY (sinh_vien_id) REFERENCES sinh_vien (sinh_vien_id) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT chk_hoso_cccd CHECK (so_cccd REGEXP '^[0-9]{12}$'),
  CONSTRAINT chk_hoso_dt_ph CHECK (dien_thoai_phu_huynh IS NULL OR dien_thoai_phu_huynh REGEXP '^0[0-9]{9,10}$')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Hồ sơ sinh viên: Thông tin nhân thân mở rộng (UC08) — quan hệ 1–1 với sinh_vien (khóa chính đồng thời là khóa ngoại).';

-- ---------------------------------------------------------------------------
-- 08. tai_khoan — Tài khoản [Thực thể mạnh]
--     Tài khoản đăng nhập hệ thống (UC01, UC02); 1–1 tùy chọn với sinh_vien hoặc giang_vien tùy vai trò.
-- ---------------------------------------------------------------------------
CREATE TABLE tai_khoan (
  tai_khoan_id           INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ten_dang_nhap          VARCHAR(50) NOT NULL COMMENT 'Tên đăng nhập',
  mat_khau_hash          CHAR(60) NOT NULL COMMENT 'Mật khẩu đã băm bcrypt (không lưu mật khẩu gốc)',
  vai_tro                VARCHAR(15) NOT NULL COMMENT 'Vai trò: QUAN_TRI (A01), PHONG_DAO_TAO (A02), GIANG_VIEN (A03), SINH_VIEN (A04)',
  ten_hien_thi           VARCHAR(100) NULL COMMENT 'Họ tên cán bộ — chỉ dùng cho QUAN_TRI/PHONG_DAO_TAO (SV, GV lấy tên từ bảng gốc)',
  sinh_vien_id           INT UNSIGNED NULL COMMENT 'Sinh viên sở hữu (FK → sinh_vien, UNIQUE ⇒ 1–1)',
  giang_vien_id          INT UNSIGNED NULL COMMENT 'Giảng viên sở hữu (FK → giang_vien, UNIQUE ⇒ 1–1)',
  trang_thai             VARCHAR(10) NOT NULL DEFAULT 'HOAT_DONG' COMMENT 'Trạng thái tài khoản',
  lan_dang_nhap_cuoi     DATETIME NULL COMMENT 'Lần đăng nhập gần nhất',
  ngay_tao               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm tạo tài khoản',
  CONSTRAINT pk_tai_khoan PRIMARY KEY (tai_khoan_id),
  CONSTRAINT uq_tk_ten UNIQUE (ten_dang_nhap),
  CONSTRAINT uq_tk_sv UNIQUE (sinh_vien_id),
  CONSTRAINT uq_tk_gv UNIQUE (giang_vien_id),
  CONSTRAINT fk_tai_khoan_sinh_vien_id FOREIGN KEY (sinh_vien_id) REFERENCES sinh_vien (sinh_vien_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_tai_khoan_giang_vien_id FOREIGN KEY (giang_vien_id) REFERENCES giang_vien (giang_vien_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT chk_tk_vai_tro CHECK (vai_tro IN ('QUAN_TRI','PHONG_DAO_TAO','GIANG_VIEN','SINH_VIEN')),
  CONSTRAINT chk_tk_chu_so_huu CHECK ((vai_tro = 'SINH_VIEN'  AND sinh_vien_id IS NOT NULL AND giang_vien_id IS NULL) OR (vai_tro = 'GIANG_VIEN' AND giang_vien_id IS NOT NULL AND sinh_vien_id IS NULL) OR (vai_tro IN ('QUAN_TRI','PHONG_DAO_TAO') AND sinh_vien_id IS NULL AND giang_vien_id IS NULL)),
  CONSTRAINT chk_tk_ten_hien_thi CHECK ((vai_tro IN ('QUAN_TRI','PHONG_DAO_TAO')) = (ten_hien_thi IS NOT NULL)),
  CONSTRAINT chk_tk_trang_thai CHECK (trang_thai IN ('HOAT_DONG','KHOA')),
  CONSTRAINT chk_tk_hash CHECK (CHAR_LENGTH(mat_khau_hash) = 60)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Tài khoản: Tài khoản đăng nhập hệ thống (UC01, UC02); 1–1 tùy chọn với sinh_vien hoặc giang_vien tùy vai trò.';

-- ---------------------------------------------------------------------------
-- 09. hoc_phan — Học phần [Thực thể mạnh]
--     Danh mục học phần (môn học) do bộ môn phụ trách (UC04).
-- ---------------------------------------------------------------------------
CREATE TABLE hoc_phan (
  hoc_phan_id            INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_hp                  VARCHAR(10) NOT NULL COMMENT 'Mã học phần',
  ten_hp                 VARCHAR(150) NOT NULL COMMENT 'Tên học phần',
  so_tin_chi             TINYINT UNSIGNED NOT NULL COMMENT 'Số tín chỉ',
  so_tiet_lt             SMALLINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Số tiết lý thuyết',
  so_tiet_th             SMALLINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Số tiết thực hành',
  ty_le_qua_trinh        DECIMAL(3,2) NOT NULL DEFAULT 0.40 COMMENT 'Trọng số điểm quá trình (phần còn lại là điểm thi)',
  bo_mon_id              INT UNSIGNED NOT NULL COMMENT 'Bộ môn phụ trách (FK → bo_mon)',
  mo_ta                  TEXT NULL COMMENT 'Mô tả tóm tắt học phần',
  is_active              BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Học phần còn sử dụng? BR17: không xóa vật lý, ngừng dùng thì đặt FALSE',
  CONSTRAINT pk_hoc_phan PRIMARY KEY (hoc_phan_id),
  CONSTRAINT uq_hp_ma UNIQUE (ma_hp),
  CONSTRAINT fk_hoc_phan_bo_mon_id FOREIGN KEY (bo_mon_id) REFERENCES bo_mon (bo_mon_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_hp_ma CHECK (REGEXP_LIKE(ma_hp, '^[A-Z]{2,4}[0-9]{4}$', 'c')),
  CONSTRAINT chk_hp_tc CHECK (so_tin_chi BETWEEN 1 AND 10),
  CONSTRAINT chk_hp_tiet CHECK (so_tiet_lt + so_tiet_th > 0),
  CONSTRAINT chk_hp_ty_le CHECK (ty_le_qua_trinh BETWEEN 0 AND 1),
  INDEX ix_hp_ten (ten_hp)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Học phần: Danh mục học phần (môn học) do bộ môn phụ trách (UC04).';

-- ---------------------------------------------------------------------------
-- 10. hoc_phan_dieu_kien — Học phần điều kiện [Bảng liên kết N–N (tự tham chiếu)]
--     Quan hệ N–N tự tham chiếu trên hoc_phan (UC05, BR06): học phần A cần học phần B là tiên quyết / học trước / song hành. Chống chu trình bằng thủ tục/trigger (phần DBA).
-- ---------------------------------------------------------------------------
CREATE TABLE hoc_phan_dieu_kien (
  hoc_phan_id            INT UNSIGNED NOT NULL COMMENT 'Học phần cần điều kiện (FK → hoc_phan)',
  hoc_phan_dk_id         INT UNSIGNED NOT NULL COMMENT 'Học phần điều kiện (FK → hoc_phan)',
  loai_dieu_kien         VARCHAR(10) NOT NULL DEFAULT 'TIEN_QUYET' COMMENT 'TIEN_QUYET: phải đạt; HOC_TRUOC: phải đã học; SONG_HANH: học trước hoặc cùng kỳ',
  CONSTRAINT pk_hoc_phan_dieu_kien PRIMARY KEY (hoc_phan_id, hoc_phan_dk_id),
  CONSTRAINT fk_hoc_phan_dieu_kien_hoc_phan_id FOREIGN KEY (hoc_phan_id) REFERENCES hoc_phan (hoc_phan_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_hoc_phan_dieu_kien_hoc_phan_dk_id FOREIGN KEY (hoc_phan_dk_id) REFERENCES hoc_phan (hoc_phan_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT chk_hpdk_khac_nhau CHECK (hoc_phan_id <> hoc_phan_dk_id),
  CONSTRAINT chk_hpdk_loai CHECK (loai_dieu_kien IN ('TIEN_QUYET','HOC_TRUOC','SONG_HANH')),
  INDEX ix_hpdk_dk (hoc_phan_dk_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Học phần điều kiện: Quan hệ N–N tự tham chiếu trên hoc_phan (UC05, BR06): học phần A cần học phần B là tiên quyết / học trước / song hành. Chống chu trình bằng thủ tục/trigger (phần DBA).';

-- ---------------------------------------------------------------------------
-- 11. hoc_ky — Học kỳ [Thực thể mạnh]
--     Học kỳ (UC06, UC20). Năm học được gộp vào đây (cột nam_hoc). Giữ hạn hủy (BR11), giới hạn tín chỉ (BR10) và trạng thái chốt học kỳ.
-- ---------------------------------------------------------------------------
CREATE TABLE hoc_ky (
  hoc_ky_id              INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_hoc_ky              CHAR(5) NOT NULL COMMENT 'Mã học kỳ = năm bắt đầu + số thứ tự (khóa dự tuyển)',
  nam_hoc                CHAR(9) NOT NULL COMMENT 'Năm học dạng YYYY-YYYY',
  so_thu_tu              TINYINT UNSIGNED NOT NULL COMMENT 'Số thứ tự học kỳ trong năm (1, 2; 3 = hè)',
  ngay_bat_dau           DATE NOT NULL COMMENT 'Ngày bắt đầu học',
  ngay_ket_thuc          DATE NOT NULL COMMENT 'Ngày kết thúc học kỳ',
  han_huy_dang_ky        DATETIME NOT NULL COMMENT 'Hạn cuối được hủy đăng ký (BR11)',
  tin_chi_toi_thieu      TINYINT UNSIGNED NOT NULL DEFAULT 10 COMMENT 'Số tín chỉ tối thiểu phải đăng ký',
  tin_chi_toi_da         TINYINT UNSIGNED NOT NULL DEFAULT 25 COMMENT 'Số tín chỉ tối đa được đăng ký (BR10)',
  trang_thai             VARCHAR(12) NOT NULL DEFAULT 'CHUAN_BI' COMMENT 'Trạng thái: CHUAN_BI → MO_DANG_KY → DANG_HOC → DA_CHOT (UC20)',
  CONSTRAINT pk_hoc_ky PRIMARY KEY (hoc_ky_id),
  CONSTRAINT uq_hoc_ky_ma UNIQUE (ma_hoc_ky),
  CONSTRAINT uq_hoc_ky_nam_stt UNIQUE (nam_hoc, so_thu_tu),
  CONSTRAINT chk_hk_nam_hoc CHECK (REGEXP_LIKE(nam_hoc, '^[0-9]{4}-[0-9]{4}$') AND CAST(RIGHT(nam_hoc,4) AS UNSIGNED) = CAST(LEFT(nam_hoc,4) AS UNSIGNED) + 1),
  CONSTRAINT chk_hk_stt CHECK (so_thu_tu IN (1,2,3)),
  CONSTRAINT chk_hk_ma CHECK (ma_hoc_ky = CONCAT(LEFT(nam_hoc,4), so_thu_tu)),
  CONSTRAINT chk_hk_ngay CHECK (ngay_ket_thuc > ngay_bat_dau),
  CONSTRAINT chk_hk_han_huy CHECK (han_huy_dang_ky < ngay_ket_thuc),
  CONSTRAINT chk_hk_tin_chi CHECK (tin_chi_toi_thieu <= tin_chi_toi_da AND tin_chi_toi_da <= 40),
  CONSTRAINT chk_hk_trang_thai CHECK (trang_thai IN ('CHUAN_BI','MO_DANG_KY','DANG_HOC','DA_CHOT'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Học kỳ: Học kỳ (UC06, UC20). Năm học được gộp vào đây (cột nam_hoc). Giữ hạn hủy (BR11), giới hạn tín chỉ (BR10) và trạng thái chốt học kỳ.';

-- ---------------------------------------------------------------------------
-- 12. phong_hoc — Phòng học [Thực thể mạnh]
--     Phòng học/phòng máy dùng xếp lịch (UC07).
-- ---------------------------------------------------------------------------
CREATE TABLE phong_hoc (
  phong_id               INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_phong               VARCHAR(10) NOT NULL COMMENT 'Mã phòng',
  toa_nha                VARCHAR(10) NOT NULL COMMENT 'Tòa nhà',
  tang                   TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Tầng',
  suc_chua               SMALLINT UNSIGNED NOT NULL COMMENT 'Sức chứa (chỗ ngồi)',
  loai_phong             VARCHAR(10) NOT NULL DEFAULT 'LY_THUYET' COMMENT 'Loại phòng',
  is_active              BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Phòng học còn sử dụng? BR17: không xóa vật lý, ngừng dùng thì đặt FALSE',
  CONSTRAINT pk_phong_hoc PRIMARY KEY (phong_id),
  CONSTRAINT uq_phong_ma UNIQUE (ma_phong),
  CONSTRAINT chk_phong_suc_chua CHECK (suc_chua BETWEEN 10 AND 500),
  CONSTRAINT chk_phong_tang CHECK (tang BETWEEN 1 AND 30),
  CONSTRAINT chk_phong_loai CHECK (loai_phong IN ('LY_THUYET','THUC_HANH','HOI_TRUONG'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Phòng học: Phòng học/phòng máy dùng xếp lịch (UC07).';

-- ---------------------------------------------------------------------------
-- 13. lop_hoc_phan — Lớp học phần [Thực thể mạnh]
--     Nhóm lớp của học phần mở trong học kỳ (UC09). si_so_hien_tai là bộ đếm cập nhật cùng giao dịch đăng ký/hủy với SELECT ... FOR UPDATE (BR08, BR11); diem_cong_bo_luc khóa điểm của lớp (UC17, BR14).
-- ---------------------------------------------------------------------------
CREATE TABLE lop_hoc_phan (
  lop_hp_id              INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  ma_lop_hp              VARCHAR(20) NOT NULL COMMENT 'Mã lớp học phần = mã HP + mã HK + nhóm',
  hoc_phan_id            INT UNSIGNED NOT NULL COMMENT 'Học phần (FK → hoc_phan)',
  hoc_ky_id              INT UNSIGNED NOT NULL COMMENT 'Học kỳ mở lớp (FK → hoc_ky)',
  nhom                   TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Số thứ tự nhóm lớp của học phần trong kỳ (BR02)',
  giang_vien_id          INT UNSIGNED NULL COMMENT 'Giảng viên phụ trách (FK → giang_vien); NULL = chưa phân công',
  si_so_toi_da           SMALLINT UNSIGNED NOT NULL DEFAULT 60 COMMENT 'Sức chứa tối đa của lớp (BR08)',
  si_so_toi_thieu        SMALLINT UNSIGNED NOT NULL DEFAULT 15 COMMENT 'Sĩ số tối thiểu để duy trì lớp',
  si_so_hien_tai         SMALLINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Số lượt đăng ký còn hiệu lực — tăng/giảm trong cùng giao dịch đăng ký/hủy (BR08, BR11)',
  trang_thai             VARCHAR(12) NOT NULL DEFAULT 'MO_DANG_KY' COMMENT 'Trạng thái lớp',
  diem_cong_bo_luc       DATETIME NULL COMMENT 'Thời điểm giảng viên công bố điểm; khác NULL ⇒ điểm của lớp bị khóa (BR14)',
  ngay_tao               DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm tạo lớp',
  CONSTRAINT pk_lop_hoc_phan PRIMARY KEY (lop_hp_id),
  CONSTRAINT uq_lhp_ma UNIQUE (ma_lop_hp),
  CONSTRAINT uq_lhp_hp_hk_nhom UNIQUE (hoc_phan_id, hoc_ky_id, nhom),
  CONSTRAINT fk_lop_hoc_phan_hoc_phan_id FOREIGN KEY (hoc_phan_id) REFERENCES hoc_phan (hoc_phan_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_lop_hoc_phan_hoc_ky_id FOREIGN KEY (hoc_ky_id) REFERENCES hoc_ky (hoc_ky_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_lop_hoc_phan_giang_vien_id FOREIGN KEY (giang_vien_id) REFERENCES giang_vien (giang_vien_id) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT chk_lhp_nhom CHECK (nhom BETWEEN 1 AND 99),
  CONSTRAINT chk_lhp_si_so CHECK (si_so_toi_thieu > 0 AND si_so_toi_thieu <= si_so_toi_da AND si_so_toi_da <= 300),
  CONSTRAINT chk_lhp_suc_chua CHECK (si_so_hien_tai <= si_so_toi_da),
  CONSTRAINT chk_lhp_trang_thai CHECK (trang_thai IN ('MO_DANG_KY','DA_KHOA_DK','DANG_HOC','KET_THUC','HUY')),
  INDEX ix_lhp_hoc_ky (hoc_ky_id, trang_thai),
  INDEX ix_lhp_gv (giang_vien_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Lớp học phần: Nhóm lớp của học phần mở trong học kỳ (UC09). si_so_hien_tai là bộ đếm cập nhật cùng giao dịch đăng ký/hủy với SELECT ... FOR UPDATE (BR08, BR11); diem_cong_bo_luc khóa điểm của lớp (UC17, BR14).';

-- ---------------------------------------------------------------------------
-- 14. lich_hoc — Lịch học (buổi học) [Thực thể yếu]
--     THỰC THỂ YẾU: buổi học trong tuần của lớp học phần, định danh bởi (lop_hp_id, buoi_so); bị xóa theo lớp học phần. Dùng kiểm tra trùng lịch (BR09, BR12).
-- ---------------------------------------------------------------------------
CREATE TABLE lich_hoc (
  lop_hp_id              INT UNSIGNED NOT NULL COMMENT 'Lớp học phần sở hữu (FK định danh → lop_hoc_phan)',
  buoi_so                TINYINT UNSIGNED NOT NULL COMMENT 'Khóa bộ phận: số thứ tự buổi trong tuần của lớp',
  thu                    TINYINT UNSIGNED NOT NULL COMMENT 'Thứ trong tuần (2 = Thứ Hai … 8 = Chủ nhật)',
  tiet_bat_dau           TINYINT UNSIGNED NOT NULL COMMENT 'Tiết bắt đầu (1–15)',
  so_tiet                TINYINT UNSIGNED NOT NULL COMMENT 'Số tiết liên tiếp',
  phong_id               INT UNSIGNED NOT NULL COMMENT 'Phòng học (FK → phong_hoc)',
  tuan_bat_dau           TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Tuần học bắt đầu (tính từ ngày bắt đầu học kỳ)',
  tuan_ket_thuc          TINYINT UNSIGNED NOT NULL DEFAULT 15 COMMENT 'Tuần học kết thúc',
  CONSTRAINT pk_lich_hoc PRIMARY KEY (lop_hp_id, buoi_so),
  CONSTRAINT uq_lich_lop_thu_tiet UNIQUE (lop_hp_id, thu, tiet_bat_dau),
  CONSTRAINT fk_lich_hoc_lop_hp_id FOREIGN KEY (lop_hp_id) REFERENCES lop_hoc_phan (lop_hp_id) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_lich_hoc_phong_id FOREIGN KEY (phong_id) REFERENCES phong_hoc (phong_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_lich_buoi CHECK (buoi_so BETWEEN 1 AND 7),
  CONSTRAINT chk_lich_thu CHECK (thu BETWEEN 2 AND 8),
  CONSTRAINT chk_lich_tiet CHECK (tiet_bat_dau BETWEEN 1 AND 15 AND so_tiet BETWEEN 1 AND 6 AND tiet_bat_dau + so_tiet - 1 <= 15),
  CONSTRAINT chk_lich_tuan CHECK (tuan_bat_dau BETWEEN 1 AND 25 AND tuan_ket_thuc BETWEEN tuan_bat_dau AND 25),
  INDEX ix_lich_phong (phong_id, thu, tiet_bat_dau)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Lịch học (buổi học): THỰC THỂ YẾU: buổi học trong tuần của lớp học phần, định danh bởi (lop_hp_id, buoi_so); bị xóa theo lớp học phần. Dùng kiểm tra trùng lịch (BR09, BR12).';

-- ---------------------------------------------------------------------------
-- 15. dot_dang_ky — Đợt đăng ký [Thực thể mạnh]
--     Khoảng thời gian mở đăng ký của học kỳ (UC06), riêng cho từng khóa sinh viên (BR03); khoa_ap_dung NULL = áp dụng mọi khóa.
-- ---------------------------------------------------------------------------
CREATE TABLE dot_dang_ky (
  dot_id                 INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  hoc_ky_id              INT UNSIGNED NOT NULL COMMENT 'Học kỳ được đăng ký (FK → hoc_ky)',
  ten_dot                VARCHAR(100) NOT NULL COMMENT 'Tên đợt',
  khoa_ap_dung           SMALLINT UNSIGNED NULL COMMENT 'Khóa sinh viên được đăng ký (năm nhập học); NULL = mọi khóa',
  bat_dau                DATETIME NOT NULL COMMENT 'Thời điểm mở cổng',
  ket_thuc               DATETIME NOT NULL COMMENT 'Thời điểm đóng cổng',
  CONSTRAINT pk_dot_dang_ky PRIMARY KEY (dot_id),
  CONSTRAINT uq_dot_hk_ten UNIQUE (hoc_ky_id, ten_dot),
  CONSTRAINT fk_dot_dang_ky_hoc_ky_id FOREIGN KEY (hoc_ky_id) REFERENCES hoc_ky (hoc_ky_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_dot_thoi_gian CHECK (ket_thuc > bat_dau),
  CONSTRAINT chk_dot_khoa CHECK (khoa_ap_dung IS NULL OR khoa_ap_dung BETWEEN 2000 AND 2100),
  INDEX ix_dot_hk_khoa (hoc_ky_id, khoa_ap_dung)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Đợt đăng ký: Khoảng thời gian mở đăng ký của học kỳ (UC06), riêng cho từng khóa sinh viên (BR03); khoa_ap_dung NULL = áp dụng mọi khóa.';

-- ---------------------------------------------------------------------------
-- 16. dang_ky — Đăng ký (lượt đăng ký) [Bảng liên kết N–N (có thuộc tính)]
--     Bảng liên kết N–N giữa sinh_vien và lop_hoc_phan (UC12, UC13); mỗi dòng là một lượt đăng ký. Không xóa vật lý — hủy thì đổi trạng thái (BR17).
-- ---------------------------------------------------------------------------
CREATE TABLE dang_ky (
  dang_ky_id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  sinh_vien_id           INT UNSIGNED NOT NULL COMMENT 'Sinh viên đăng ký (FK → sinh_vien)',
  lop_hp_id              INT UNSIGNED NOT NULL COMMENT 'Lớp học phần được đăng ký (FK → lop_hoc_phan)',
  dot_id                 INT UNSIGNED NOT NULL COMMENT 'Đợt đăng ký ghi nhận lượt này (FK → dot_dang_ky)',
  thoi_gian_dang_ky      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm đăng ký',
  trang_thai             VARCHAR(10) NOT NULL DEFAULT 'DA_DANG_KY' COMMENT 'DA_DANG_KY (= REGISTERED trong đặc tả) hoặc DA_HUY',
  thoi_gian_huy          DATETIME NULL COMMENT 'Thời điểm hủy (chỉ khi trạng thái DA_HUY)',
  ly_do_huy              VARCHAR(255) NULL COMMENT 'Lý do hủy',
  idempotency_key        CHAR(36) NULL COMMENT 'Khóa chống gửi lặp (UUID) do client sinh cho mỗi yêu cầu đăng ký (BR16); NULL với dữ liệu chuyển đổi',
  CONSTRAINT pk_dang_ky PRIMARY KEY (dang_ky_id),
  CONSTRAINT uq_dk_sv_lhp UNIQUE (sinh_vien_id, lop_hp_id),
  CONSTRAINT uq_dk_idempotency UNIQUE (idempotency_key),
  CONSTRAINT fk_dang_ky_sinh_vien_id FOREIGN KEY (sinh_vien_id) REFERENCES sinh_vien (sinh_vien_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_dang_ky_lop_hp_id FOREIGN KEY (lop_hp_id) REFERENCES lop_hoc_phan (lop_hp_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_dang_ky_dot_id FOREIGN KEY (dot_id) REFERENCES dot_dang_ky (dot_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_dk_trang_thai CHECK (trang_thai IN ('DA_DANG_KY','DA_HUY')),
  CONSTRAINT chk_dk_huy CHECK ((trang_thai = 'DA_HUY' AND thoi_gian_huy IS NOT NULL) OR (trang_thai <> 'DA_HUY' AND thoi_gian_huy IS NULL AND ly_do_huy IS NULL)),
  CONSTRAINT chk_dk_thoi_gian_huy CHECK (thoi_gian_huy IS NULL OR thoi_gian_huy >= thoi_gian_dang_ky),
  CONSTRAINT chk_dk_idem CHECK (idempotency_key IS NULL OR REGEXP_LIKE(idempotency_key, '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', 'c')),
  INDEX ix_dk_lhp_tt (lop_hp_id, trang_thai),
  INDEX ix_dk_dot (dot_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Đăng ký (lượt đăng ký): Bảng liên kết N–N giữa sinh_vien và lop_hoc_phan (UC12, UC13); mỗi dòng là một lượt đăng ký. Không xóa vật lý — hủy thì đổi trạng thái (BR17).';

-- ---------------------------------------------------------------------------
-- 17. ket_qua_hoc_tap — Kết quả học tập [Thực thể phụ thuộc tồn tại (1–1)]
--     Điểm của một lượt đăng ký (UC16) — quan hệ 1–1 với dang_ky. Điểm tổng kết/điểm chữ/GPA KHÔNG lưu (suy ra) để tránh phụ thuộc bắc cầu. Trạng thái công bố nằm ở lop_hoc_phan.
-- ---------------------------------------------------------------------------
CREATE TABLE ket_qua_hoc_tap (
  dang_ky_id             BIGINT UNSIGNED NOT NULL COMMENT 'Khóa chính, đồng thời FK → dang_ky (quan hệ 1–1)',
  diem_qua_trinh         DECIMAL(4,2) NULL COMMENT 'Điểm quá trình thang 10 (BR13)',
  diem_thi               DECIMAL(4,2) NULL COMMENT 'Điểm thi kết thúc học phần thang 10 (BR13)',
  lan_thi                TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Lần thi (1 = chính thức, 2 = thi lại)',
  nguoi_nhap_id          INT UNSIGNED NULL COMMENT 'Tài khoản nhập/sửa điểm gần nhất (FK → tai_khoan)',
  ngay_nhap_diem         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm nhập/sửa điểm gần nhất',
  ghi_chu                VARCHAR(255) NULL COMMENT 'Ghi chú (vắng thi, phúc khảo…)',
  CONSTRAINT pk_ket_qua_hoc_tap PRIMARY KEY (dang_ky_id),
  CONSTRAINT fk_ket_qua_hoc_tap_dang_ky_id FOREIGN KEY (dang_ky_id) REFERENCES dang_ky (dang_ky_id) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_ket_qua_hoc_tap_nguoi_nhap_id FOREIGN KEY (nguoi_nhap_id) REFERENCES tai_khoan (tai_khoan_id) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT chk_kq_diem_qt CHECK (diem_qua_trinh IS NULL OR diem_qua_trinh BETWEEN 0 AND 10),
  CONSTRAINT chk_kq_diem_thi CHECK (diem_thi IS NULL OR diem_thi BETWEEN 0 AND 10),
  CONSTRAINT chk_kq_lan_thi CHECK (lan_thi IN (1,2))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Kết quả học tập: Điểm của một lượt đăng ký (UC16) — quan hệ 1–1 với dang_ky. Điểm tổng kết/điểm chữ/GPA KHÔNG lưu (suy ra) để tránh phụ thuộc bắc cầu. Trạng thái công bố nằm ở lop_hoc_phan.';

-- ---------------------------------------------------------------------------
-- 18. chuong_trinh_dao_tao — Chương trình đào tạo [Bảng liên kết N–N (có thuộc tính)]
--     Bảng liên kết N–N giữa nganh và hoc_phan (UC03, BR05): học phần thuộc CTĐT của ngành nào, học kỳ gợi ý, bắt buộc/tự chọn.
-- ---------------------------------------------------------------------------
CREATE TABLE chuong_trinh_dao_tao (
  nganh_id               INT UNSIGNED NOT NULL COMMENT 'Ngành (FK → nganh)',
  hoc_phan_id            INT UNSIGNED NOT NULL COMMENT 'Học phần (FK → hoc_phan)',
  hoc_ky_goi_y           TINYINT UNSIGNED NOT NULL COMMENT 'Học kỳ gợi ý trong lộ trình (1–10)',
  loai_hp                VARCHAR(10) NOT NULL DEFAULT 'BAT_BUOC' COMMENT 'Bắt buộc hay tự chọn',
  khoi_kien_thuc         VARCHAR(15) NOT NULL COMMENT 'Khối kiến thức',
  CONSTRAINT pk_chuong_trinh_dao_tao PRIMARY KEY (nganh_id, hoc_phan_id),
  CONSTRAINT fk_chuong_trinh_dao_tao_nganh_id FOREIGN KEY (nganh_id) REFERENCES nganh (nganh_id) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_chuong_trinh_dao_tao_hoc_phan_id FOREIGN KEY (hoc_phan_id) REFERENCES hoc_phan (hoc_phan_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_ctdt_hk CHECK (hoc_ky_goi_y BETWEEN 1 AND 10),
  CONSTRAINT chk_ctdt_loai CHECK (loai_hp IN ('BAT_BUOC','TU_CHON')),
  CONSTRAINT chk_ctdt_khoi CHECK (khoi_kien_thuc IN ('DAI_CUONG','CO_SO_NGANH','CHUYEN_NGANH','TOT_NGHIEP')),
  INDEX ix_ctdt_hp (hoc_phan_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Chương trình đào tạo: Bảng liên kết N–N giữa nganh và hoc_phan (UC03, BR05): học phần thuộc CTĐT của ngành nào, học kỳ gợi ý, bắt buộc/tự chọn.';

-- ---------------------------------------------------------------------------
-- 19. student_holds — Khóa đăng ký sinh viên [Thực thể mạnh]
--     Lệnh khóa đăng ký của sinh viên (UC10, BR04) — tên bảng theo đặc tả. Lệnh đang hiệu lực: thoi_gian_go IS NULL và (ket_thuc IS NULL hoặc ket_thuc > NOW()). Không xóa, gỡ khóa thì ghi người/thời điểm gỡ.
-- ---------------------------------------------------------------------------
CREATE TABLE student_holds (
  hold_id                INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  sinh_vien_id           INT UNSIGNED NOT NULL COMMENT 'Sinh viên bị khóa (FK → sinh_vien)',
  loai_khoa              VARCHAR(12) NOT NULL COMMENT 'Phân loại: HOC_PHI, HOC_VU, KY_LUAT, HANH_CHINH',
  ly_do                  VARCHAR(255) NOT NULL COMMENT 'Diễn giải lý do khóa',
  bat_dau                DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Thời điểm bắt đầu khóa',
  ket_thuc               DATETIME NULL COMMENT 'Thời điểm tự hết hiệu lực; NULL = đến khi được gỡ',
  nguoi_tao_id           INT UNSIGNED NOT NULL COMMENT 'Cán bộ tạo lệnh khóa (FK → tai_khoan)',
  thoi_gian_go           DATETIME NULL COMMENT 'Thời điểm gỡ khóa; NULL = chưa gỡ',
  nguoi_go_id            INT UNSIGNED NULL COMMENT 'Cán bộ gỡ khóa (FK → tai_khoan)',
  CONSTRAINT pk_student_holds PRIMARY KEY (hold_id),
  CONSTRAINT fk_student_holds_sinh_vien_id FOREIGN KEY (sinh_vien_id) REFERENCES sinh_vien (sinh_vien_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_student_holds_nguoi_tao_id FOREIGN KEY (nguoi_tao_id) REFERENCES tai_khoan (tai_khoan_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_student_holds_nguoi_go_id FOREIGN KEY (nguoi_go_id) REFERENCES tai_khoan (tai_khoan_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT chk_hold_loai CHECK (loai_khoa IN ('HOC_PHI','HOC_VU','KY_LUAT','HANH_CHINH')),
  CONSTRAINT chk_hold_ket_thuc CHECK (ket_thuc IS NULL OR ket_thuc > bat_dau),
  CONSTRAINT chk_hold_go CHECK ((thoi_gian_go IS NULL) = (nguoi_go_id IS NULL) AND (thoi_gian_go IS NULL OR thoi_gian_go >= bat_dau)),
  INDEX ix_hold_sv (sinh_vien_id, thoi_gian_go)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Khóa đăng ký sinh viên: Lệnh khóa đăng ký của sinh viên (UC10, BR04) — tên bảng theo đặc tả. Lệnh đang hiệu lực: thoi_gian_go IS NULL và (ket_thuc IS NULL hoặc ket_thuc > NOW()). Không xóa, gỡ khóa thì ghi người/thời điểm gỡ.';

-- ---------------------------------------------------------------------------
-- 20. audit_logs — Nhật ký hệ thống [Thực thể mạnh]
--     Nhật ký thao tác (A01, BR14, BR17) — tên bảng theo đặc tả. Ghi đăng ký/hủy, nhập/công bố/sửa điểm, khóa đăng ký, chốt học kỳ…; chỉ thêm, không sửa/xóa.
-- ---------------------------------------------------------------------------
CREATE TABLE audit_logs (
  audit_id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'Khóa chính tự tăng',
  thoi_gian              DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT 'Thời điểm thao tác (đến mili giây)',
  tai_khoan_id           INT UNSIGNED NULL COMMENT 'Tài khoản thực hiện (FK → tai_khoan); NULL = tác vụ hệ thống',
  hanh_dong              VARCHAR(25) NOT NULL COMMENT 'Loại thao tác',
  bang_tac_dong          VARCHAR(64) NULL COMMENT 'Bảng bị tác động',
  khoa_ban_ghi           VARCHAR(64) NULL COMMENT 'Giá trị khóa của bản ghi bị tác động',
  du_lieu_cu             JSON NULL COMMENT 'Giá trị trước khi thay đổi',
  du_lieu_moi            JSON NULL COMMENT 'Giá trị sau khi thay đổi',
  ly_do                  VARCHAR(255) NULL COMMENT 'Lý do (bắt buộc khi sửa điểm sau công bố — BR14)',
  dia_chi_ip             VARCHAR(45) NULL COMMENT 'Địa chỉ IP (IPv4/IPv6) của máy thực hiện',
  CONSTRAINT pk_audit_logs PRIMARY KEY (audit_id),
  CONSTRAINT fk_audit_logs_tai_khoan_id FOREIGN KEY (tai_khoan_id) REFERENCES tai_khoan (tai_khoan_id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_audit_hanh_dong CHECK (hanh_dong IN ('DANG_NHAP','DANG_KY','HUY_DANG_KY','NHAP_DIEM','CONG_BO_DIEM','SUA_DIEM_SAU_CONG_BO','KHOA_DANG_KY','GO_KHOA_DANG_KY','CHOT_HOC_KY','PHAN_QUYEN','KHAC')),
  CONSTRAINT chk_audit_ly_do CHECK (hanh_dong <> 'SUA_DIEM_SAU_CONG_BO' OR (ly_do IS NOT NULL AND ly_do <> '')),
  INDEX ix_audit_ban_ghi (bang_tac_dong, khoa_ban_ghi),
  INDEX ix_audit_tk_tg (tai_khoan_id, thoi_gian),
  INDEX ix_audit_hd_tg (hanh_dong, thoi_gian)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Nhật ký hệ thống: Nhật ký thao tác (A01, BR14, BR17) — tên bảng theo đặc tả. Ghi đăng ký/hủy, nhập/công bố/sửa điểm, khóa đăng ký, chốt học kỳ…; chỉ thêm, không sửa/xóa.';

-- Kiểm tra nhanh: phải ra đúng 20 bảng
SELECT COUNT(*) AS so_bang
FROM information_schema.tables
WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE';
