package vn.utt.dkhp.repository;

import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.TimetableEntry;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;

public final class JdbcAcademicReadRepository implements AcademicReadRepository {
    private static final String FIND_OPEN_SECTIONS = """
            SELECT lhp.lop_hp_id, lhp.ma_lop_hp, hp.ma_hp, hp.ten_hp, hk.ma_hoc_ky,
                   hp.so_tin_chi, lhp.si_so_toi_da, lhp.si_so_hien_tai,
                   GREATEST(lhp.si_so_toi_da - lhp.si_so_hien_tai, 0) AS con_trong,
                   COALESCE(CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten), '(Chưa phân công)') AS giang_vien,
                   (SELECT GROUP_CONCAT(
                               CONCAT(IF(lh.thu = 8, 'CN', CONCAT('T', lh.thu)), ' tiết ',
                                      lh.tiet_bat_dau, '-',
                                      lh.tiet_bat_dau + lh.so_tiet - 1, ' (', p.ma_phong, ')')
                               ORDER BY lh.buoi_so SEPARATOR '; ')
                      FROM lich_hoc lh
                      JOIN phong_hoc p ON p.phong_id = lh.phong_id
                     WHERE lh.lop_hp_id = lhp.lop_hp_id) AS lich_hoc,
                   fn_check_prerequisites(sv.sinh_vien_id, lhp.lop_hp_id) AS dieu_kien_thieu,
                   fn_has_time_conflict(sv.sinh_vien_id, lhp.lop_hp_id) AS trung_lich
            FROM sinh_vien sv
            JOIN lop_hanh_chinh lhc ON lhc.lop_id = sv.lop_id
            JOIN chuong_trinh_dao_tao ctdt ON ctdt.nganh_id = lhc.nganh_id
            JOIN hoc_phan hp ON hp.hoc_phan_id = ctdt.hoc_phan_id
            JOIN lop_hoc_phan lhp ON lhp.hoc_phan_id = hp.hoc_phan_id
            JOIN hoc_ky hk ON hk.hoc_ky_id = lhp.hoc_ky_id
            LEFT JOIN giang_vien gv ON gv.giang_vien_id = lhp.giang_vien_id
            WHERE sv.sinh_vien_id = ?
              AND hk.ma_hoc_ky = ?
              AND lhp.trang_thai = 'MO_DANG_KY'
              AND (? = '' OR hp.ma_hp LIKE ? OR hp.ten_hp LIKE ?)
              AND NOT EXISTS (
                  SELECT 1
                  FROM dang_ky d
                  JOIN lop_hoc_phan l_cu ON l_cu.lop_hp_id = d.lop_hp_id
                  JOIN hoc_ky hk_cu ON hk_cu.hoc_ky_id = l_cu.hoc_ky_id
                  JOIN ket_qua_hoc_tap kq ON kq.dang_ky_id = d.dang_ky_id
                  WHERE d.sinh_vien_id = sv.sinh_vien_id
                    AND d.trang_thai = 'DA_DANG_KY'
                    AND l_cu.hoc_phan_id = hp.hoc_phan_id
                    AND hk_cu.ngay_bat_dau < hk.ngay_bat_dau
                    AND l_cu.diem_cong_bo_luc IS NOT NULL
                    AND kq.diem_thi IS NOT NULL
                    AND ROUND(kq.diem_qua_trinh * hp.ty_le_qua_trinh
                              + kq.diem_thi * (1 - hp.ty_le_qua_trinh), 1) >= 4.0
              )
            ORDER BY hp.ma_hp, lhp.nhom
            """;

    private static final String FIND_HISTORY = """
            SELECT d.dang_ky_id, hk.ma_hoc_ky, lhp.ma_lop_hp, hp.ma_hp, hp.ten_hp,
                   hp.so_tin_chi, d.trang_thai, d.thoi_gian_dang_ky, d.thoi_gian_huy, d.ly_do_huy,
                   CASE WHEN lhp.diem_cong_bo_luc IS NOT NULL
                              AND kq.diem_qua_trinh IS NOT NULL AND kq.diem_thi IS NOT NULL
                        THEN ROUND(kq.diem_qua_trinh * hp.ty_le_qua_trinh
                                   + kq.diem_thi * (1 - hp.ty_le_qua_trinh), 1)
                        ELSE NULL END AS diem_tong_ket
            FROM dang_ky d
            JOIN lop_hoc_phan lhp ON lhp.lop_hp_id = d.lop_hp_id
            JOIN hoc_ky hk ON hk.hoc_ky_id = lhp.hoc_ky_id
            JOIN hoc_phan hp ON hp.hoc_phan_id = lhp.hoc_phan_id
            LEFT JOIN ket_qua_hoc_tap kq ON kq.dang_ky_id = d.dang_ky_id
            WHERE d.sinh_vien_id = ?
            """;

    private static final String FIND_TIMETABLE = """
            SELECT thu, ten_thu, tiet_bat_dau, tiet_ket_thuc, tuan_bat_dau, tuan_ket_thuc,
                   ma_hp, ten_hp, so_tin_chi, ma_lop_hp, ma_phong, loai_phong, giang_vien
            FROM v_thoi_khoa_bieu
            WHERE sinh_vien_id = ? AND ma_hoc_ky = ?
            ORDER BY thu, tiet_bat_dau, ma_hp
            """;

    @Override
    public List<OpenCourseSection> findOpenSections(int studentId, String semesterCode, String keyword)
            throws SQLException {
        String normalizedKeyword = keyword == null ? "" : keyword.trim();
        String searchPattern = "%" + normalizedKeyword + "%";
        try (Connection connection = Database.getConnection();
             PreparedStatement statement = connection.prepareStatement(FIND_OPEN_SECTIONS)) {
            statement.setInt(1, studentId);
            statement.setString(2, semesterCode);
            statement.setString(3, normalizedKeyword);
            statement.setString(4, searchPattern);
            statement.setString(5, searchPattern);
            try (ResultSet result = statement.executeQuery()) {
                List<OpenCourseSection> sections = new ArrayList<>();
                while (result.next()) {
                    sections.add(new OpenCourseSection(
                            result.getInt("lop_hp_id"),
                            result.getString("ma_lop_hp"),
                            result.getString("ma_hp"),
                            result.getString("ten_hp"),
                            result.getString("ma_hoc_ky"),
                            result.getInt("so_tin_chi"),
                            result.getInt("si_so_toi_da"),
                            result.getInt("si_so_hien_tai"),
                            result.getInt("con_trong"),
                            result.getString("giang_vien"),
                            result.getString("lich_hoc"),
                            result.getString("dieu_kien_thieu"),
                            result.getBoolean("trung_lich")));
                }
                return List.copyOf(sections);
            }
        }
    }

    @Override
    public List<RegistrationRecord> findRegistrationHistory(int studentId, String semesterCode)
            throws SQLException {
        String sql = FIND_HISTORY + (semesterCode == null || semesterCode.isBlank()
                ? " ORDER BY hk.ngay_bat_dau DESC, hp.ma_hp, d.dang_ky_id DESC"
                : " AND hk.ma_hoc_ky = ? ORDER BY hp.ma_hp, lhp.ma_lop_hp");
        try (Connection connection = Database.getConnection();
             PreparedStatement statement = connection.prepareStatement(sql)) {
            statement.setInt(1, studentId);
            if (semesterCode != null && !semesterCode.isBlank()) {
                statement.setString(2, semesterCode.trim());
            }
            try (ResultSet result = statement.executeQuery()) {
                List<RegistrationRecord> history = new ArrayList<>();
                while (result.next()) {
                    history.add(new RegistrationRecord(
                            result.getLong("dang_ky_id"),
                            result.getString("ma_hoc_ky"),
                            result.getString("ma_lop_hp"),
                            result.getString("ma_hp"),
                            result.getString("ten_hp"),
                            result.getInt("so_tin_chi"),
                            result.getString("trang_thai"),
                            result.getTimestamp("thoi_gian_dang_ky").toLocalDateTime(),
                            result.getTimestamp("thoi_gian_huy") == null
                                    ? null : result.getTimestamp("thoi_gian_huy").toLocalDateTime(),
                            result.getString("ly_do_huy"),
                            result.getBigDecimal("diem_tong_ket")));
                }
                return List.copyOf(history);
            }
        }
    }

    @Override
    public List<TimetableEntry> findTimetable(int studentId, String semesterCode) throws SQLException {
        try (Connection connection = Database.getConnection();
             PreparedStatement statement = connection.prepareStatement(FIND_TIMETABLE)) {
            statement.setInt(1, studentId);
            statement.setString(2, semesterCode);
            try (ResultSet result = statement.executeQuery()) {
                List<TimetableEntry> timetable = new ArrayList<>();
                while (result.next()) {
                    timetable.add(new TimetableEntry(
                            result.getInt("thu"),
                            result.getString("ten_thu"),
                            result.getInt("tiet_bat_dau"),
                            result.getInt("tiet_ket_thuc"),
                            result.getInt("tuan_bat_dau"),
                            result.getInt("tuan_ket_thuc"),
                            result.getString("ma_hp"),
                            result.getString("ten_hp"),
                            result.getInt("so_tin_chi"),
                            result.getString("ma_lop_hp"),
                            result.getString("ma_phong"),
                            result.getString("loai_phong"),
                            result.getString("giang_vien")));
                }
                return List.copyOf(timetable);
            }
        }
    }
}
