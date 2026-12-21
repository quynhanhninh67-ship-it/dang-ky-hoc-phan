# DT04 — Tích hợp giao diện 4 vai trò

Bản cập nhật dành cho nhánh `ducanh-14-ta-duc-anh-ui-testing` (PR #34) sau khi tích hợp PR #39 và xử lý xung đột README. Dữ liệu và thao tác kiểm thử chỉ sử dụng CSDL demo.

## Nội dung tích hợp

- Giữ nguyên màn hình đăng ký, lịch sử, thời khóa biểu và bảng điểm sinh viên đã diễn tập trên PR #37; đưa mã nguồn, hai bộ unit test và tám ảnh minh chứng sang một nhánh thống nhất.
- Đăng nhập điều hướng theo vai trò của tài khoản xác thực trong MySQL.
- Giảng viên: lớp phụ trách, danh sách sinh viên, nhập/sửa điểm chưa công bố, công bố điểm.
- Phòng đào tạo: danh mục khoa, bộ môn, ngành, chương trình đào tạo, học phần, môn điều kiện, học kỳ và đợt đăng ký, phòng, giảng viên, lớp hành chính, sinh viên/hồ sơ, lớp học phần, lịch, khóa/gỡ khóa, điều chỉnh điểm có lý do, chốt học kỳ, thống kê lớp và GPA.
- Quản trị: tạo/sửa/khóa tài khoản và phân quyền, tra ID sinh viên/giảng viên, thống kê lớp, GPA, nhật ký (không hiển thị mật khẩu hoặc hash tài khoản).
- Bổ sung thủ tục `sp_set_term_phase` và trigger nhật ký tài khoản. Các thủ tục đăng ký/hủy/công bố/điều chỉnh/chốt kỳ cũ không thay đổi.
- Giữ 21 integration test cũ; bổ sung 8 ca kiểm thử quyền, CRUD phòng, chuyển kỳ, quản trị tài khoản và luồng giảng viên → phòng đào tạo (tổng 29).
- Không thay đổi `database/queries.sql` vì PR #34 đã chứa Q01–Q20.

## Cài đặt trên CSDL demo đã có

1. Sao lưu dữ liệu demo nếu cần. Mở MySQL Workbench bằng tài khoản quản trị CSDL cục bộ, chạy **toàn bộ** `database/programmability/triggers.sql` và `database/programmability/procedures.sql` mới để cập nhật trigger/thủ tục. Hai script này tạo lại đối tượng lập trình, không DROP/TRUNCATE bảng. Không chạy lại migration hoặc seed trên CSDL có dữ liệu cần giữ.
2. Giữ cấu hình `.env` cũ (không đưa file bí mật lên GitHub). Mở project Maven `app/pom.xml` trong NetBeans bằng JDK 21, hoặc chạy `mvn exec:java` trong app.
3. Đăng nhập các tài khoản seed demo sau (mật khẩu demo mặc định trong seed là `123456`):
   - Sinh viên: `2401010001`;
   - Giảng viên: `gv0001`;
   - Phòng đào tạo: `phongdaotao`;
   - Quản trị viên: `admin`.
4. Với các biểu mẫu cần ID khóa ngoại, xem ID trong bảng danh mục tương ứng. Ngày nhập theo YYYY-MM-DD; ngày giờ nhập theo YYYY-MM-DD HH:MM:SS. Danh mục có dữ liệu lịch sử thì vô hiệu hóa bằng trạng thái, không xóa vật lý.
5. Kiểm thử bằng tài khoản demo: chuyển qua từng vai trò; thử lọc/tải danh sách; chỉ thực hiện ghi trên dữ liệu thử; kiểm tra quản trị không sửa/khóa chính tài khoản đang đăng nhập, giảng viên không sửa điểm lớp đã công bố, phòng đào tạo điều chỉnh điểm có lý do qua procedure.

## Giới hạn và tình trạng kiểm thử

Giao diện sử dụng Java Swing/JDBC theo stack hiện tại, không phải ORM hay API Web. Phân quyền nghiệp vụ kiểm tra qua UserSession và kiểm tra lại tài khoản trong MySQL; mô hình kết nối app_rw dùng chung kế thừa kiến trúc hiện tại, không phải cơ chế cô lập người dùng DB riêng biệt. Không sử dụng dữ liệu thật.

ID được nhập từ các trang danh mục. Để tránh tạo trùng lịch của sinh viên, việc sửa lịch lớp đã có sinh viên đăng ký bị chặn; chỉnh thông tin học kỳ và đợt đăng ký giới hạn ở giai đoạn chuẩn bị. Không hỗ trợ mở lại học kỳ đã chốt hoặc xóa vật lý lịch sử. Các trang thống kê hiện hiển thị dữ liệu dạng bảng có tìm kiếm; chưa có xuất báo cáo.

21 ca cũ đã được GitHub Actions xác nhận PASS trước khi thêm giao diện mới. Bản mới đã kiểm tra biên dịch phần Java với stub phụ thuộc (không thay thế chạy Maven/MySQL thật). 8 ca bổ sung và giao diện mới cần chạy thực tế trên MySQL trước khi báo cáo hoàn thành.

## Kiểm thử trên GitHub Actions (không cần Docker trên máy cá nhân)

Tệp `.github/workflows/testcontainers.yml` cần cập nhật điều kiện kiểm tra số lượng từ `tests="21"` thành `tests="29"`. Kiểm tra GitHub Actions của commit mới: Maven phải BUILD SUCCESS, 29 tests, 0 failures, 0 errors, 0 skipped. Nếu lỗi, đọc log thực tế rồi sửa; không bỏ qua ca lỗi.

## Tích hợp GitHub

Upload thư mục app, database, docs từ gói bản cập nhật vào **gốc nhánh ducanh-14-ta-duc-anh-ui-testing**, không upload tên thư mục bọc ngoài hoặc thư mục target. Tệp workflow ẩn có thể không upload qua kéo thả trên web; sửa bằng trình biên tập GitHub như hướng dẫn ở trên. So sánh Files changed và yêu cầu review lại PR #34 sau khi kiểm thử. PR #37 và #38 chỉ đóng sau khi xác minh phần cần giữ đã có trong PR #34.
