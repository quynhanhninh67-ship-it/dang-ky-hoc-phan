# Lập trình CSDL – Function, Stored Procedure, Trigger, View

> Người thực hiện: **Lê Duy Anh** (DBA) · Đề tài DT04 · MySQL 8.0.16+ · chạy trên lược đồ 20 bảng của `database/migrations/01_create_tables_mysql.sql`

## 1. Thứ tự chạy

```bash
mysql -u root -p --default-character-set=utf8mb4 < database/migrations/01_create_tables_mysql.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/02_seed_demo.sql      # hoặc 03 / 04
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/programmability/functions.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/programmability/views.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/programmability/triggers.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/programmability/procedures.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/performance/indexes.sql
mysql -u root -p --default-character-set=utf8mb4 < database/security/roles_and_grants.sql
```

Lưu ý khi chạy:
- Có thể nạp lại seed **sau khi** đã có trigger. Đầu mỗi file seed có `SET @ctx_nap_du_lieu = 1`: trigger bỏ qua kiểm tra và nhật ký khi nạp hàng loạt, vì dữ liệu đã nhất quán sẵn.
- Routine, view và trigger được tạo với `DEFINER` là tài khoản chạy script, nên hãy chạy bằng root hoặc `db_migrator`. Ứng dụng (`app_rw`) gọi thủ tục với quyền của DEFINER.

## 2. Danh mục

| Loại | Tên | Use case / quy tắc | Mô tả ngắn |
|---|---|---|---|
| Function | `fn_check_prerequisites(sv, lop)` | BR06 | `NULL` = đủ điều kiện; khác NULL = danh sách học phần điều kiện còn thiếu, ví dụ `IT2008 (TIEN_QUYET)` |
| Function | `fn_has_time_conflict(sv, lop)` | BR09 | 1 nếu trùng thứ + khoảng tiết + khoảng tuần với lớp đã đăng ký cùng học kỳ |
| Function | `fn_would_create_cycle(hp, hp_dk)` | BR06 | 1 nếu thêm cạnh tiên quyết sẽ tạo chu trình (CTE đệ quy) |
| Function | `fn_gpa(sv, hoc_ky)` | BR15 | GPA tích lũy thang 4 đến hết học kỳ (NULL = toàn khóa), lấy lần học điểm cao nhất |
| Procedure | `sp_register_course` | UC12 · BR01, BR03–BR10, BR16 | Đăng ký trong giao dịch, `SELECT … FOR UPDATE`, Idempotency-Key, đăng ký lại sau hủy |
| Procedure | `sp_drop_course` | UC13 · BR11 | Hủy trước hạn, khi lớp chưa có điểm; hủy lặp trả `DA_XU_LY`, không giảm sĩ số thêm |
| Procedure | `sp_publish_grades` | UC17 · BR13, BR14 | Chỉ GV phụ trách; đủ điểm mới công bố; công bố rồi thì khóa |
| Procedure | `sp_adjust_grade` | UC19 · BR14 | Chỉ phòng đào tạo, bắt buộc lý do; mở khóa có kiểm soát cho đúng 1 câu UPDATE, ghi `audit_logs` |
| Procedure | `sp_close_term` | UC20 · BR15 | Mọi lớp đã công bố → học kỳ `DA_CHOT`, lớp `KET_THUC`; trả bảng tổng hợp GPA học kỳ và tích lũy |
| Trigger | `trg_hpdk_bi/bu` | BR06 | Chặn chu trình tiên quyết |
| Trigger | `trg_lich_hoc_bi/bu`, `trg_lhp_bu` | BR12, BR17 | Chặn trùng lịch phòng / giảng viên; chặn xếp vào phòng `is_active = FALSE` |
| Trigger | `trg_dk_bi/bu` | BR07, BR08, BR09, BR03 | Chặn trùng môn cùng kỳ, trùng lịch sinh viên, hết chỗ, đợt sai học kỳ |
| Trigger | `trg_dk_ai/au` | BR08, BR11 | Tăng/giảm `si_so_hien_tai` trong cùng giao dịch; ghi `DANG_KY` / `HUY_DANG_KY` |
| Trigger | `trg_kq_bi/bu` | BR13, BR14 | Khóa điểm sau công bố; chỉ GV phụ trách được nhập điểm |
| Trigger | `trg_kq_ai/au`, `trg_lhp_au`, `trg_hold_ai/au`, `trg_hk_au` | BR14, UC10, UC17, UC20 | Ghi `audit_logs`: nhập/sửa điểm (JSON cũ → mới), công bố, khóa/gỡ khóa, chốt học kỳ |
| Trigger | `trg_*_bd`, `trg_audit_bu`, `trg_hk_bu` | BR17, UC20 | Cấm xóa vật lý lịch sử; `audit_logs` chỉ được thêm; không mở lại học kỳ đã chốt |
| View | `v_lop_hoc_phan_mo` | UC11 | Lớp đang mở kèm lịch và chỗ trống |
| View | `v_thoi_khoa_bieu` | UC14 | Thời khóa biểu theo lượt đăng ký hiệu lực |
| View | `v_bang_diem` | UC18 | Chỉ điểm **đã công bố**: tổng kết, điểm chữ, thang 4 |
| View | `v_gpa_sinh_vien` | UC18, UC20 | GPA tích lũy, TC tích lũy, xếp loại (khớp `fn_gpa` và Q20) |
| View | `v_sinh_vien_che` | **BR01 – view che dữ liệu** | Che email, SĐT, CCCD; chỉ năm sinh và tỉnh; bỏ thông tin phụ huynh |
| View | `v_giang_vien_che`, `v_nhat_ky_che` | BR01 | Che liên hệ giảng viên; nhật ký không lộ IP và JSON |

## 3. Tích hợp với backend Java (Hà Đức Anh)

**Biến phiên** (đặt trên chính kết nối JDBC trước khi thao tác; trigger đọc các biến này):

| Biến | Ai đặt | Ý nghĩa |
|---|---|---|
| `@ctx_tai_khoan_id` | App (cho thao tác trực tiếp như nhập điểm UC16); thủ tục tự đặt | Ghi vào `audit_logs.tai_khoan_id`; kiểm tra BR13 |
| `@ctx_ip` | App | Ghi `audit_logs.dia_chi_ip` |
| `@ctx_cho_phep_sua_diem`, `@ctx_ly_do` | **Chỉ `sp_adjust_grade`** | App không được tự đặt |
| `@ctx_nap_du_lieu` | Chỉ file seed / phục hồi | Không dùng trong app |
| `@ctx_thoi_diem` | Chỉ khi kiểm thử/diễn tập | Giả lập "bây giờ"; production để NULL |

**Gọi thủ tục và mã kết quả:** mọi thủ tục trả `OUT p_ket_qua` / `p_thong_bao`. Ví dụ:

```java
CallableStatement cs = conn.prepareCall("{call sp_register_course(?, ?, ?, ?, ?, ?, ?)}");
cs.setInt(1, sinhVienId); cs.setInt(2, lopHpId);
cs.setString(3, idempotencyKey);          // UUID lấy từ header Idempotency-Key
cs.setInt(4, taiKhoanId);
cs.registerOutParameter(5, Types.BIGINT); cs.registerOutParameter(6, Types.VARCHAR); cs.registerOutParameter(7, Types.VARCHAR);
cs.execute();
String ketQua = cs.getString(6);          // THANH_CONG | DA_XU_LY | LOI_BRxx_...
```

| `p_ket_qua` | Ý nghĩa |
|---|---|
| `THANH_CONG` | Thành công |
| `DA_XU_LY` | Đã xử lý trước đó (gửi lặp / hủy lặp / công bố lặp / chốt lặp): **không phải lỗi** |
| `LOI_BR01_KHONG_CO_QUYEN` | Sai vai trò hoặc không phải chủ sở hữu |
| `LOI_BR03_NGOAI_DOT`, `LOI_LOP_KHONG_MO` | Ngoài đợt của khóa / lớp không mở |
| `LOI_BR04_TRANG_THAI`, `LOI_BR04_BI_KHOA` | SV không ở trạng thái đang học / đang bị khóa đăng ký |
| `LOI_BR05_NGOAI_CTDT`, `LOI_BR05_DA_DAT` | Môn ngoài CTĐT / đã đạt ở kỳ trước |
| `LOI_BR06_TIEN_QUYET` | Thiếu điều kiện; `p_thong_bao` liệt kê học phần thiếu |
| `LOI_BR07_TRUNG_MON`, `LOI_DA_DANG_KY` | Đã có nhóm khác của môn / đã đăng ký đúng lớp này |
| `LOI_BR08_HET_CHO`, `LOI_BR09_TRUNG_LICH`, `LOI_BR10_VUOT_TIN_CHI` | Hết chỗ / trùng lịch / vượt tín chỉ |
| `LOI_BR11_QUA_HAN`, `LOI_BR11_LOP_DA_CO_DIEM` | Không được hủy |
| `LOI_BR13_KHONG_PHU_TRACH`, `LOI_THIEU_DIEM` | Công bố điểm không hợp lệ |
| `LOI_BR14_THIEU_LY_DO`, `LOI_BR14_CHUA_CONG_BO` | Sửa điểm sau công bố không hợp lệ |
| `LOI_UC20_*` | Chốt học kỳ không hợp lệ |

**Lỗi do trigger chặn** khi app ghi trực tiếp: `SQLSTATE 45000`, mã lỗi MySQL 1644, thông điệp bắt đầu bằng mã quy tắc (ví dụ `BR14: Điểm lớp đã công bố bị khóa…`).

**Lỗi hệ thống** (deadlock 1213, timeout 1205): thủ tục đã ROLLBACK, app có thể thử lại **cùng Idempotency-Key**.

## 4. Kiểm thử

`test_programmability.sql` chạy trên bộ demo. Script **thay đổi dữ liệu**, nên chạy xong thì nạp lại `02_seed_demo.sql`. Gồm **49 ca KT01–KT34**:
- toàn bộ mã kết quả của 5 thủ tục
- trigger chặn trực tiếp: BR06, BR09, BR12, BR13, BR14, BR17
- đối soát bộ đếm sĩ số

Kết quả trên MySQL 8.0.46: **49/49 PASS**.

Đối chiếu chéo với phần của Hoàng Anh trên bộ 100k:

| Phép đối chiếu | Kết quả |
|---|---|
| `fn_check_prerequisites` ↔ mức "VI PHẠM" của **Q06** | 928 = 928 lượt, lệch 0 / 12.115 |
| `fn_gpa` ↔ **Q20** | 3.048 SV, lệch 0 |
| `v_gpa_sinh_vien` ↔ `fn_gpa` | 3.168 SV, lệch 0 |
| `fn_has_time_conflict` trên dữ liệu seed | 0 |
| Các quy tắc BR03/04/05/07/08/09/10/11/12/13/14 trên dữ liệu seed | 0 vi phạm |
