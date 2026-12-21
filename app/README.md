# Ứng dụng Java

Ứng dụng Java 21 dùng JDBC kết nối MySQL, tích hợp các service đăng ký hiện có và cung cấp giao diện desktop Swing cho sinh viên.

## Cấu hình

1. Cài Java 21 và Maven.
2. Tạo `.env` ở thư mục gốc từ `.env.example`, sau đó điền thông tin MySQL cục bộ. Có thể đặt biến môi trường để ghi đè cấu hình `.env`.
3. Khởi tạo MySQL và các bảng, seed, routine, view, grants theo hướng dẫn tại `database/README.md`.
4. Chạy ứng dụng từ thư mục `app`:

```shell
mvn test
mvn exec:java
```

`Database` dùng MySQL `DataSource`, đọc cấu hình từ environment/system properties hoặc `.env` ở thư mục hiện hành hay tối đa hai thư mục cha.

Có thể mở `app/pom.xml` trực tiếp trong NetBeans làm Maven project. Chọn `vn.utt.dkhp.DkhpApplication` làm Main Class hoặc chạy mục tiêu `exec:java`.

Tài khoản demo từ `database/seed/02_seed_demo.sql`: `2401010001` / `123456`. Nếu dùng bộ seed khác, dùng tài khoản sinh viên có trong bộ dữ liệu đó. Giao diện hiện thực các luồng tra cứu lớp mở, đăng ký/hủy lớp và xem lịch sử của sinh viên; màn hình nghiệp vụ cho quản trị, phòng đào tạo và giảng viên chưa được triển khai.

## Thành phần

- `Database`: mở kết nối JDBC bằng tài khoản ứng dụng, không ghi thông tin xác thực vào mã nguồn.
- `AuthenticationService`: xác thực hash BCrypt trong `tai_khoan`, chặn tài khoản bị khóa và cập nhật lần đăng nhập gần nhất.
- `AcademicReadService`: tra cứu lớp đang mở trong CTĐT, xem thời khóa biểu từ `v_thoi_khoa_bieu` và lịch sử đăng ký; chỉ cho sinh viên xem dữ liệu của chính mình.
- `CourseRegistrationService`: kiểm soát vai trò và gọi `sp_register_course` / `sp_drop_course`. Các điều kiện học vụ, giao dịch, chống gửi lặp và kiểm tra quyền ở cấp dữ liệu do stored procedure thực hiện. Lỗi deadlock/lock-wait-timeout được thử lại tối đa ba lần; yêu cầu đăng ký giữ nguyên UUID idempotency qua các lần thử.
- `ProcedureResult`: trả lại mã kết quả/thông báo nghiệp vụ từ stored procedure; `DA_XU_LY` được xem là xử lý thành công không lặp tác dụng.
- `DkhpApplication` / `ui`: đăng nhập BCrypt, tra cứu lớp theo học kỳ/từ khóa, hiển thị tín chỉ/sĩ số/lịch/điều kiện còn thiếu/trùng lịch, đăng ký bằng stored procedure, hủy đăng ký, xem thời khóa biểu và lịch sử. Tác vụ JDBC chạy nền để không chặn Swing Event Dispatch Thread.

Các truy vấn được phân công cho Backend Java nằm trong `database/queries.sql` (Q05, Q08, Q12, Q13), theo yêu cầu của nhóm. Q12/Q13 gọi stored procedure thay vì tự sửa bảng đăng ký để giữ nguyên transaction, phân quyền và idempotency.

Ví dụ đăng ký lớp từ phần giao diện:

```java
var service = new CourseRegistrationService(new JdbcCourseRegistrationRepository());
var result = service.register(userSession, userSession.studentId(), sectionId, requestId);
```

`requestId` là UUID ổn định cho cùng một yêu cầu đăng ký và cần được giữ lại nếu giao diện thử gửi lại do timeout.

## Kiểm thử tích hợp

`mvn test` chạy unit tests hiện có và `MysqlIntegrationTest`. Testcontainers tự dựng MySQL 8.0, nạp migration, seed demo, routines, views, triggers, indexes và grants trước khi kiểm tra đăng nhập, tra cứu, thời khóa biểu, quyền xem dữ liệu, đăng ký, idempotency và hủy lặp. Cần Docker đang chạy; integration test tự bỏ qua nếu Docker không khả dụng. Bộ kịch bản T01–T20 và luồng demo thủ công ở `docs/ta-duc-anh/README.md`.


## API Java / Hibernate (bổ sung yêu cầu ORM & OpenAPI)

Giao diện Swing và main class mặc định vẫn giữ nguyên. Muốn chạy API local cùng MySQL đã khởi tạo:

```sh
mvn -B compile exec:java -Dexec.mainClass=vn.utt.dkhp.api.ApiServer
```

OpenAPI: `http://127.0.0.1:8080/openapi.json`. Dùng tài khoản SINH_VIEN demo, không công khai API trên Internet. Chi tiết và hướng dẫn Compose mới: [Bổ sung yêu cầu bắt buộc](../docs/quynh-anh/bo-sung-yeu-cau-bat-buoc.md).

