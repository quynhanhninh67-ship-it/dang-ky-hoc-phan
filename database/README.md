Thư mục chứa script SQL, stored procedure, function, trigger, view, phân quyền, truy vấn và sao lưu/phục hồi của hệ thống.

Các truy vấn Backend Java Q05, Q08, Q12, Q13 được bổ sung trong `database/queries.sql`.

## Dựng mới tự động với Docker Compose

```bash
docker compose up --build -d
```

Compose mới tự khởi tạo migration, seed demo và toàn bộ programmability/index/roles khi volume trống; khởi động API Java/Hibernate sau khi DB sẵn sàng. **Không chạy lại thủ công migration/seed nếu DB đang dùng hoặc đã được Compose khởi tạo.** Xem `docs/quynh-anh/bo-sung-yeu-cau-bat-buoc.md`.

## Flyway migration có kiểm soát phiên bản

`database/migrations/flyway/V1__create_schema.sql` đóng băng đúng 20 bảng nghiệp vụ từ DDL gốc của nhóm, bỏ phần DROP bảng. Kiểm thử tích hợp khởi tạo MySQL mới bằng Flyway 10.20.1, kiểm tra checksum, đúng 20 bảng và chạy lại không áp dụng migration lần hai. Bảng `flyway_schema_history` là metadata của công cụ, không phải bảng nghiệp vụ. Sau migration, test nạp seed và các routine gốc. Compose giữ cơ chế init volume mới đã kiểm thử; không áp dụng Flyway V1 lên CSDL đã có dữ liệu. Xem `docs/quynh-anh/hoan-tat-minh-chung.md`.

## Thứ tự chạy thủ công (chỉ MySQL 8 cài sẵn, CSDL mới hoặc DB thử riêng)

```bash
mysql -u root -p --default-character-set=utf8mb4 < database/migrations/01_create_tables_mysql.sql                  # 20 bảng
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/02_seed_demo.sql                   # hoặc 03 / 04
for f in functions views triggers procedures; do
  mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/programmability/$f.sql
done
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/performance/indexes.sql
mysql -u root -p --default-character-set=utf8mb4 < database/security/roles_and_grants.sql                           # app_rw, reporting_ro, …
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan -t < database/queries.sql
```

| Thư mục | Người phụ trách | Nội dung |
|---|---|---|
| `migrations/`, `seed/`, `queries.sql` (Q01, Q02, Q06, Q20) | Nguyễn Hoàng Anh | Lược đồ 20 bảng, dữ liệu mẫu |
| `programmability/` | Lê Duy Anh | 4 function, 6 stored procedure, 25 trigger, 7 view + bộ kiểm thử 49 ca (xem `programmability/README.md`) |
| `security/` | Lê Duy Anh | Vai trò & phân quyền `db_migrator`, `app_rw`, `reporting_ro`, `db_backup` + kiểm thử 28 ca |
| `performance/` | Lê Duy Anh | Chỉ mục, EXPLAIN / EXPLAIN ANALYZE trước – sau, test 50 SV tranh 1 chỗ (`explain_benchmark.md`) |
| `backup/` | Lê Duy Anh | Sao lưu / phục hồi mysqldump, kiểm chứng khớp 100% (`backup/README.md`) |
| `queries.sql` (Q07, Q09, Q10, Q18) | Lê Duy Anh | Thống kê đợt đăng ký, SV bị khóa, lịch sử sửa điểm (JSON), chuỗi tiên quyết đệ quy |

## Lược đồ, dữ liệu mẫu và truy vấn (phần của Nguyễn Hoàng Anh)

| Đường dẫn | Nội dung |
|---|---|
| `migrations/01_create_tables_mysql.sql` | Tạo CSDL `dang_ky_hoc_phan` và 20 bảng (PK, FK, UNIQUE, CHECK, NOT NULL, DEFAULT, INDEX, utf8mb4) |
| `seed/02_seed_demo.sql` | Bộ demo diễn tập, có kịch bản ghi ở đầu file |
| `seed/03_seed_10k.sql` | Bộ chuẩn, ≥ 10.000 lượt đăng ký |
| `seed/04_seed_100k.sql` | Bộ hiệu năng, ≥ 100.000 lượt đăng ký |
| `seed/generator/` | Script Python sinh migration, seed và tài liệu (`schema.py` là nguồn duy nhất) |
| `queries.sql` | Truy vấn Q01–Q21 (phần Hoàng Anh: Q01, Q02, Q06, Q20) |

Tài liệu thiết kế (ERD, chuẩn hóa 3NF, từ điển dữ liệu) nằm ở `docs/hoang-anh/`.

### Yêu cầu
MySQL **8.0.16 trở lên** (`docker-compose.yml` của nhóm dùng `mysql:8.0`): cần để CHECK được thực thi, có CTE, hàm cửa sổ, LATERAL và JSON. Bộ ký tự `utf8mb4`, collation `utf8mb4_unicode_ci`.

> Không dùng MariaDB của XAMPP: MariaDB không hỗ trợ `REGEXP_LIKE(..., 'c')` và `LATERAL`.

### Chạy nhanh

```bash
# Mở MySQL 8 cài sẵn. Chỉ chạy trên DB mới hoặc DB kiểm thử riêng.

# 1. Tạo 20 bảng (chạy lại nhiều lần được, tự DROP bảng cũ)
mysql -u root -p --default-character-set=utf8mb4 < database/migrations/01_create_tables_mysql.sql

# 2. Nạp MỘT trong ba bộ dữ liệu (mỗi bộ tự TRUNCATE rồi nạp lại)
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/02_seed_demo.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/03_seed_10k.sql
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/04_seed_100k.sql

# 3. Chạy truy vấn
mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan -t < database/queries.sql
```

Dùng MySQL Workbench: File → Open SQL Script → chạy cả file. File 100k nên chạy bằng dòng lệnh.

### Các bộ dữ liệu (đã chạy thử trên MySQL 8.0)

| Bộ | Lượt đăng ký (còn hiệu lực) | Sinh viên | Lớp HP | Kết quả | audit_logs | Nạp |
|---|---:|---:|---:|---:|---:|---:|
| `02_seed_demo.sql` | 966 (935) | 36 | 94 | 780 | 223 | < 1 giây |
| `03_seed_10k.sql` | 11.378 (11.079) | 448 | 461 | 9.188 | 1.949 | ~1 giây |
| `04_seed_100k.sql` | **107.086 (104.042)** | 4.224 | 2.479 | 86.109 | 17.341 | ~4 giây |

Đặc điểm dữ liệu:
- Tiếng Việt có dấu: họ tên, 34 tỉnh/thành sau sắp xếp 2025, tên học phần thật.
- 8 ngành, 4 khóa (K2023 → K2026), học theo CTĐT qua 8 học kỳ. Mốc giả lập là **30/11/2026**: HK `20261` đang học (điểm chưa công bố), HK `20262` đang mở đăng ký theo đợt của từng khóa.
- Có trượt môn và học lại, hủy đăng ký trước hạn, bảo lưu, thôi học, khóa và gỡ khóa đăng ký (`student_holds`), sửa điểm sau công bố có lý do (`audit_logs`).
- Đã kiểm tra tự động trên bộ 100k:
  - **0** trùng phòng (BR12), **0** trùng lịch giảng viên (BR12), **0** trùng lịch sinh viên (BR09)
  - **0** đăng ký trùng môn cùng kỳ (BR07), **0** đăng ký sai đợt hoặc sai khóa (BR03)
  - **0** hủy quá hạn (BR11), **0** đăng ký khi đang bị khóa (BR04)
  - **0** lệch giữa `si_so_hien_tai` và số đếm thực tế (BR08)

Tài khoản mẫu, mật khẩu đều là `123456`:
- `admin` (quản trị)
- `phongdaotao` (phòng đào tạo)
- `gv0001`… (giảng viên)
- sinh viên đăng nhập bằng mã SV.

### Truy vấn Q01, Q02, Q06, Q20

Thời gian đo trên bộ 100k:

| Câu | Nội dung | Kỹ thuật chính | 100k |
|---|---|---|---:|
| Q01 | Tình hình lấp đầy lớp đang mở đăng ký, đối soát sĩ số (BR08) | CTE gom trước khi JOIN, đếm có điều kiện, LEFT JOIN, GROUP_CONCAT tương quan, CASE | 0,04 giây |
| Q02 | Thời khóa biểu cá nhân (UC14) | JOIN 8 bảng qua thực thể yếu, CTE + CROSS JOIN, LATERAL, hàm thời gian | 0,01 giây |
| Q06 | Rà soát đăng ký vi phạm tiên quyết / học trước / song hành (BR06) | Chuỗi CTE, MAX(CASE), anti-join, NOT EXISTS tương quan | 0,5 giây |
| Q20 | Top 3 GPA thang 4 theo lớp hành chính (BR15) | 5 CTE, ROW_NUMBER, DENSE_RANK, AVG/COUNT OVER | 0,3 giây |

Truy vấn của Lê Duy Anh (đo trên bộ 100k đã chạy `performance/indexes.sql`):

| Câu | Nội dung | Kỹ thuật chính | 100k |
|---|---|---|---:|
| Q07 | Lượt đăng ký theo ngày × khóa trong đợt, giờ cao điểm | GROUP BY … WITH ROLLUP + GROUPING(), ROW_NUMBER, SUM() OVER, chỉ mục phủ | 0,06 giây |
| Q09 | SV đang bị khóa đăng ký và số TC bắt buộc bỏ lỡ (UC10, BR04) | Điều kiện hiệu lực theo thời gian, truy vấn con tương quan, COUNT() OVER | 0,02 giây |
| Q10 | Lịch sử sửa điểm sau công bố (UC19, BR14) | Hàm JSON `->>`, CAST, join khóa chuỗi, COUNT() OVER | 0,01 giây |
| Q18 | Chuỗi học phần điều kiện đệ quy + tình trạng SV (BR06) | WITH RECURSIVE, đường đi, chặn vòng lặp, view `v_bang_diem` | 0,2 giây |

### Sinh lại

Cần Python 3.10+. Random seed cố định, nên chạy lại ra đúng file cũ.
Mỗi file seed bật `SET @ctx_nap_du_lieu = 1` ở đầu (và tắt ở cuối) để nạp lại được kể cả khi trigger đã tồn tại.

```bash
cd database/seed/generator
python gen_migration.py        # migration từ schema.py
python gen_seed.py all         # hoặc: demo | 10k | 100k
python gen_docs.py             # ERD + từ điển dữ liệu (cần Graphviz, openpyxl, pypdf)
```

