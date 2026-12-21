# Hệ thống Đăng ký Học phần (Đề tài DT04)

- **Học phần:** Đồ án Cơ sở dữ liệu (Hệ đào tạo Đại học chính quy — Lớp 75DCHT22)
- **Đơn vị đào tạo:** Bộ môn Hệ thống thông tin – Khoa Công nghệ thông tin, Trường Đại học Công nghệ Giao thông Vận tải (UTT)
- **Giảng viên hướng dẫn:** Thầy Trần Đức Thắng
- **Kho lưu trữ mã nguồn:** https://github.com/quynhanhninh67-ship-it/dang-ky-hoc-phan.git

## Thành viên nhóm (05 người)
1. **Ninh Quỳnh Anh** — Trưởng nhóm / Phân tích nghiệp vụ (BA)
2. **Nguyễn Hoàng Anh** — Thiết kế Cơ sở dữ liệu (DB Architect)
3. **Lê Duy Anh** — Lập trình CSDL & Quản trị (DBA)
4. **Hà Đức Anh** — Phát triển Backend & Tích hợp hệ thống (Java)
5. **Tạ Đức Anh** — Phát triển Giao diện & Kiểm thử (Java Swing / Kiểm thử)

## Kiến trúc & Công nghệ
- **Cơ sở dữ liệu:** MySQL (`utf8mb4`), thiết kế đạt chuẩn 3NF (20 bảng), Stored Procedure, Function, Trigger, View (có view phân quyền), Index, phân quyền vai trò (`db_migrator`, `app_rw`, `reporting_ro`) và sao lưu/phục hồi bằng `mysqldump`.
- **Ứng dụng & giao diện:** Java / JDBC / DAO / Service và giao diện desktop Java Swing trên NetBeans.
- **Kiểm thử & triển khai:** Kiểm thử tích hợp/tự động với MySQL, `docker-compose.yml` và `.env.example`.

## Chạy giao diện Java

Sau khi khởi tạo MySQL, seed và routines theo `database/README.md`, tạo `.env` từ `.env.example` rồi chạy:

```shell
cd app
mvn test
mvn exec:java
```

`app/pom.xml` có thể mở trực tiếp bằng NetBeans dưới dạng Maven project. Bộ kiểm thử Testcontainers cần Docker đang chạy. Tài khoản demo và hướng dẫn diễn tập T01–T20: [`docs/ta-duc-anh/README.md`](docs/ta-duc-anh/README.md).

## API ORM, OpenAPI và triển khai tự động (slide 12)

Phần bổ sung dùng Java/Hibernate trên chính CSDL MySQL hiện có (Swing giữ nguyên). Để dựng **môi trường mới có Docker**, chạy `docker compose up --build -d` để tự chạy migration, seed, routine và API. Tài liệu OpenAPI: `app/src/main/resources/openapi.json`, hoặc `http://127.0.0.1:8080/openapi.json` khi API chạy. Không chạy migration/seed phá hủy dữ liệu cũ sau khi Compose đã tự khởi tạo. Xem [hướng dẫn chức năng ORM/API, triển khai và phục hồi](docs/quynh-anh/bo-sung-yeu-cau-bat-buoc.md).

## Cấu trúc thư mục
```text
dang-ky-hoc-phan/
├── app/                   # Java backend, Swing UI và kiểm thử Maven/Testcontainers
├── database/              # Migration, SQL, thủ tục, hàm, trigger, view, seed, backup
├── docs/                  # Đặc tả, ERD, từ điển dữ liệu, báo cáo, slide, kiểm thử
├── tests/
│   └── testcontainers/      # Điểm mở rộng cho kiểm thử ngoài module Java
├── .env.example           # Mẫu biến môi trường kết nối CSDL (không chứa bí mật thật)
├── docker-compose.yml     # Dựng MySQL và Java API
├── CONTRIBUTING.md        # Quy định làm việc trên nhánh, PR & review chéo
└── README.md              # Tổng quan dự án và hướng dẫn khởi tạo nhanh


## Minh chứng bổ sung yêu cầu bắt buộc

[Xem Q21 GROUP BY + HAVING, Flyway migration và kiểm thử lỗi đồng thời trước/sau](docs/quynh-anh/hoan-tat-minh-chung.md). Kiểm thử Flyway sử dụng schema MySQL mới, không áp dụng lên database đang sử dụng.
