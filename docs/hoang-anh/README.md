# Thiết kế CSDL – Hệ thống Đăng ký Học phần (DT04)

Phần việc của **Nguyễn Hoàng Anh**: ERD 3NF, từ điển dữ liệu, script tạo bảng, dữ liệu mẫu, truy vấn Q01/Q02/Q06/Q20.

| File | Nội dung |
|---|---|
| `erd-20-bang.pdf` | Trang 1: **ERD khái niệm** (ký hiệu Chen). Trang 2: **ERD logic** gồm 20 bảng, đủ cột, PK/FK/UK, ký hiệu crow's foot |
| `erd-khai-niem.png`, `erd-logic.png` | Ảnh của 2 sơ đồ, để chèn vào báo cáo hoặc slide |
| `erd-khai-niem.dot`, `erd-logic.dot` | Mã nguồn Graphviz, sửa và render lại được |
| `chuan-hoa-3nf.md` | Chuẩn hóa 0NF → 3NF, chứng minh phụ thuộc hàm cho **5 bảng** (sinh_vien, lop_hoc_phan, dang_ky, ket_qua_hoc_tap, hoc_ky), kiểm tra nhanh 15 bảng còn lại |
| `tu-dien-du-lieu.xlsx` | Từ điển dữ liệu phủ **168/168 cột (100%)**. Gồm các sheet: Tổng quan · Từ điển dữ liệu · Ràng buộc (PK/UK/FK/CHECK/INDEX/DEFAULT) · Quan hệ · Phụ thuộc hàm |

## 20 bảng

Tên bảng và cột viết bằng tiếng Việt không dấu. Riêng các định danh mà đặc tả gọi đích danh thì giữ nguyên: `student_holds`, `audit_logs`, `idempotency_key`, `is_active`.

| Nhóm | Bảng |
|---|---|
| Tổ chức | `khoa`, `bo_mon`, `nganh`, `giang_vien`, `lop_hanh_chinh` |
| Người học & tài khoản | `sinh_vien`, `ho_so_sinh_vien`, `tai_khoan`, `student_holds` |
| Chương trình | `hoc_phan`, `hoc_phan_dieu_kien`, `chuong_trinh_dao_tao` |
| Đăng ký | `hoc_ky`, `dot_dang_ky`, `phong_hoc`, `lop_hoc_phan`, `lich_hoc`, `dang_ky` |
| Điểm & giám sát | `ket_qua_hoc_tap`, `audit_logs` |

## Các loại quan hệ có trong lược đồ

- **1–1**:
  - `sinh_vien` – `ho_so_sinh_vien` (PK đồng thời là FK)
  - `dang_ky` – `ket_qua_hoc_tap` (PK đồng thời là FK)
  - `tai_khoan` – `sinh_vien` / `giang_vien` (FK có UNIQUE)
- **1–N**: khoa–bo_mon, khoa–nganh, nganh–lop_hanh_chinh, lop_hanh_chinh–sinh_vien, hoc_ky–lop_hoc_phan, sinh_vien–student_holds, tai_khoan–audit_logs, …
- **N–N**:
  - `sinh_vien` ⟷ `lop_hoc_phan` qua `dang_ky`
  - `nganh` ⟷ `hoc_phan` qua `chuong_trinh_dao_tao`
  - `hoc_phan` ⟷ `hoc_phan` qua `hoc_phan_dieu_kien`
- **Phân cấp / tự tham chiếu**:
  - `giang_vien.quan_ly_id` tạo cây Trưởng khoa → Trưởng bộ môn → Giảng viên
  - `hoc_phan_dieu_kien` là đồ thị môn tiên quyết, tự tham chiếu N–N
  - Cây tổ chức Khoa → Bộ môn → Giảng viên
- **Thực thể yếu**: `lich_hoc` có PK = (`lop_hp_id`, `buoi_so`) và FK định danh `ON DELETE CASCADE`

## Đối chiếu với đặc tả `docs/dac-ta-nghiep-vu.md`

| Quy tắc | Hỗ trợ ở lược đồ |
|---|---|
| BR01, UC02 | `tai_khoan.vai_tro`: QUAN_TRI / PHONG_DAO_TAO / GIANG_VIEN / SINH_VIEN (A01–A04) |
| BR02 | UNIQUE `ma_*` trên mọi danh mục; UNIQUE (`hoc_phan_id`, `hoc_ky_id`, `nhom`) cho lớp học phần |
| BR03 | `dot_dang_ky.khoa_ap_dung`: mỗi khóa một đợt riêng |
| BR04, UC10 | `sinh_vien.trang_thai` (DANG_HOC ≙ ACTIVE) và bảng `student_holds` |
| BR05 | `chuong_trinh_dao_tao` và `ket_qua_hoc_tap` |
| BR06, UC05 | `hoc_phan_dieu_kien` (CHECK không tự tham chiếu; chống chu trình bằng thủ tục) |
| BR07, BR09, BR12 | Dữ liệu ở `dang_ky`, `lich_hoc`; kiểm tra bằng thủ tục/trigger (phần DBA) |
| BR08, BR11 | `lop_hoc_phan.si_so_hien_tai` + CHECK ≤ `si_so_toi_da`; `hoc_ky.han_huy_dang_ky` |
| BR10 | `hoc_ky.tin_chi_toi_da` |
| BR13 | CHECK điểm 0–10; `ket_qua_hoc_tap.nguoi_nhap_id` |
| BR14, UC17, UC19 | `lop_hoc_phan.diem_cong_bo_luc`; `audit_logs` (CHECK bắt buộc lý do khi `SUA_DIEM_SAU_CONG_BO`) |
| BR15 | Q20 lấy lần học có điểm cao nhất |
| BR16 | `dang_ky.idempotency_key` UNIQUE |
| BR17 | `is_active` cho khoa, bộ môn, ngành, học phần, phòng học; đăng ký chỉ đổi trạng thái DA_HUY, không xóa |
| UC20 | `hoc_ky.trang_thai` = DA_CHOT; GPA tính bằng truy vấn/view |

## Sinh lại tài liệu

ERD, từ điển dữ liệu và migration đều được sinh từ **một nguồn duy nhất** là `database/seed/generator/schema.py`, nên các file luôn khớp nhau:

```bash
cd database/seed/generator
python gen_migration.py   # -> database/migrations/01_create_tables_mysql.sql
python gen_docs.py        # -> docs/hoang-anh/* (cần Graphviz, openpyxl, pypdf)
```
