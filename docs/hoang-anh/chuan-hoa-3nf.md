# Chuẩn hóa 3NF – Hệ thống Đăng ký Học phần

> Đề tài DT04 · Người thực hiện: **Nguyễn Hoàng Anh** · Lược đồ: 20 bảng, CSDL `dang_ky_hoc_phan` (xem `erd-20-bang.pdf`, `tu-dien-du-lieu.xlsx`)
> Tài liệu gồm 3 phần: (1) đi từ biểu mẫu chưa chuẩn hóa lên 3NF; (2) chứng minh bằng phụ thuộc hàm cho **5 bảng**; (3) kiểm tra nhanh 15 bảng còn lại.

## Ký hiệu và tiêu chuẩn dùng để chứng minh

- `X → Y`: X xác định hàm Y. `X⁺`: bao đóng của X theo tập phụ thuộc hàm F (dùng các luật Armstrong).
- **Khóa dự tuyển** K: `K⁺ = R` và không tập con thực sự nào của K có tính chất đó. **Thuộc tính khóa**: thuộc tính nằm trong ít nhất một khóa dự tuyển.
- **1NF**: mọi thuộc tính đơn trị, nguyên tố.
- **2NF**: đạt 1NF và không có thuộc tính không khóa nào phụ thuộc vào **một phần** của khóa dự tuyển.
- **3NF**: với mọi phụ thuộc hàm không tầm thường `X → A` trong F⁺, **X là siêu khóa** hoặc **A là thuộc tính khóa**. Hệ quả: không có phụ thuộc bắc cầu `K → X → A` với X không phải siêu khóa và A không khóa.

---

## 1. Từ biểu mẫu "Phiếu đăng ký học phần" lên 3NF

**Dạng chưa chuẩn hóa (0NF)**: một phiếu đăng ký của sinh viên trong một học kỳ:

```
PHIEU_DK(ma_sv, ho_ten, ngay_sinh, ma_lop, ten_nganh, ten_khoa, ma_hoc_ky, tin_chi_toi_da,
         { ma_lop_hp, ma_hp, ten_hp, so_tin_chi, ten_gv, { thu, tiet, ma_phong, suc_chua } },
         tong_tin_chi, si_so_lop)
```

Có nhóm lặp lồng nhau `{lớp học phần {buổi học}}`, nên chưa đạt 1NF.

**Bước 1 → 1NF**: tách các nhóm lặp, tách `ho_ten` thành `ho_dem` và `ten` (cho nguyên tố), bỏ các cột tổng vì chúng là thuộc tính dẫn xuất:

- `R1(ma_sv, ho_dem, ten, ngay_sinh, ma_lop, ten_nganh, ten_khoa)`
- `R2(ma_sv, ma_lop_hp, ma_hoc_ky, tin_chi_toi_da, ma_hp, ten_hp, so_tin_chi, ten_gv)`, khóa `{ma_sv, ma_lop_hp}`
- `R3(ma_lop_hp, buoi_so, thu, tiet, ma_phong, suc_chua)`, khóa `{ma_lop_hp, buoi_so}`

**Bước 2 → 2NF**: R2 có khóa ghép `{ma_sv, ma_lop_hp}`, nhưng `ma_lop_hp → ma_hoc_ky, ma_hp, ten_hp, so_tin_chi, ten_gv` chỉ phụ thuộc **một phần** của khóa. Ta tách:

- `DANG_KY(ma_sv, ma_lop_hp, thoi_gian_dang_ky, trang_thai)`
- `LOP_HP(ma_lop_hp, ma_hoc_ky, ma_hp, ten_hp, so_tin_chi, ten_gv, tin_chi_toi_da)`

**Bước 3 → 3NF**: loại các phụ thuộc bắc cầu:

| Quan hệ | Phụ thuộc bắc cầu | Tách thành bảng |
|---|---|---|
| R1 | `ma_sv → ma_lop → ten_nganh → ten_khoa` | `sinh_vien`, `lop_hanh_chinh`, `nganh`, `khoa` |
| LOP_HP | `ma_lop_hp → ma_hp → ten_hp, so_tin_chi` | `lop_hoc_phan`, `hoc_phan` |
| LOP_HP | `ma_lop_hp → ma_hoc_ky → tin_chi_toi_da` | `hoc_ky` |
| LOP_HP | `ma_lop_hp → ten_gv` (giảng viên là thực thể riêng) | `giang_vien` |
| R3 | `{ma_lop_hp, buoi_so} → ma_phong → suc_chua` | `lich_hoc` (thực thể yếu), `phong_hoc` |

Sau bước này ta được nhóm bảng lõi của lược đồ 20 bảng. Các bảng còn lại (`ho_so_sinh_vien`, `tai_khoan`, `hoc_phan_dieu_kien`, `chuong_trinh_dao_tao`, `dot_dang_ky`, `ket_qua_hoc_tap`, `bo_mon`, `student_holds`, `audit_logs`) được thiết kế trực tiếp ở 3NF theo đặc tả DT04.

---

## 2. Chứng minh bằng phụ thuộc hàm (5 bảng: sinh_vien, lop_hoc_phan, dang_ky, ket_qua_hoc_tap, hoc_ky)

### 2.1. `sinh_vien`

**R** = {sinh_vien_id, ma_sv, ho_dem, ten, ngay_sinh, gioi_tinh, email, dien_thoai, lop_id, trang_thai, ngay_tao}

**F**:
1. `sinh_vien_id → ma_sv, ho_dem, ten, ngay_sinh, gioi_tinh, email, dien_thoai, lop_id, trang_thai, ngay_tao`
2. `ma_sv → sinh_vien_id` (UNIQUE `uq_sv_ma`)
3. `email → sinh_vien_id` (UNIQUE `uq_sv_email`)

**Khóa dự tuyển**:
- `{sinh_vien_id}⁺ = R` theo (1), và nó chỉ có 1 thuộc tính nên tối tiểu.
- `{ma_sv}⁺`: từ (2) có sinh_vien_id, rồi từ (1) có toàn bộ R. Vậy `{ma_sv}⁺ = R`.
- Tương tự `{email}⁺ = R`.
- Do đó các khóa dự tuyển là `{sinh_vien_id}`, `{ma_sv}`, `{email}`. Mọi khóa đều có 1 thuộc tính.

**Kiểm tra**:
- **1NF**: mọi cột nguyên tố (họ tên đã tách thành `ho_dem` và `ten`).
- **2NF**: mọi khóa chỉ có 1 thuộc tính nên không thể có phụ thuộc bộ phận. Đạt.
- **3NF**: vế trái của (1), (2), (3) đều là siêu khóa. Không có FD nào có vế trái là thuộc tính không khóa. Đạt 3NF (và cả BCNF).
- **Thiết kế đã tránh** phụ thuộc bắc cầu `sinh_vien_id → lop_id → nganh_id → khoa_id` và `lop_id → nam_nhap_hoc`. Nếu đặt `nganh_id` hay khóa học vào `sinh_vien` thì sẽ vi phạm 3NF, đồng thời gây dị thường cập nhật khi một lớp đổi ngành. Hiện các thông tin này được suy ra qua `lop_hanh_chinh` và `nganh`.

### 2.2. `lop_hoc_phan`

**R** = {lop_hp_id, ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, giang_vien_id, si_so_toi_da, si_so_toi_thieu, si_so_hien_tai, trang_thai, diem_cong_bo_luc, ngay_tao}

**F**:
1. `lop_hp_id → R`
2. `ma_lop_hp → lop_hp_id` (UNIQUE)
3. `{hoc_phan_id, hoc_ky_id, nhom} → lop_hp_id` (UNIQUE `uq_lhp_hp_hk_nhom`; BR02: mã lớp duy nhất trong phạm vi (học kỳ, môn))

**Khóa dự tuyển**: `{lop_hp_id}`, `{ma_lop_hp}` và `{hoc_phan_id, hoc_ky_id, nhom}`. Với khóa thứ ba:
- Tính tối tiểu: bỏ `nhom` thì một học phần trong một kỳ có nhiều nhóm, nên `{hoc_phan_id, hoc_ky_id}⁺` không chứa lop_hp_id. Bỏ `hoc_ky_id` thì nhóm 01 xuất hiện ở mọi kỳ. Bỏ `hoc_phan_id` thì nhiều học phần cùng có nhóm 01. Vậy khóa này tối tiểu.
- Thuộc tính khóa: lop_hp_id, ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom.

**Kiểm tra**:
- **2NF**: xét khóa ghép `{hoc_phan_id, hoc_ky_id, nhom}`. Không thuộc tính không khóa nào phụ thuộc vào một phần của nó. Ví dụ `hoc_phan_id ↛ giang_vien_id`, vì cùng học phần nhưng mỗi nhóm có thể do giảng viên khác dạy. `hoc_ky_id ↛ trang_thai`, vì trong cùng kỳ vẫn có lớp đã khóa và lớp đang mở. Đạt.
- **3NF**: vế trái của mọi FD trong F đều là siêu khóa. Đạt.
- **Đã loại**:
  - `hoc_phan_id → ten_hp, so_tin_chi` và `hoc_ky_id → tin_chi_toi_da, han_huy_dang_ky` (phụ thuộc bắc cầu). Các cột này nằm ở `hoc_phan` và `hoc_ky`.
- **Về `si_so_hien_tai`**: BR08 và BR11 yêu cầu "tạo đăng ký và tăng sĩ số trong cùng một giao dịch nguyên tử", "hủy giảm sĩ số đúng 1". Vì vậy cột này được lưu làm bộ đếm để khóa dòng lớp bằng `SELECT ... FOR UPDATE`.
  - Trong phạm vi bảng, `lop_hp_id → si_so_hien_tai` là phụ thuộc vào khóa, nên **không vi phạm 3NF**.
  - Phần trùng lặp *giữa các bảng* (bằng `COUNT(dang_ky)`) là trùng lặp có kiểm soát. CHECK `si_so_hien_tai <= si_so_toi_da` chặn vượt sức chứa; thủ tục đăng ký/hủy (phần DBA) giữ hai số khớp nhau; Q01 có cột đối soát.
- **Về `diem_cong_bo_luc`**: điểm được công bố theo lớp (UC17), nên `lop_hp_id → diem_cong_bo_luc` là phụ thuộc trực tiếp vào khóa. Nếu đặt cột này ở `ket_qua_hoc_tap` thì sẽ sinh phụ thuộc bắc cầu `dang_ky_id → lop_hp_id → diem_cong_bo_luc`.
- **Lưu ý**: `ma_lop_hp` được sinh theo quy ước "mã HP – mã HK – nhóm". Đây là quan hệ giữa hai khóa dự tuyển với nhau (vế trái là siêu khóa) nên không vi phạm 3NF.

### 2.3. `dang_ky` (bảng liên kết N–N sinh_vien ⟷ lop_hoc_phan)

**R** = {dang_ky_id, sinh_vien_id, lop_hp_id, dot_id, thoi_gian_dang_ky, trang_thai, thoi_gian_huy, ly_do_huy, idempotency_key}

**F**:
1. `dang_ky_id → R`
2. `{sinh_vien_id, lop_hp_id} → dang_ky_id` (UNIQUE `uq_dk_sv_lhp`, mỗi sinh viên đăng ký một lớp học phần tối đa một lần)
3. `idempotency_key → dang_ky_id` (UNIQUE, BR16; cột cho phép NULL nên chỉ là khóa trên các dòng có giá trị)

**Khóa dự tuyển**: `{dang_ky_id}`, `{sinh_vien_id, lop_hp_id}` (và `{idempotency_key}` với các dòng khác NULL). Khóa thứ hai tối tiểu vì một sinh viên có nhiều lượt đăng ký, và một lớp có nhiều sinh viên.

**Kiểm tra**:
- **2NF**: không có `sinh_vien_id → X` hay `lop_hp_id → X` với X không khóa. Cụ thể:
  - `dot_id`, `thoi_gian_dang_ky`, `trang_thai` phụ thuộc vào cả cặp (sinh viên, lớp).
  - `lop_hp_id ↛ dot_id`, vì cùng một lớp có người đăng ký ở đợt 1, có người ở đợt 2.
  - Đạt.
- **3NF**:
  - Ràng buộc `trang_thai = 'DA_HUY' ⇔ thoi_gian_huy IS NOT NULL` là ràng buộc CHECK giữa các giá trị, không phải FD với vế trái không khóa. `trang_thai ↛ thoi_gian_huy`, vì cùng trạng thái DA_HUY có nhiều thời điểm hủy khác nhau.
  - Đạt 3NF.
- **Đã loại**:
  - `lop_hp_id → hoc_ky_id`: không lưu học kỳ trong dang_ky.
  - `lop_hp_id → hoc_phan_id → so_tin_chi`: không lưu số tín chỉ trong dang_ky.
  - Hệ quả: BR07 (tối đa một đăng ký hiệu lực cho cùng môn trong một học kỳ) không biểu diễn được bằng UNIQUE thuần mà không phá 3NF. Quy tắc này được kiểm tra trong thủ tục/trigger đăng ký (phần DBA).

### 2.4. `ket_qua_hoc_tap` (1–1 với dang_ky)

**R** = {dang_ky_id, diem_qua_trinh, diem_thi, lan_thi, nguoi_nhap_id, ngay_nhap_diem, ghi_chu}

**F**: `dang_ky_id → diem_qua_trinh, diem_thi, lan_thi, nguoi_nhap_id, ngay_nhap_diem, ghi_chu`. **Khóa**: `{dang_ky_id}`.

**Kiểm tra**:
- 2NF đạt hiển nhiên vì khóa có 1 thuộc tính.
- 3NF: vế trái duy nhất là khóa. Đạt.

**Phân tích phương án bị loại**: giả sử bảng lưu thêm `diem_tong_ket`, `diem_chu`, `diem_he_4`. Khi đó F có thêm:
- `{diem_qua_trinh, diem_thi, ty_le_qua_trinh} → diem_tong_ket`
- `diem_tong_ket → diem_chu, diem_he_4`

Vế trái `diem_tong_ket` không phải siêu khóa và `diem_chu` không phải thuộc tính khóa, nên có phụ thuộc bắc cầu `dang_ky_id → diem_tong_ket → diem_chu`, **vi phạm 3NF**. Hệ quả: sửa điểm thi mà quên cập nhật điểm chữ là sinh dữ liệu mâu thuẫn. Thiết kế cuối cùng chỉ lưu điểm gốc; điểm tổng kết, điểm thang 4 và xếp loại được tính trong truy vấn (Q06, Q20).

Ngoài ra, `ty_le_qua_trinh` thuộc `hoc_phan` chứ không thuộc `ket_qua_hoc_tap`, vì nó do học phần quyết định.

### 2.5. `hoc_ky` (đã gộp năm học)

**R** = {hoc_ky_id, ma_hoc_ky, nam_hoc, so_thu_tu, ngay_bat_dau, ngay_ket_thuc, han_huy_dang_ky, tin_chi_toi_thieu, tin_chi_toi_da, trang_thai}

**F**:
1. `hoc_ky_id → R`
2. `ma_hoc_ky → hoc_ky_id` (UNIQUE)
3. `{nam_hoc, so_thu_tu} → hoc_ky_id` (UNIQUE; mỗi năm học có tối đa một kỳ 1, một kỳ 2, một kỳ hè)
4. `ma_hoc_ky → nam_hoc, so_thu_tu` và `{nam_hoc, so_thu_tu} → ma_hoc_ky` (quy ước mã `YYYYk`, được ràng buộc bằng CHECK `chk_hk_ma`)

**Khóa dự tuyển**: `{hoc_ky_id}`, `{ma_hoc_ky}`, `{nam_hoc, so_thu_tu}`. Khóa thứ ba tối tiểu: một năm học có nhiều kỳ, và kỳ 1 thì năm nào cũng có.

**Kiểm tra**:
- **2NF**: với khóa ghép `{nam_hoc, so_thu_tu}`:
  - `nam_hoc ↛ ngay_bat_dau`, vì kỳ 1 và kỳ 2 bắt đầu khác ngày.
  - `nam_hoc ↛ tin_chi_toi_da`, vì từng kỳ có thể đặt giới hạn riêng.
  - `so_thu_tu ↛` bất kỳ thuộc tính nào.
  - Đạt.
- **3NF**: FD (4) có vế trái là khóa dự tuyển, vế phải là thuộc tính khóa. Mọi FD còn lại có vế trái là siêu khóa. Đạt cả **BCNF**.
- **Vì sao gộp bảng `nam_hoc`**: bảng năm học chỉ có mã và ngày, không có thuộc tính nghiệp vụ riêng trong đặc tả (UC06 chỉ quản lý học kỳ và đợt). Gộp lại không tạo phụ thuộc bắc cầu, vì `nam_hoc` là một phần của khóa dự tuyển. Nhờ đó lược đồ có chỗ cho `student_holds` và `audit_logs` mà vẫn giữ 20 bảng.
- **Không lưu** "học kỳ hiện tại" ở bảng khác. Trạng thái `trang_thai` (CHUAN_BI → MO_DANG_KY → DANG_HOC → DA_CHOT) phụ thuộc trực tiếp vào khóa.

---

## 3. Kiểm tra nhanh 15 bảng còn lại

| Bảng | Khóa dự tuyển | Nhận xét 3NF |
|---|---|---|
| khoa | khoa_id; ma_khoa; ten_khoa; email | Mọi FD có vế trái là khóa |
| bo_mon | bo_mon_id; ma_bo_mon; {khoa_id, ten_bo_mon} | `khoa_id` không xác định cột nào khác trong bảng |
| nganh | nganh_id; ma_nganh; {ten_nganh, trinh_do} | Thông tin khoa lấy qua FK, không lặp tên khoa |
| giang_vien | giang_vien_id; ma_gv; email | `bo_mon_id → khoa` không lưu lặp; `quan_ly_id` là FK tự tham chiếu |
| lop_hanh_chinh | lop_id; ma_lop | `nganh_id → khoa_id` không lưu lặp |
| ho_so_sinh_vien | sinh_vien_id; so_cccd | Quan hệ 1–1, mọi cột phụ thuộc khóa |
| tai_khoan | tai_khoan_id; ten_dang_nhap; sinh_vien_id; giang_vien_id (khi khác NULL) | Không lưu lặp họ tên của SV/GV; `ten_hien_thi` chỉ có giá trị với tài khoản cán bộ (CHECK) |
| hoc_phan | hoc_phan_id; ma_hp | `bo_mon_id → khoa` không lưu lặp; `is_active` thay cho xóa vật lý (BR17) |
| hoc_phan_dieu_kien | {hoc_phan_id, hoc_phan_dk_id} | Thuộc tính duy nhất `loai_dieu_kien` phụ thuộc cả cặp |
| phong_hoc | phong_id; ma_phong | Đạt |
| lich_hoc (thực thể yếu) | {lop_hp_id, buoi_so}; {lop_hp_id, thu, tiet_bat_dau} | Không có cột nào chỉ phụ thuộc lop_hp_id; thông tin phòng tách sang phong_hoc |
| dot_dang_ky | dot_id; {hoc_ky_id, ten_dot} | `khoa_ap_dung` (BR03) phụ thuộc cả khóa — cùng học kỳ, mỗi đợt dành cho một khóa khác |
| chuong_trinh_dao_tao | {nganh_id, hoc_phan_id} | `hoc_ky_goi_y`, `loai_hp`, `khoi_kien_thuc` phụ thuộc cả cặp, vì cùng học phần nhưng mỗi ngành xếp ở kỳ khác nhau |
| student_holds | hold_id | Trạng thái "đang hiệu lực" suy ra từ `thoi_gian_go`/`ket_thuc`, không lưu cột riêng; người tạo/gỡ là FK tới tai_khoan |
| audit_logs | audit_id | Bảng nhật ký chỉ thêm; `du_lieu_cu`/`du_lieu_moi` là ảnh chụp JSON tại thời điểm thao tác (dữ liệu lịch sử, không phải phụ thuộc hàm vào bảng khác) |

**Kết luận**: cả 20 bảng đều đạt 3NF; phần lớn còn đạt BCNF vì mọi vế trái của FD đều là siêu khóa. Các giá trị dẫn xuất (điểm tổng kết, điểm chữ, GPA, tổng tín chỉ, trạng thái hiệu lực của lệnh khóa) được tính bằng truy vấn thay vì lưu thành cột. Riêng `si_so_hien_tai` được lưu theo yêu cầu BR08 và có kiểm soát (xem mục 2.2).
