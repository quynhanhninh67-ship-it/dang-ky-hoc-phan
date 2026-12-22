# Bổ sung yêu cầu bắt buộc — slide 12 của đề bài DT04

## 1. Phạm vi
Giữ nguyên Java 21 + MySQL, giao diện Swing và 20 bảng đang sử dụng. Không chuyển sang Python/web framework khác. Bổ sung API Java cục bộ, ORM Hibernate/Jakarta Persistence, tài liệu OpenAPI và triển khai tự động. Swing cũ vẫn dùng JDBC; API dùng ORM thực sự và dùng chung dữ liệu, xác thực, phân quyền, các view/routine đã có.

## 2. Ánh xạ ORM và 6+ nghiệp vụ
`AcademicOrm.java` dùng @Entity, @Id, @IdClass, @ManyToOne và truy vấn HQL có tham số. Mapped views là @Immutable; hbm2ddl.auto=none nên Hibernate không sửa schema.

| HTTP | Nghiệp vụ | Cách tích hợp |
|---|---|---|
| GET /api/terms | Chọn học kỳ | ORM hoc_ky |
| GET /api/sections?term=20262 | Tra cứu lớp mở đăng ký (UC11) | ORM v_lop_hoc_phan_mo |
| POST /api/register | Đăng ký (UC12) | JPA StoredProcedureQuery sp_register_course |
| POST /api/drop | Hủy đăng ký (UC13) | ORM kiểm tra chủ sở hữu + sp_drop_course |
| GET /api/timetable?term=20261 | Thời khóa biểu (UC14) | ORM v_thoi_khoa_bieu |
| GET /api/registrations?term=20252 | Lịch sử đăng ký | ORM dang_ky -> lop_hoc_phan -> hoc_ky, hoc_phan |
| GET /api/grades?term=20252 | Bảng điểm công bố (UC18) | ORM v_bang_diem |
| GET /api/gpa | GPA tích lũy | ORM v_gpa_sinh_vien |

Danh mục lớp mở là tra cứu chung, khác màn hình Swing lọc theo CTĐT. SP đăng ký vẫn kiểm tra CTĐT, thời gian, tiên quyết, tín chỉ, trùng lịch và sĩ số trước khi ghi. Các API cá nhân lấy sinh viên từ tài khoản đã xác thực, không nhận studentId tùy ý. API chỉ dành cho sinh viên; thao tác nhân viên tiếp tục ở Swing. JDBC xác thực bcrypt, DB app_rw không phải root. SP giữ giao dịch gốc, không mở transaction bên ngoài SP.

API Basic Authentication chỉ dùng demo/localhost; **không công khai lên Internet**, cần HTTPS và bảo mật triển khai phù hợp nếu triển khai thực tế.

## 3. Chạy API + OpenAPI
Vẫn có thể chạy Swing bằng NetBeans như cũ. Để chạy API với MySQL đã khởi tạo:
```sh
cd app
mvn -B compile exec:java -Dexec.mainClass=vn.utt.dkhp.api.ApiServer
```
API mặc định tại 127.0.0.1:8080; OpenAPI JSON tại http://127.0.0.1:8080/openapi.json và trong app/src/main/resources/openapi.json. Có thể mở file JSON bằng trình xem OpenAPI/Swagger, không yêu cầu cài thêm framework. Ví dụ (tài khoản demo, không dùng mật khẩu thật):
```sh
curl -u 2401010001:123456 "http://127.0.0.1:8080/api/grades?term=20252"
curl -u 2401010001:123456 "http://127.0.0.1:8080/api/timetable?term=20261"
```

## 4. Dựng sạch bằng Compose (chỉ trên máy/runner có Docker)
Từ thư mục gốc repo, tạo .env cục bộ từ .env.example (mật khẩu mẫu cần thay khi không diễn tập). Schema cố định dang_ky_hoc_phan, user app_rw. MySQL và API cùng khởi chạy:
```sh
docker compose up --build -d
docker compose ps
```
MySQL init chạy đúng thứ tự migration -> seed -> function/view/trigger/procedure -> index -> role khi volume mới. Không tự chạy lại script phá hủy dữ liệu nếu volume cũ. API chỉ công bố trên loopback, Swing tiếp tục chạy trên máy desktop kết nối cổng MySQL. Máy sạch phải không có xung đột cổng 3306/8080. Nếu dùng Compose cũ có dữ liệu, **không xóa volume** để ép chạy init; dùng môi trường riêng mới.

## 5. Khôi phục sau khi xóa nhầm
Workflow clean-deploy-restore tạo phòng giả lập CI-RESTORE trong container mới, backup bằng mysqldump, kiểm tra SHA-256, xóa đúng bản ghi thử, xác minh bản ghi vắng mặt, restore và đối chiếu 4 bảng bằng CHECKSUM TABLE. Script có guard chỉ chạy trên GitHub Actions với project CI riêng; **không dùng trên CSDL cục bộ của người làm bài**. Script backup/restore và bằng chứng 56 chỉ số của nhóm vẫn giữ nguyên tại database/backup/.

## 6. Kiểm thử và trạng thái
Trước bản bổ sung: 29/29 Testcontainers đã PASS. Bổ sung 2 ca kiểm thử (31 ca tổng) với MySQL thật: 6 đường đọc ORM + kiểm tra HTTP xác thực/phân quyền/OpenAPI, và đăng ký/hủy qua API/StoredProcedureQuery gồm idempotency và từ chối hủy hộ. Kịch bản GitHub Actions thêm job deploy/restore. **Chỉ ghi 31/31 PASS và deploy/restore thành công sau khi Actions thực tế xanh.** Lưu log/ảnh minh chứng; không ghi nhận kết quả giả định.

## Tài liệu kỹ thuật
- Hibernate ORM 6.6: https://docs.hibernate.org/orm/6.6/quickstart/html_single/
- Hibernate ProcedureCall: https://docs.hibernate.org/orm/6.6/javadocs/org/hibernate/procedure/ProcedureCall.html


## 7. Bổ sung đối chiếu slide 10–12
Xem `hoan-tat-minh-chung.md`: Q21 dùng GROUP BY + HAVING, Flyway V1 trên MySQL Testcontainers mới, thí nghiệm lost update trước/sau SELECT FOR UPDATE. Mục tiêu sau cập nhật: **33 ca kiểm thử**, chưa được ghi PASS nếu workflow mới chưa xanh. Kết quả 31/31 trước bản cập nhật vẫn là lịch sử.
