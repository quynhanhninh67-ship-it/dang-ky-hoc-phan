# Đo hiệu năng chỉ mục & kiểm thử đồng thời — CSDL `dang_ky_hoc_phan`

> Người thực hiện: **Lê Duy Anh** (DBA) · Đề tài DT04
> Môi trường đo: MySQL **8.0.46** (InnoDB, cấu hình mặc định), máy 2 vCPU · Dữ liệu: bộ **`04_seed_100k.sql`**
> (107.086 lượt đăng ký, 86.109 dòng điểm, 17.341 dòng nhật ký) · Chỉ mục: `database/performance/indexes.sql`

## 1. Cách đo

1. Dựng CSDL sạch: `01_create_tables_mysql.sql` → `04_seed_100k.sql` → `programmability/*.sql`.
2. Chạy `python database/performance/run_explain_benchmark.py`. Script này:
   - gỡ các chỉ mục bổ sung để về trạng thái **TRƯỚC** (chỉ còn PK/UNIQUE/FK/INDEX của migration),
   - với mỗi truy vấn chạy `EXPLAIN` (lấy `type`, `key`, `rows`) và `EXPLAIN ANALYZE` 5 lần, lấy **trung vị** thời gian thực của nút gốc,
   - chạy `indexes.sql`, rồi đo lại ở trạng thái **SAU**.
3. Thời gian là thời gian thực thi phía máy chủ do `EXPLAIN ANALYZE` báo, không gồm thời gian truyền mạng. Chạy trên máy khác thì con số tuyệt đối sẽ khác, nhưng tỷ lệ TRƯỚC/SAU và kế hoạch thực thi giữ nguyên.

## 2. Kết quả tổng hợp

| Mã | Truy vấn | Thời gian TRƯỚC (ms) | Thời gian SAU (ms) | Nhanh hơn |
|---|---|---:|---:|---:|
| P1 | Lượt đăng ký theo ngày/giờ trong Đợt 1 HK 20262 (Q07) | 42.10 | 8.45 | 5.0× |
| P2 | Báo cáo hủy đăng ký trong 2 tuần điều chỉnh HK 20261 | 22.10 | 0.22 | 100.0× |
| P3 | Nhật ký hệ thống mới nhất – 50 dòng từ đầu ngày 30/11 (A01) | 4.82 | 0.19 | 25.0× |
| P4 | Tiến độ nhập điểm theo tài khoản trong 7 ngày (UC16) | 54.20 | 0.70 | 77.9× |

| Mã | Chỉ mục thêm | Kế hoạch TRƯỚC | Kế hoạch SAU |
|---|---|---|---|
| P1 | `ix_dk_thoi_gian (thoi_gian_dang_ky, trang_thai, lop_hp_id)` | `ALL` – quét ~108k dòng | `range` – ~22,8k dòng, *Using index* (chỉ mục phủ) |
| P2 | `ix_dk_tt_huy (trang_thai, thoi_gian_huy)` | `ALL` – quét ~108k dòng | `range` – 203 dòng, *Using index* |
| P3 | `ix_audit_thoi_gian (thoi_gian)` | `ALL` + *Using filesort* (~17,6k dòng) | `range` + *Backward index scan*, dừng sau 50 dòng, hết filesort |
| P4 | `ix_kq_ngay_nhap (ngay_nhap_diem, nguoi_nhap_id)` | `index` – quét hết chỉ mục FK (~86,8k dòng) | `range` – ~2,1k dòng, *Using index* |

**Nhận xét:**
- Cả 4 truy vấn đều chuyển từ quét toàn bảng (hoặc toàn chỉ mục) sang **quét theo khoảng (range)**, và 3/4 dùng **chỉ mục phủ** (không đọc bảng gốc).
- P1 chỉ nhanh hơn khoảng 5 lần vì khoảng thời gian lọc (Đợt 1 HK 20262) vẫn chứa khoảng 21% lượt đăng ký; phần còn lại là chi phí GROUP BY.
- Trong lúc đo, mình đã **loại 2 ứng viên không chứng minh được lợi ích**:
  - Chỉ mục `(giang_vien_id, hoc_ky_id)` cho lịch dạy giảng viên: bảng `lop_hoc_phan` chỉ khoảng 2,5k dòng, nhanh hơn không đáng kể.
  - Lọc nhật ký 7 ngày trong đợt đăng ký: khoảng đó chứa khoảng 70% số dòng nên bộ tối ưu vẫn chọn quét chỉ mục cũ.

  Mỗi chỉ mục đều làm chậm `INSERT/UPDATE`, nên chỉ giữ chỉ mục có số đo.
- Các đường nóng của nghiệp vụ đăng ký đã có chỉ mục từ migration: `uq_dk_sv_lhp` (lượt đăng ký của 1 SV, BR07/BR09/BR10), `ix_dk_lhp_tt` (đếm sĩ số theo lớp), `uq_lhp_hp_hk_nhom` (lớp theo môn – học kỳ), `ix_lich_phong` (trùng phòng BR12). Vì vậy `fn_check_prerequisites`, `fn_has_time_conflict` và trigger chỉ đọc vài chục dòng mỗi lần gọi.

## 3. Chi tiết từng truy vấn (EXPLAIN / EXPLAIN ANALYZE)

### P1. Lượt đăng ký theo ngày/giờ trong Đợt 1 HK 20262 (Q07)

```sql
SELECT DATE(thoi_gian_dang_ky) AS ngay, HOUR(thoi_gian_dang_ky) AS gio, COUNT(*) AS so_luot FROM dang_ky WHERE thoi_gian_dang_ky BETWEEN '2026-11-25 08:00:00' AND '2026-11-30 23:59:59' AND trang_thai = 'DA_DANG_KY' GROUP BY ngay, gio;
```

**TRƯỚC** — EXPLAIN:

```
+----+-------------+---------+------------+------+---------------+------+---------+------+--------+----------+------------------------------+
| id | select_type | table   | partitions | type | possible_keys | key  | key_len | ref  | rows   | filtered | Extra                        |
+----+-------------+---------+------------+------+---------------+------+---------+------+--------+----------+------------------------------+
|  1 | SIMPLE      | dang_ky | NULL       | ALL  | NULL          | NULL | NULL    | NULL | 108145 |     1.11 | Using where; Using temporary |
+----+-------------+---------+------------+------+---------------+------+---------+------+--------+----------+------------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Table scan on <temporary>  (actual time=42..42.1 rows=123 loops=1)
    -> Aggregate using temporary table  (actual time=42..42 rows=123 loops=1)
        -> Filter: ((dang_ky.thoi_gian_dang_ky between '2026-11-25 08:00:00' and '2026-11-30 23:59:59') and (dang_ky.trang_thai = 'DA_DANG_KY'))  (cost=10935 rows=1201) (actual time=33.5..39.6 rows=12115 loops=1)
            -> Table scan on dang_ky  (cost=10935 rows=108145) (actual time=0.176..15.3 rows=107086 loops=1)
```

**SAU** — EXPLAIN:

```
+----+-------------+---------+------------+-------+------------------------------+-----------------+---------+------+-------+----------+-------------------------------------------+
| id | select_type | table   | partitions | type  | possible_keys                | key             | key_len | ref  | rows  | filtered | Extra                                     |
+----+-------------+---------+------------+-------+------------------------------+-----------------+---------+------+-------+----------+-------------------------------------------+
|  1 | SIMPLE      | dang_ky | NULL       | range | ix_dk_thoi_gian,ix_dk_tt_huy | ix_dk_thoi_gian | 47      | NULL | 22820 |    50.00 | Using where; Using index; Using temporary |
+----+-------------+---------+------------+-------+------------------------------+-----------------+---------+------+-------+----------+-------------------------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Table scan on <temporary>  (actual time=8.52..8.53 rows=123 loops=1)
    -> Aggregate using temporary table  (actual time=8.52..8.52 rows=123 loops=1)
        -> Filter: ((dang_ky.thoi_gian_dang_ky between '2026-11-25 08:00:00' and '2026-11-30 23:59:59') and (dang_ky.trang_thai = 'DA_DANG_KY'))  (cost=4729 rows=11410) (actual time=0.209..6.13 rows=12115 loops=1)
            -> Covering index range scan on dang_ky using ix_dk_thoi_gian over ('2026-11-25 08:00:00' <= thoi_gian_dang_ky <= '2026-11-30 23:59:59' AND trang_thai = 'DA_DANG_KY')  (cost=4729 rows=22820) (actual time=0.206..1.91 rows=12334 loops=1)
```


### P2. Báo cáo hủy đăng ký trong 2 tuần điều chỉnh HK 20261

```sql
SELECT DATE(thoi_gian_huy) AS ngay, COUNT(*) AS so_huy FROM dang_ky WHERE trang_thai = 'DA_HUY' AND thoi_gian_huy BETWEEN '2026-08-17 00:00:00' AND '2026-08-30 23:59:59' GROUP BY ngay;
```

**TRƯỚC** — EXPLAIN:

```
+----+-------------+---------+------------+------+---------------+------+---------+------+--------+----------+------------------------------+
| id | select_type | table   | partitions | type | possible_keys | key  | key_len | ref  | rows   | filtered | Extra                        |
+----+-------------+---------+------------+------+---------------+------+---------+------+--------+----------+------------------------------+
|  1 | SIMPLE      | dang_ky | NULL       | ALL  | NULL          | NULL | NULL    | NULL | 108145 |     1.11 | Using where; Using temporary |
+----+-------------+---------+------------+------+---------------+------+---------+------+--------+----------+------------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Table scan on <temporary>  (actual time=22.3..22.3 rows=14 loops=1)
    -> Aggregate using temporary table  (actual time=22.3..22.3 rows=14 loops=1)
        -> Filter: ((dang_ky.trang_thai = 'DA_HUY') and (dang_ky.thoi_gian_huy between '2026-08-17 00:00:00' and '2026-08-30 23:59:59'))  (cost=10935 rows=1201) (actual time=15.4..22.2 rows=203 loops=1)
            -> Table scan on dang_ky  (cost=10935 rows=108145) (actual time=0.165..15.1 rows=107086 loops=1)
```

**SAU** — EXPLAIN:

```
+----+-------------+---------+------------+-------+---------------+--------------+---------+------+------+----------+-------------------------------------------+
| id | select_type | table   | partitions | type  | possible_keys | key          | key_len | ref  | rows | filtered | Extra                                     |
+----+-------------+---------+------------+-------+---------------+--------------+---------+------+------+----------+-------------------------------------------+
|  1 | SIMPLE      | dang_ky | NULL       | range | ix_dk_tt_huy  | ix_dk_tt_huy | 48      | NULL |  203 |   100.00 | Using where; Using index; Using temporary |
+----+-------------+---------+------------+-------+---------------+--------------+---------+------+------+----------+-------------------------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Table scan on <temporary>  (actual time=0.28..0.281 rows=14 loops=1)
    -> Aggregate using temporary table  (actual time=0.279..0.279 rows=14 loops=1)
        -> Filter: ((dang_ky.trang_thai = 'DA_HUY') and (dang_ky.thoi_gian_huy between '2026-08-17 00:00:00' and '2026-08-30 23:59:59'))  (cost=43 rows=203) (actual time=0.0288..0.162 rows=203 loops=1)
            -> Covering index range scan on dang_ky using ix_dk_tt_huy over (trang_thai = 'DA_HUY' AND '2026-08-17 00:00:00' <= thoi_gian_huy <= '2026-08-30 23:59:59')  (cost=43 rows=203) (actual time=0.0267..0.076 rows=203 loops=1)
```


### P3. Nhật ký hệ thống mới nhất – 50 dòng từ đầu ngày 30/11 (A01)

```sql
SELECT audit_id, thoi_gian, tai_khoan_id, hanh_dong, bang_tac_dong, khoa_ban_ghi FROM audit_logs WHERE thoi_gian >= '2026-11-30 00:00:00' ORDER BY thoi_gian DESC LIMIT 50;
```

**TRƯỚC** — EXPLAIN:

```
+----+-------------+------------+------------+------+---------------+------+---------+------+-------+----------+-----------------------------+
| id | select_type | table      | partitions | type | possible_keys | key  | key_len | ref  | rows  | filtered | Extra                       |
+----+-------------+------------+------------+------+---------------+------+---------+------+-------+----------+-----------------------------+
|  1 | SIMPLE      | audit_logs | NULL       | ALL  | NULL          | NULL | NULL    | NULL | 17638 |    33.33 | Using where; Using filesort |
+----+-------------+------------+------------+------+---------------+------+---------+------+-------+----------+-----------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Limit: 50 row(s)  (cost=1820 rows=50) (actual time=4.82..4.82 rows=50 loops=1)
    -> Sort: audit_logs.thoi_gian DESC, limit input to 50 row(s) per chunk  (cost=1820 rows=17638) (actual time=4.81..4.82 rows=50 loops=1)
        -> Filter: (audit_logs.thoi_gian >= TIMESTAMP'2026-11-30 00:00:00')  (cost=1820 rows=17638) (actual time=3.98..4.52 rows=2063 loops=1)
            -> Table scan on audit_logs  (cost=1820 rows=17638) (actual time=0.095..3.77 rows=17341 loops=1)
```

**SAU** — EXPLAIN:

```
+----+-------------+------------+------------+-------+--------------------+--------------------+---------+------+------+----------+--------------------------------------------+
| id | select_type | table      | partitions | type  | possible_keys      | key                | key_len | ref  | rows | filtered | Extra                                      |
+----+-------------+------------+------------+-------+--------------------+--------------------+---------+------+------+----------+--------------------------------------------+
|  1 | SIMPLE      | audit_logs | NULL       | range | ix_audit_thoi_gian | ix_audit_thoi_gian | 7       | NULL | 2063 |   100.00 | Using index condition; Backward index scan |
+----+-------------+------------+------------+-------+--------------------+--------------------+---------+------+------+----------+--------------------------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Limit: 50 row(s)  (cost=929 rows=50) (actual time=0.18..0.187 rows=50 loops=1)
    -> Index range scan on audit_logs using ix_audit_thoi_gian over ('2026-11-30 00:00:00.000' <= thoi_gian) (reverse), with index condition: (audit_logs.thoi_gian >= TIMESTAMP'2026-11-30 00:00:00')  (cost=929 rows=2063) (actual time=0.18..0.184 rows=50 loops=1)
```


### P4. Tiến độ nhập điểm theo tài khoản trong 7 ngày (UC16)

```sql
SELECT nguoi_nhap_id, COUNT(*) AS so_dong_diem FROM ket_qua_hoc_tap WHERE ngay_nhap_diem >= '2026-11-23 00:00:00' GROUP BY nguoi_nhap_id;
```

**TRƯỚC** — EXPLAIN:

```
+----+-------------+-----------------+------------+-------+----------------------------------+----------------------------------+---------+------+-------+----------+-------------+
| id | select_type | table           | partitions | type  | possible_keys                    | key                              | key_len | ref  | rows  | filtered | Extra       |
+----+-------------+-----------------+------------+-------+----------------------------------+----------------------------------+---------+------+-------+----------+-------------+
|  1 | SIMPLE      | ket_qua_hoc_tap | NULL       | index | fk_ket_qua_hoc_tap_nguoi_nhap_id | fk_ket_qua_hoc_tap_nguoi_nhap_id | 5       | NULL | 86828 |    33.33 | Using where |
+----+-------------+-----------------+------------+-------+----------------------------------+----------------------------------+---------+------+-------+----------+-------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Group aggregate: count(0)  (cost=11649 rows=130) (actual time=8.23..72.4 rows=40 loops=1)
    -> Filter: (ket_qua_hoc_tap.ngay_nhap_diem >= TIMESTAMP'2026-11-23 00:00:00')  (cost=8755 rows=28940) (actual time=3.19..72.2 rows=2092 loops=1)
        -> Index scan on ket_qua_hoc_tap using fk_ket_qua_hoc_tap_nguoi_nhap_id  (cost=8755 rows=86828) (actual time=3.12..67.8 rows=86109 loops=1)
```

**SAU** — EXPLAIN:

```
+----+-------------+-----------------+------------+-------+--------------------------------------------------+-----------------+---------+------+------+----------+-------------------------------------------+
| id | select_type | table           | partitions | type  | possible_keys                                    | key             | key_len | ref  | rows | filtered | Extra                                     |
+----+-------------+-----------------+------------+-------+--------------------------------------------------+-----------------+---------+------+------+----------+-------------------------------------------+
|  1 | SIMPLE      | ket_qua_hoc_tap | NULL       | range | fk_ket_qua_hoc_tap_nguoi_nhap_id,ix_kq_ngay_nhap | ix_kq_ngay_nhap | 5       | NULL | 2092 |   100.00 | Using where; Using index; Using temporary |
+----+-------------+-----------------+------------+-------+--------------------------------------------------+-----------------+---------+------+------+----------+-------------------------------------------+
```

EXPLAIN ANALYZE (lần đo cuối):

```
-> Table scan on <temporary>  (actual time=0.688..0.691 rows=40 loops=1)
    -> Aggregate using temporary table  (actual time=0.687..0.687 rows=40 loops=1)
        -> Filter: (ket_qua_hoc_tap.ngay_nhap_diem >= TIMESTAMP'2026-11-23 00:00:00')  (cost=424 rows=2092) (actual time=0.0259..0.429 rows=2092 loops=1)
            -> Covering index range scan on ket_qua_hoc_tap using ix_kq_ngay_nhap over ('2026-11-23 00:00:00' <= ngay_nhap_diem)  (cost=424 rows=2092) (actual time=0.0251..0.299 rows=2092 loops=1)
```


## 4. Kịch bản kiểm thử đồng thời: 50 sinh viên tranh 1 chỗ

**Script:** `database/performance/concurrency_test_50.py`
- Mỗi sinh viên dùng **1 kết nối riêng** bằng tài khoản ứng dụng `app_rw`.
- 50 luồng chờ ở cùng một barrier rồi gọi `sp_register_course` **đồng loạt**.

**Cơ chế chống bán vượt chỗ (BR08):**
1. `sp_register_course` mở giao dịch (READ COMMITTED) và khóa dòng `sinh_vien`, rồi dòng `lop_hoc_phan`, bằng `SELECT ... FOR UPDATE`. Thứ tự khóa cố định (sinh_vien → lop_hoc_phan → dang_ky) giống `sp_drop_course`, nên không phát sinh deadlock.
2. Các giao dịch tranh cùng lớp **xếp hàng** tại khóa dòng lớp. Giao dịch đầu tiên thấy `si_so_hien_tai < si_so_toi_da` thì chèn `dang_ky`. Trigger `trg_dk_ai` tăng bộ đếm trong **cùng giao dịch**, rồi `COMMIT`.
3. Các giao dịch sau đọc bộ đếm mới (dưới khóa) và nhận `LOI_BR08_HET_CHO`. Lớp phòng thủ cuối là CHECK `si_so_hien_tai <= si_so_toi_da` cùng trigger `trg_dk_bi`.
4. **Chống gửi lặp (BR16):** khóa dòng sinh viên tuần tự hóa các yêu cầu của cùng một sinh viên, nên yêu cầu thứ 2 trở đi thấy `idempotency_key` đã tồn tại và trả `DA_XU_LY`.

**Kết quả chạy thực tế** (bộ 100k, MySQL 8.0.46):

```
Chuẩn bị: lớp thử 2480 còn 1 chỗ; lớp 2481 có 10 chỗ; 50 + 50 SV K2026 đủ điều kiện.

K1 – 50 SV tranh 1 chỗ cuối cùng
  Kết quả  : {'LOI_BR08_HET_CHO': 49, 'THANH_CONG': 1}
  Mong đợi : {'THANH_CONG': 1, 'LOI_BR08_HET_CHO': 49}
  Lớp      : sức chứa=40, si_so_hien_tai=40, đếm DA_DANG_KY=40
  Thời gian: tổng 566 ms · trung vị 251.5 ms · p95 335.6 ms · max 346.0 ms
  => PASS

K2 – 50 SV tranh lớp 10 chỗ
  Kết quả  : {'LOI_BR08_HET_CHO': 40, 'THANH_CONG': 10}
  Mong đợi : {'THANH_CONG': 10, 'LOI_BR08_HET_CHO': 40}
  Lớp      : sức chứa=10, si_so_hien_tai=10, đếm DA_DANG_KY=10
  Thời gian: tổng 451 ms · trung vị 157.9 ms · p95 233.7 ms · max 242.9 ms
  => PASS

K3 – 1 SV gửi lặp 20 lần cùng Idempotency-Key
  Kết quả  : {'DA_XU_LY': 19, 'THANH_CONG': 1}
  Mong đợi : {'THANH_CONG': 1, 'DA_XU_LY': 19}
  Lớp      : sức chứa=40, si_so_hien_tai=1, đếm DA_DANG_KY=1
  Thời gian: tổng 112 ms · trung vị 25.8 ms · p95 31.2 ms · max 32.9 ms
  => PASS
  Số dòng dang_ky mang khóa này: 1 (mong đợi 1)

K4 – 1 SV gửi 10 yêu cầu hủy cùng lúc
  Kết quả  : {'DA_XU_LY': 9, 'THANH_CONG': 1}
  Mong đợi : {'THANH_CONG': 1, 'DA_XU_LY': 9}
  Lớp      : sức chứa=40, si_so_hien_tai=0, đếm DA_DANG_KY=0
  Thời gian: tổng 52 ms · trung vị 8.3 ms · p95 11.7 ms · max 11.8 ms
  => PASS

Đối soát toàn CSDL: số lớp lệch bộ đếm sĩ số = 0

TỔNG KẾT: TẤT CẢ PASS
```

| Kịch bản | Mong đợi | Thực tế | Kết luận |
|---|---|---|---|
| K1 – 50 SV tranh 1 chỗ | 1 thành công, 49 hết chỗ | 1 / 49, sĩ số 40/40 khớp số đếm | PASS – không bán vượt, không deadlock |
| K2 – 50 SV tranh 10 chỗ | 10 / 40 | 10 / 40, sĩ số 10/10 | PASS |
| K3 – 1 SV gửi lặp 20 lần cùng Idempotency-Key | 1 thành công, 19 `DA_XU_LY`, 1 dòng | đúng như mong đợi | PASS (BR16) |
| K4 – 1 SV gửi 10 lệnh hủy cùng lúc | 1 thành công, 9 `DA_XU_LY`, sĩ số giảm đúng 1 | đúng như mong đợi | PASS (BR11) |

Toàn bộ 50 yêu cầu của K1 hoàn tất trong khoảng 0,6 giây; độ trễ p95 khoảng 0,34 giây với 2 vCPU.

## 5. Chạy lại

```bash
pip install pymysql
# CSDL thử đã nạp 01 + 04_seed_100k + programmability + security
MYSQL_PWD=<mk db_migrator> python database/performance/run_explain_benchmark.py -u db_migrator -H 127.0.0.1
DB_MIGRATOR_PASSWORD=... DB_APP_PASSWORD=... python database/performance/concurrency_test_50.py
```

Script kiểm thử đồng thời tạo lớp thử `ML1004-20262-97..99` và các lượt đăng ký thật. Do BR17 không cho xóa, hãy nạp lại `04_seed_100k.sql` sau khi chạy.
