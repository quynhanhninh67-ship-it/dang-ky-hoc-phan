# Sao lưu & phục hồi CSDL `dang_ky_hoc_phan` bằng mysqldump

> Người thực hiện: **Lê Duy Anh** (DBA) · Script: `backup_restore_mysqldump.sh`

## 1. Chuẩn bị
- MySQL 8.0 (container `dk_hoc_phan_mysql` trong `docker-compose.yml`, hoặc cài trên máy). Cần có `mysql`, `mysqldump`, `gzip`, `sha256sum` (Git Bash trên Windows có sẵn các lệnh này).
- Đã chạy `database/security/roles_and_grants.sql`. Lệnh đó tạo tài khoản **`db_backup`** chỉ có quyền `SELECT, SHOW VIEW, TRIGGER, LOCK TABLES, EVENT, SHOW_ROUTINE`: đủ để dump, không ghi được dữ liệu.
- Mật khẩu lấy từ biến môi trường (file `.env` cục bộ, **không commit**):

```bash
export DB_HOST=127.0.0.1 DB_PORT=3306 DB_NAME=dang_ky_hoc_phan
export DB_BACKUP_USER=db_backup DB_BACKUP_PASSWORD='<mật khẩu db_backup>'
export RESTORE_USER=root MYSQL_ROOT_PASSWORD='<mật khẩu root>'
```

## 2. Các lệnh

| Lệnh | Tác dụng |
|---|---|
| `bash database/backup/backup_restore_mysqldump.sh backup` | Tạo `backups/dang_ky_hoc_phan_<thời gian>.sql.gz` kèm file `.sha256`; tự xóa bản cũ hơn `KEEP_DAYS` (14) ngày |
| `bash … verify backups/<file>.sql.gz` | Phục hồi vào CSDL tạm `dang_ky_hoc_phan_restore_check`, **so khớp 100%** với CSDL gốc, rồi xóa CSDL tạm |
| `bash … restore backups/<file>.sql.gz --force` | Phục hồi **đè** lên CSDL chính. Trước khi đè, script tự sao lưu trạng thái hiện tại |
| `bash … all` | `backup` rồi `verify` (dùng khi diễn tập/nghiệm thu) |

Tham số mysqldump và lý do:

| Tham số | Lý do |
|---|---|
| `--single-transaction` | Ảnh chụp nhất quán của InnoDB mà **không khóa bảng**: hệ thống vẫn nhận đăng ký trong lúc sao lưu |
| `--routines --triggers --events` | Kèm 4 hàm, 5 thủ tục, 23 trigger (mặc định mysqldump không dump routine) |
| `--hex-blob --default-character-set=utf8mb4` | Giữ nguyên tiếng Việt có dấu và dữ liệu nhị phân |
| `--no-tablespaces --set-gtid-purged=OFF` | Không cần quyền PROCESS; phục hồi được sang máy chủ khác |
| `--quick` | Đọc từng dòng, không nạp cả bảng vào RAM |

Khi phục hồi, dữ liệu được nạp **trước**, trigger được tạo **sau** (đúng thứ tự của mysqldump). Vì vậy trigger không chạy lại trên dữ liệu cũ, và `audit_logs` không bị nhân đôi.

Nếu chỉ có Docker, không cài MySQL client trên máy:

```bash
docker exec dk_hoc_phan_mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --single-transaction --routines --triggers --events --hex-blob --no-tablespaces --set-gtid-purged=OFF --default-character-set=utf8mb4 dang_ky_hoc_phan' | gzip > backups/dkhp_$(date +%Y%m%d_%H%M).sql.gz
gunzip -c backups/<file>.sql.gz | docker exec -i dk_hoc_phan_mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot --default-character-set=utf8mb4 dang_ky_hoc_phan'
```

Lịch sao lưu tự động hằng đêm (Linux/WSL – crontab):

```
30 1 * * * cd /duong-dan/dang-ky-hoc-phan && set -a && . ./.env && set +a && bash database/backup/backup_restore_mysqldump.sh backup >> backups/backup.log 2>&1
```

## 3. Kiểm chứng phục hồi khớp 100%

Lệnh `verify` so **56 chỉ số** giữa CSDL gốc và CSDL vừa phục hồi:

- **Cấu trúc:**
  - số bảng (20), số view (7), số thủ tục + hàm (9), số trigger (23)
  - số chỉ mục, số ràng buộc (PK/FK/UNIQUE/CHECK)
- **Số dòng:** `COUNT(*)` chính xác của từng bảng trong 20 bảng.
- **Số liệu nghiệp vụ:**
  - số lượt đăng ký hiệu lực / đã hủy, tổng `si_so_hien_tai`
  - tổng điểm quá trình, tổng điểm thi
  - GPA trung bình (qua view), số SV có GPA
  - mã SV lớn nhất, số họ tên tiếng Việt có dấu (so khớp nhị phân), `audit_id` lớn nhất
- **Nội dung:** `CHECKSUM TABLE` của từng bảng. Lệch 1 byte ở bất kỳ dòng nào cũng làm checksum khác.

Ngoài ra file sao lưu được kiểm tra **SHA-256** trước khi phục hồi, nên file hỏng hoặc bị sửa sẽ bị từ chối.

### Kết quả chạy thực tế
Môi trường: MySQL 8.0.46, bộ dữ liệu 100k, đã chạy thêm kiểm thử đồng thời nên có 107.137 lượt đăng ký.

```
>> Sao lưu dang_ky_hoc_phan → backups/dang_ky_hoc_phan_20261201_165226.sql.gz
   Kích thước: 3.4M · SHA-256: fa5e6d98fa8c17a6…
>> Phục hồi … vào CSDL tạm dang_ky_hoc_phan_restore_check …
   Phục hồi xong sau 5 giây. So khớp với dang_ky_hoc_phan …
Chỉ số                               | Gốc            | Phục hồi       | KQ
checksum.dang_ky                     | 3543592242     | 3543592242     | KHOP
checksum.ket_qua_hoc_tap             | 824005196      | 824005196      | KHOP
…  (20 dòng checksum, 20 dòng số dòng – tất cả KHOP)
dong.dang_ky                         | 107137         | 107137         | KHOP
dong.ket_qua_hoc_tap                 | 86109          | 86109          | KHOP
dong.audit_logs                      | 17393          | 17393          | KHOP
so_bang                              | 20             | 20             | KHOP
so_view                              | 7              | 7              | KHOP
so_thu_tuc_ham                       | 9              | 9              | KHOP
so_trigger                           | 23             | 23             | KHOP
so_chi_muc                           | 75             | 75             | KHOP
so_rang_buoc                         | 144            | 144            | KHOP
so_lieu.dk_hieu_luc                  | 104092         | 104092         | KHOP
so_lieu.tong_si_so_hien_tai          | 104092         | 104092         | KHOP
so_lieu.tong_diem_thi                | 450360.50      | 450360.50      | KHOP
so_lieu.gpa_trung_binh               | 2.504176       | 2.504176       | KHOP
so_lieu.ten_co_dau                   | 1422           | 1422           | KHOP
>> KẾT LUẬN: KHỚP 100% (56/56 chỉ số: số bảng, view, routine, trigger, chỉ mục, ràng buộc,
   số dòng từng bảng, số liệu nghiệp vụ, checksum từng bảng)
```

## 4. Quy trình khi có sự cố (RPO/RTO tham khảo)
1. Xác định bản sao lưu gần nhất còn tốt (`.sha256` hợp lệ).
2. Chạy `verify` trên bản đó trước, để chắc chắn bản phục hồi được.
3. Dừng ứng dụng Java (không cho ghi), rồi chạy `restore <file> --force`. Script tự giữ một bản sao lưu của trạng thái lỗi để phân tích sau.
4. Mở lại ứng dụng.

Với lịch sao lưu hằng đêm, dữ liệu có thể mất tối đa khoảng 24 giờ (RPO). Phục hồi bộ 100k mất khoảng 5 giây (RTO). Nếu cần RPO nhỏ hơn, bật binlog để phục hồi tới thời điểm (point-in-time); việc này nằm ngoài phạm vi đề tài.
