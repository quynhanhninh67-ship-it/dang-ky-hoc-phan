# Giao diện và kiểm thử — Tạ Đức Anh

Tài liệu hiện có phân công giao diện Swing, Testcontainers, truy vấn Q14/Q15/Q17/Q19 và T01–T20; không có đặc tả riêng cho từng T-case hay video demo. Các kịch bản dưới đây được lập từ use case và quy tắc `UC11–UC14`, `UC18`, `BR01`, `BR03–BR11`, `BR14`, `BR16` trong `docs/dac-ta-nghiep-vu.md`, cùng dữ liệu demo và test SQL hiện có. Chúng không được khẳng định là danh sách gốc của nhóm.

## Cách chạy

1. Cài Java 21, Maven và Docker.
2. Tạo `.env` từ `.env.example`, khởi động MySQL và nạp schema, demo seed, routines, views, triggers, indexes, grants theo `database/README.md`.
3. Mở `app/pom.xml` trong NetBeans dưới dạng Maven project, đặt Main Class là `vn.utt.dkhp.DkhpApplication`, rồi Run. Hoặc từ thư mục `app`:

   ```shell
   mvn test
   mvn exec:java
   ```

4. Đăng nhập bằng tài khoản demo sinh viên `2401010001` / `123456`. Chọn học kỳ `20262`, tra cứu lớp, xem tab **Thời khóa biểu**, rồi dùng các tab đăng ký/hủy và lịch sử. Thủ tục CSDL là nơi quyết định cuối cùng: giao diện có thể hiện điều kiện còn thiếu hoặc trùng lịch để tham khảo, nhưng mọi yêu cầu vẫn được kiểm tra lại trong database.

Seed demo mô phỏng thời gian cuối năm 2026. Nếu thời điểm thực tế nằm ngoài đợt đăng ký/hạn hủy trong dữ liệu, các thao tác ghi có thể bị từ chối đúng quy tắc nghiệp vụ; nạp lại seed chỉ trên cơ sở dữ liệu demo cục bộ nếu cần khôi phục.

## Kịch bản demo (khoảng 3 phút)

1. Mở ứng dụng và đăng nhập bằng tài khoản demo.
2. Tra cứu lớp kỳ `20262`, tìm `IT2008`; chỉ ra số chỗ, lịch, điều kiện còn thiếu và cảnh báo xung đột được trả từ backend.
3. Chọn một lớp có chỗ, không xung đột và đủ điều kiện; xác nhận đăng ký. Mở tab **Đăng ký của tôi** để thấy trạng thái được làm mới từ database.
4. Hủy lượt đăng ký vừa tạo khi còn trong hạn; xác nhận thông báo từ `sp_drop_course` và thấy trạng thái cập nhật.
5. Đóng ứng dụng. Không dùng tài khoản có dữ liệu thật khi ghi hình.

Kho mã nguồn không chứa bản ghi hình thật. Các bước trên là kịch bản ghi demo, không phải video đã quay.

## Kịch bản kiểm thử T01–T20

Các tình huống cần được diễn tập trên dữ liệu demo/fixture cục bộ. Những tình huống ghi “từ chối” cần xác nhận mã kết quả/thông báo nghiệp vụ từ backend và không có thay đổi sĩ số hay lượt đăng ký ngoài mong đợi. Một số quy tắc đã có kiểm thử SQL KTxx trong `database/programmability/test_programmability.sql`; KTxx là bộ kiểm thử CSDL riêng, không đổi tên thành Txx.

| Mã | Thao tác | Kết quả mong đợi / căn cứ |
|---|---|---|
| T01 | Đăng nhập sinh viên đang hoạt động bằng mật khẩu đúng | Vào được giao diện; hiện đúng tên hiển thị (UC01). |
| T02 | Đăng nhập với mật khẩu sai hoặc tài khoản bị khóa | Không tạo phiên; thông báo không tiết lộ tài khoản có tồn tại hay không (BR01). |
| T03 | Tra cứu lớp đang mở trong học kỳ | Chỉ liệt kê lớp mở thuộc chương trình đào tạo của sinh viên; lớp đã đạt kỳ trước không xuất hiện (UC11, BR05). |
| T04 | Tìm theo mã/tên học phần | Danh sách được lọc theo từ khóa; mã học phần không phân biệt phần tên trùng (chức năng giao diện). |
| T05 | Xem cột sĩ số và chỗ còn | Sĩ số lấy từ lớp; số chỗ hiển thị không âm (BR08). |
| T06 | Xem lớp có điều kiện tiên quyết thiếu hoặc trùng lịch | Hiện cảnh báo do backend trả về; đăng ký vẫn phải được thủ tục kiểm tra lại (BR06, BR09). |
| T07 | Đăng ký lớp hợp lệ trong đợt | Nhận `THANH_CONG`; lượt đăng ký và sĩ số được cập nhật nguyên tử (UC12, BR03–BR10). |
| T08 | Đăng ký ngoài đợt của khóa sinh viên | Bị từ chối (`LOI_BR03_NGOAI_DOT`); không tăng sĩ số (BR03). |
| T09 | Đăng ký khi sinh viên có hold hiệu lực | Bị từ chối (`LOI_BR04_BI_KHOA`); không tạo lượt đăng ký (BR04). |
| T10 | Đăng ký khi sinh viên không ở trạng thái đang học | Bị từ chối theo trạng thái học vụ; không tạo lượt đăng ký (BR04). |
| T11 | Đăng ký học phần ngoài CTĐT hoặc đã đạt kỳ trước | Bị từ chối (`LOI_BR05_NGOAI_CTDT` / `LOI_BR05_DA_DAT`) (BR05). |
| T12 | Đăng ký học phần chưa đạt điều kiện tiên quyết | Bị từ chối (`LOI_BR06_TIEN_QUYET`) và nêu môn còn thiếu (BR06). |
| T13 | Đăng ký nhóm khác của học phần đã có trong cùng kỳ | Bị từ chối (`LOI_BR07_TRUNG_MON`); không phát sinh lượt hiệu lực thứ hai (BR07). |
| T14 | Đăng ký lớp đã đủ sức chứa | Bị từ chối (`LOI_BR08_HET_CHO`); số đăng ký hiệu lực không vượt sức chứa (BR08). |
| T15 | Đăng ký lớp trùng thứ/tiết/tuần với lớp đang học | Bị từ chối (`LOI_BR09_TRUNG_LICH`) (BR09). |
| T16 | Đăng ký làm vượt giới hạn tín chỉ học kỳ | Bị từ chối (`LOI_BR10_VUOT_TIN_CHI`) (BR10). |
| T17 | Gửi lại cùng yêu cầu với cùng Idempotency-Key | Lần lặp trả `DA_XU_LY`, không tạo bản ghi hay tăng sĩ số lần hai (BR16). |
| T18 | Hủy một lượt còn trong hạn, sau đó gửi yêu cầu hủy lần nữa | Lần đầu `THANH_CONG`, lần sau `DA_XU_LY`; sĩ số chỉ giảm đúng một (UC13, BR11). |
| T19 | Hủy sau hạn hoặc lớp đã có điểm | Bị từ chối (`LOI_BR11_QUA_HAN` / `LOI_BR11_LOP_DA_CO_DIEM`); dữ liệu không đổi (BR11). |
| T20 | Xem lịch sử/điểm của sinh viên; thử yêu cầu dữ liệu của sinh viên khác | Lịch sử giữ cả lượt hủy, chỉ hiện điểm khi lớp công bố; sinh viên không thể đọc dữ liệu người khác (UC14, UC18, BR01, BR14). |

`app/src/test/java/vn/utt/dkhp/integration/MysqlIntegrationTest.java` kiểm tra tự động trên MySQL thật các luồng đăng nhập, tra cứu/lọc, thời khóa biểu, giới hạn quyền đọc, đăng ký, idempotency và hủy lặp. Bộ kịch bản SQL KT01–KT34 hiện có tiếp tục kiểm tra sâu các điều kiện lưu trữ/thủ tục còn lại.

## Truy vấn được phân công

- **Q14** — thời khóa biểu cá nhân qua `v_thoi_khoa_bieu`, chỉ gồm lượt đăng ký hiệu lực.
- **Q15** — danh sách người học theo lớp học phần, giữ cả trạng thái hủy để đối soát.
- **Q17** — bảng điểm một sinh viên theo học kỳ qua `v_bang_diem`, chỉ hiện điểm đã công bố.
- **Q19** — lịch sử điều chỉnh điểm sau công bố của một sinh viên, đọc `audit_logs` và lý do.

Các truy vấn có câu hỏi nghiệp vụ, kỹ thuật và biến tham số ngay trong `database/queries.sql`. Q14/Q17 dùng view hiện có để thống nhất quy tắc; cả bốn truy vấn cần tầng ứng dụng xác minh phạm vi người dùng trước khi chạy.
