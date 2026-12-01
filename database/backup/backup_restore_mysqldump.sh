#!/usr/bin/env bash
# =============================================================================
# database/backup/backup_restore_mysqldump.sh — Sao lưu / phục hồi / kiểm chứng CSDL dang_ky_hoc_phan
# Người thực hiện: Lê Duy Anh (DBA) · MySQL 8.0 · mysqldump
#
#   bash backup_restore_mysqldump.sh backup              # tạo bản sao lưu .sql.gz + .sha256
#   bash backup_restore_mysqldump.sh verify  <file>      # phục hồi vào CSDL tạm rồi so khớp 100% với CSDL gốc
#   bash backup_restore_mysqldump.sh restore <file> --force   # phục hồi ĐÈ lên CSDL chính (cẩn thận!)
#   bash backup_restore_mysqldump.sh all                 # backup + verify (dùng khi diễn tập/kiểm thử)
#
# Biến môi trường (lấy từ .env, KHÔNG ghi mật khẩu vào script):
#   DB_HOST (127.0.0.1) DB_PORT (3306) DB_NAME (dang_ky_hoc_phan)
#   DB_BACKUP_USER (db_backup)  DB_BACKUP_PASSWORD     – tài khoản chỉ đọc để dump (roles_and_grants.sql)
#   RESTORE_USER (root)         MYSQL_ROOT_PASSWORD    – tài khoản tạo CSDL tạm & phục hồi
#   BACKUP_DIR (./backups)      KEEP_DAYS (14)         – nơi lưu và số ngày giữ bản sao lưu
# Dùng với docker-compose của nhóm: chạy trên máy host (cổng 3306 đã publish), hoặc:
#   docker exec dk_hoc_phan_mysql mysqldump ...   (xem README.md)
# =============================================================================
set -euo pipefail

HOST="${DB_HOST:-127.0.0.1}"
PORT="${DB_PORT:-3306}"
DB="${DB_NAME:-dang_ky_hoc_phan}"
B_USER="${DB_BACKUP_USER:-db_backup}"
B_PASS="${DB_BACKUP_PASSWORD:-change_me_backup_password}"
R_USER="${RESTORE_USER:-root}"
R_PASS="${MYSQL_ROOT_PASSWORD:-change_me_root_password}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
KEEP_DAYS="${KEEP_DAYS:-14}"
TMP_DB="${DB}_restore_check"

b_mysql() { MYSQL_PWD="$B_PASS" mysql -h "$HOST" -P "$PORT" -u "$B_USER" --default-character-set=utf8mb4 "$@"; }
r_mysql() { MYSQL_PWD="$R_PASS" mysql -h "$HOST" -P "$PORT" -u "$R_USER" --default-character-set=utf8mb4 "$@"; }

do_backup() {
  mkdir -p "$BACKUP_DIR"
  local ts file
  ts=$(date +%Y%m%d_%H%M%S)
  file="$BACKUP_DIR/${DB}_${ts}.sql.gz"
  echo ">> Sao lưu $DB → $file"
  # --single-transaction : ảnh chụp nhất quán của InnoDB, không khóa bảng (hệ thống vẫn nhận đăng ký)
  # --routines --triggers --events : kèm thủ tục, hàm, trigger, event
  # --hex-blob, utf8mb4  : giữ nguyên dữ liệu nhị phân và tiếng Việt có dấu
  # --no-tablespaces --set-gtid-purged=OFF : không cần quyền PROCESS, phục hồi được sang máy khác
  MYSQL_PWD="$B_PASS" mysqldump -h "$HOST" -P "$PORT" -u "$B_USER" \
      --single-transaction --quick --routines --triggers --events \
      --hex-blob --default-character-set=utf8mb4 --no-tablespaces --set-gtid-purged=OFF \
      "$DB" | gzip -9 > "$file"
  # mysqldump ghi DEFINER của tài khoản tạo routine/view; phục hồi bằng root nên giữ nguyên
  ( cd "$BACKUP_DIR" && sha256sum "$(basename "$file")" > "$(basename "$file").sha256" )
  echo "   Kích thước: $(du -h "$file" | cut -f1) · SHA-256: $(cut -c1-16 "$file.sha256")…"
  # Xoay vòng: xóa bản sao lưu cũ hơn KEEP_DAYS ngày (chỉ file sao lưu, không đụng dữ liệu CSDL)
  find "$BACKUP_DIR" -name "${DB}_*.sql.gz*" -mtime +"$KEEP_DAYS" -print -delete || true
  LAST_FILE="$file"
}

restore_into() {  # restore_into <file> <db>
  local file="$1" target="$2"
  ( cd "$(dirname "$file")" && sha256sum -c "$(basename "$file").sha256" --quiet ) \
    || { echo "!! Sai checksum – file sao lưu hỏng"; exit 2; }
  r_mysql -e "DROP DATABASE IF EXISTS \`$target\`; CREATE DATABASE \`$target\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
  # View lưu tên CSDL gốc trong định nghĩa → đổi sang CSDL đích để view trỏ đúng dữ liệu vừa phục hồi
  gunzip -c "$file" | sed "s/\`$DB\`\./\`$target\`./g" | r_mysql "$target"
}

# Danh sách chỉ số dùng để so khớp (mỗi dòng: tên_chỉ_số <TAB> giá_trị)
metrics() {  # metrics <db>
  local d="$1"
  r_mysql -N -B "$d" <<SQL
SELECT 'so_bang', COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = '$d' AND TABLE_TYPE = 'BASE TABLE';
SELECT 'so_view', COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = '$d';
SELECT 'so_thu_tuc_ham', COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = '$d';
SELECT 'so_trigger', COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = '$d';
SELECT 'so_chi_muc', COUNT(DISTINCT TABLE_NAME, INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = '$d';
SELECT 'so_rang_buoc', COUNT(*) FROM information_schema.TABLE_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = '$d';
$(for t in khoa bo_mon nganh giang_vien lop_hanh_chinh sinh_vien ho_so_sinh_vien tai_khoan hoc_phan hoc_phan_dieu_kien \
          hoc_ky phong_hoc lop_hoc_phan lich_hoc dot_dang_ky dang_ky ket_qua_hoc_tap chuong_trinh_dao_tao student_holds audit_logs; do
    echo "SELECT 'dong.$t', COUNT(*) FROM \`$t\`;"
  done)
SELECT 'so_lieu.dk_hieu_luc', COUNT(*) FROM dang_ky WHERE trang_thai = 'DA_DANG_KY';
SELECT 'so_lieu.dk_da_huy', COUNT(*) FROM dang_ky WHERE trang_thai = 'DA_HUY';
SELECT 'so_lieu.tong_si_so_hien_tai', SUM(si_so_hien_tai) FROM lop_hoc_phan;
SELECT 'so_lieu.tong_diem_qt', SUM(diem_qua_trinh) FROM ket_qua_hoc_tap;
SELECT 'so_lieu.tong_diem_thi', SUM(diem_thi) FROM ket_qua_hoc_tap;
SELECT 'so_lieu.gpa_trung_binh', ROUND(AVG(gpa_he_4), 6) FROM v_gpa_sinh_vien;
SELECT 'so_lieu.so_sv_co_gpa', COUNT(*) FROM v_gpa_sinh_vien;
SELECT 'so_lieu.ma_sv_max', MAX(ma_sv) FROM sinh_vien;
SELECT 'so_lieu.ten_co_dau', COUNT(*) FROM sinh_vien WHERE ho_dem LIKE '%Nguyễn%' COLLATE utf8mb4_bin;
SELECT 'so_lieu.audit_id_max', MAX(audit_id) FROM audit_logs;
SQL
  # CHECKSUM TABLE: băm toàn bộ nội dung từng bảng (khác 1 byte là khác checksum)
  for t in $(r_mysql -N -B -e "SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA='$d' AND TABLE_TYPE='BASE TABLE' ORDER BY 1"); do
    r_mysql -N -B "$d" -e "CHECKSUM TABLE \`$t\`" | awk -v t="$t" '{print "checksum." t "\t" $2}'
  done
}

do_verify() {
  local file="$1"
  echo ">> Phục hồi $file vào CSDL tạm $TMP_DB …"
  local t0=$SECONDS
  restore_into "$file" "$TMP_DB"
  echo "   Phục hồi xong sau $((SECONDS - t0)) giây. So khớp với $DB …"
  diff_out=$(diff <(metrics "$DB" | sort) <(metrics "$TMP_DB" | sort) || true)
  local total
  total=$(metrics "$DB" | wc -l)
  printf "%-36s | %-14s | %-14s | %s\n" "Chỉ số" "Gốc" "Phục hồi" "KQ"
  join -t $'\t' <(metrics "$DB" | sort) <(metrics "$TMP_DB" | sort) | while IFS=$'\t' read -r k a b; do
    printf "%-36s | %-14s | %-14s | %s\n" "$k" "$a" "$b" "$([ "$a" = "$b" ] && echo KHOP || echo LECH)"
  done
  r_mysql -e "DROP DATABASE IF EXISTS \`$TMP_DB\`"
  if [ -z "$diff_out" ]; then
    echo ">> KẾT LUẬN: KHỚP 100% ($total/$total chỉ số: số bảng, view, routine, trigger, chỉ mục, ràng buộc, số dòng từng bảng, số liệu nghiệp vụ, checksum từng bảng)"
  else
    echo ">> KẾT LUẬN: CÓ SAI LỆCH"; echo "$diff_out"; exit 1
  fi
}

case "${1:-}" in
  backup)  do_backup ;;
  verify)  do_verify "${2:?Thiếu đường dẫn file .sql.gz}" ;;
  restore)
    [ "${3:-}" = "--force" ] || { echo "Phục hồi ĐÈ lên $DB sẽ thay toàn bộ dữ liệu hiện tại. Thêm --force để xác nhận."; exit 1; }
    echo ">> Sao lưu an toàn trạng thái hiện tại trước khi đè…"; do_backup
    echo ">> Phục hồi ${2} vào $DB"; restore_into "$2" "$DB"; echo ">> Xong." ;;
  all)     do_backup; do_verify "$LAST_FILE" ;;
  *) sed -n '2,20p' "$0"; exit 1 ;;
esac
