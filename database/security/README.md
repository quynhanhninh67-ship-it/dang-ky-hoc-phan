# Phân quyền MySQL – CSDL `dang_ky_hoc_phan`

> Người thực hiện: **Lê Duy Anh** (DBA) · Script: `roles_and_grants.sql` · Kiểm thử: `test_grants.sh`

Phân quyền theo nguyên tắc **đặc quyền tối thiểu** (BR01), dùng **ROLE** của MySQL 8. Tên tài khoản khớp `.env.example` và `docker-compose.yml`.

| Tài khoản | Vai trò | Được phép | Không được phép |
|---|---|---|---|
| `db_migrator` | `r_db_migrator` | Toàn quyền trên schema: chạy migration, seed, tạo routine/trigger/view/index | Vẫn bị trigger chặn xóa lịch sử (BR17) |
| `app_rw` | `r_app_rw` | `SELECT` mọi bảng; `EXECUTE` thủ tục/hàm; `INSERT/UPDATE` danh mục và hồ sơ; `UPDATE` theo **cột** ở `hoc_ky`, `lop_hoc_phan`, `ket_qua_hoc_tap`; xóa được cấu hình `lich_hoc`, `hoc_phan_dieu_kien` | `DELETE` dữ liệu lịch sử; ghi trực tiếp `dang_ky` (phải qua `sp_register_course` / `sp_drop_course`); tự sửa `si_so_hien_tai`, `diem_cong_bo_luc`, `hoc_ky.trang_thai`; ghi `audit_logs`; DDL |
| `reporting_ro` | `r_reporting_ro` | `SELECT` danh mục, `dang_ky`, `ket_qua_hoc_tap` (chỉ có mã định danh); các view `v_*` (gồm view che dữ liệu); `EXECUTE fn_gpa`; tối đa 5 kết nối | Đọc bảng chứa dữ liệu cá nhân: `sinh_vien`, `ho_so_sinh_vien`, `tai_khoan`, `giang_vien`, `student_holds`, `audit_logs`; ghi; gọi thủ tục |
| `db_backup` | `r_backup` | `SELECT, SHOW VIEW, TRIGGER, LOCK TABLES, EVENT, SHOW_ROUTINE`: đủ cho mysqldump | Ghi dữ liệu |

**Chống xóa vật lý dữ liệu lịch sử (BR17), hai lớp:**
1. Không vai trò nghiệp vụ nào có `DELETE` trên `dang_ky`, `ket_qua_hoc_tap`, `audit_logs`, `student_holds`, `sinh_vien`…
2. Trigger `BEFORE DELETE` chặn cả tài khoản có toàn quyền. `audit_logs` còn bị chặn cả `UPDATE` (chỉ được thêm).

**Mật khẩu:** script dùng giá trị mẫu giống `.env.example`. Ở môi trường thật, đổi bằng `ALTER USER 'app_rw'@'%' IDENTIFIED BY '…';` và **không commit** mật khẩu thật. docker-compose tạo sẵn `app_rw` với `ALL PRIVILEGES`; script `REVOKE` toàn bộ rồi mới gán vai trò.

## Kiểm thử phân quyền (`bash database/security/test_grants.sh`)

Kết quả trên MySQL 8.0.46: **28/28 PASS**.

```
KQ   | Tài khoản    | Kỳ vọng  | Thực tế  | Nội dung
PASS | app_rw       | CHO_PHEP | CHO_PHEP | Đọc lớp đang mở (view)
PASS | app_rw       | CHO_PHEP | CHO_PHEP | Gọi hàm fn_gpa
PASS | app_rw       | CHO_PHEP | CHO_PHEP | Gọi thủ tục sp_drop_course (id không tồn tại)
PASS | app_rw       | CHO_PHEP | CHO_PHEP | Sửa is_active học phần (BR17)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | INSERT trực tiếp vào dang_ky (phải qua thủ tục)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | UPDATE trực tiếp dang_ky
PASS | app_rw       | BI_CHAN  | BI_CHAN  | DELETE dang_ky (BR17)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | DELETE ket_qua_hoc_tap (BR17)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | DELETE sinh_vien (BR17)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | Ghi audit_logs trực tiếp
PASS | app_rw       | BI_CHAN  | BI_CHAN  | Tự sửa bộ đếm si_so_hien_tai (BR08)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | Tự đặt diem_cong_bo_luc (BR14)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | Tự chốt học kỳ (UC20 qua thủ tục)
PASS | app_rw       | BI_CHAN  | BI_CHAN  | DDL: DROP TABLE
PASS | reporting_ro | CHO_PHEP | CHO_PHEP | Đọc view đã che v_sinh_vien_che
PASS | reporting_ro | CHO_PHEP | CHO_PHEP | Thống kê dang_ky (không PII)
PASS | reporting_ro | CHO_PHEP | CHO_PHEP | Đọc v_gpa_sinh_vien
PASS | reporting_ro | BI_CHAN  | BI_CHAN  | Đọc bảng gốc sinh_vien (PII)
PASS | reporting_ro | BI_CHAN  | BI_CHAN  | Đọc ho_so_sinh_vien (CCCD)
PASS | reporting_ro | BI_CHAN  | BI_CHAN  | Đọc tai_khoan (mật khẩu băm)
PASS | reporting_ro | BI_CHAN  | BI_CHAN  | Đọc audit_logs gốc (IP, JSON)
PASS | reporting_ro | BI_CHAN  | BI_CHAN  | Ghi dữ liệu
PASS | reporting_ro | BI_CHAN  | BI_CHAN  | Gọi thủ tục đăng ký
PASS | db_migrator  | CHO_PHEP | CHO_PHEP | DDL: tạo/xóa bảng tạm
PASS | db_migrator  | BI_CHAN  | BI_CHAN  | DELETE audit_logs (trigger BR17 chặn cả migrator)
PASS | db_backup    | CHO_PHEP | CHO_PHEP | Đọc dữ liệu để sao lưu
PASS | db_backup    | CHO_PHEP | CHO_PHEP | Xem định nghĩa thủ tục
PASS | db_backup    | BI_CHAN  | BI_CHAN  | Ghi dữ liệu
Tổng: 28 ca — PASS: 28 — FAIL: 0
```
