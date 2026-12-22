# DT04 — bổ sung theo yêu cầu slide 10–12

## 1. GROUP BY + HAVING (slide 11)
Q21 trong `database/queries.sql`: phòng đào tạo tìm lớp đã đạt sĩ số tối thiểu dựa trên số lượt đăng ký còn hiệu lực, JOIN 4 bảng, LEFT JOIN giữ lớp chưa có đăng ký, GROUP BY gom theo lớp, HAVING lọc COUNT sau tổng hợp. Ca test mới chạy đúng truy vấn Q21 và đối chiếu với truy vấn con tương quan độc lập. Không thay đổi Q01–Q20.

## 2. Tái hiện và sửa lỗi đồng thời (slide 12)
Ca test `reproducesLostUpdateAndPreventsItWithRowLock` chạy thật trên MySQL Testcontainers với 2 kết nối SQL cùng lúc. Bảng ci_race_* chỉ dùng trong container kiểm thử, mô phỏng đúng vấn đề bộ đếm sĩ số; không phải bảng nghiệp vụ và được dọn sau test.

- Trước sửa: sức chứa 1, hai phiên READ COMMITTED cùng đọc bộ đếm 0 trước khi phiên nào ghi. Cả hai cùng chèn lượt đăng ký và ghi giá trị cũ + 1. Bộ đếm vẫn 1 nhưng số đăng ký thật 2: lost update và vượt sức chứa.
- Sau sửa: dữ liệu thử được đặt lại; hai kết nối bắt đầu đồng thời, đọc bộ đếm bằng SELECT ... FOR UPDATE, ghi và COMMIT trong cùng giao dịch. Phiên đến sau đọc giá trị mới và từ chối khi đầy.
- Kỳ vọng: trước 2 lượt/1 chỗ; sau đúng 1 lượt/1 chỗ, 1 từ chối. Assertion kiểm tra cả bộ đếm lẫn số bản ghi thật.
- Kịch bản 50 sinh viên tranh 1 chỗ trên hệ thống thật dùng sp_register_course: minh chứng riêng đã có trong `database/performance/explain_benchmark.md` và `concurrency_test_50.py`. Không đánh đồng hai phiên thí nghiệm với bài test 50 sinh viên.

## 3. Công cụ migration (slide 10)
Flyway 10.20.1 (Java API, flyway-core + flyway-mysql). V1__create_schema.sql giữ nguyên các định nghĩa CREATE TABLE của Hoàng Anh, bỏ DROP/CREATE DATABASE/USE và câu đếm bảng ở cuối. Không thay đổi ERD hay chuẩn hóa. Flyway lưu checksum/version vào flyway_schema_history, chỉ tạo 20 bảng nghiệp vụ trên schema mới. Không tự baseline, không clean. Kiểm thử khởi tạo schema qua Flyway, validate, chạy migrate lần hai phải không áp dụng lại; sau đó mới seed/routines/roles. Demo Compose tiếp tục dùng init tự động khi volume mới; không chạy script DROP trên CSDL đang sử dụng.

## 4. Bằng chứng cần lưu
Trong GitHub Actions, mở job integration-test:
- PASS Flyway: V1 applied ... 20 business tables; rerun applied 0 migrations
- PASS Q21 GROUP BY + HAVING
- BEFORE (no lock) và AFTER (SELECT FOR UPDATE + READ COMMITTED)
- 33/33 ca kiểm thử nếu workflow xác nhận thành công, 0 failures/errors/skipped.
Job clean-deploy-restore vẫn kiểm tra Compose, OpenAPI, sao lưu/khôi phục.

**Trạng thái:** mã bổ sung đã chuẩn bị; không ghi số liệu mới là kết quả thực tế trước khi GitHub Actions chạy thành công. Thành viên nhóm review trước khi merge. Khai báo việc sử dụng AI trong phụ lục báo cáo, giữ nguyên phần thiết kế và tài liệu của nhóm.
