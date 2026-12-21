package vn.utt.dkhp.repository;

import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;

import java.math.BigDecimal;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;

/** Mở rộng chỉ đọc: sử dụng view chính thức, giới hạn dữ liệu theo phiên sinh viên. */
public final class StudentViewRepository {
    public record Term(String code, String name, String status) {
        @Override public String toString() { return code + " · " + name; }
    }
    public record TimetableRow(String day, int firstPeriod, int lastPeriod, int firstWeek,
                               int lastWeek, String section, String course, String room, String teacher) { }
    public record GradeRow(String semester, String courseCode, String course, int credits,
                           BigDecimal process, BigDecimal exam, BigDecimal total, String letter,
                           BigDecimal scale4, String outcome, boolean excluded) { }
    public record Gpa(BigDecimal value, int earnedCredits, int studiedCredits, String classification) { }
    public record GradeReport(List<GradeRow> grades, Gpa cumulative) { }

    private static int studentId(UserSession user) {
        if (user == null || user.role() != Role.SINH_VIEN || user.studentId() == null
                || user.studentId() <= 0) {
            throw new SecurityException("Chức năng chỉ dành cho sinh viên.");
        }
        return user.studentId();
    }

    public List<Term> terms(UserSession user) throws SQLException {
        studentId(user);
        String sql = """
                SELECT ma_hoc_ky, nam_hoc, so_thu_tu, trang_thai
                FROM hoc_ky
                ORDER BY CASE trang_thai WHEN 'MO_DANG_KY' THEN 0 WHEN 'DANG_HOC' THEN 1 ELSE 2 END,
                         ngay_bat_dau DESC
                """;
        List<Term> terms = new ArrayList<>();
        try (var connection = Database.getConnection();
             var statement = connection.prepareStatement(sql);
             var rows = statement.executeQuery()) {
            while (rows.next()) {
                terms.add(new Term(rows.getString("ma_hoc_ky"),
                        "HK " + rows.getInt("so_thu_tu") + " / " + rows.getString("nam_hoc"),
                        rows.getString("trang_thai")));
            }
        }
        return List.copyOf(terms);
    }

    public List<TimetableRow> timetable(UserSession user, String term) throws SQLException {
        int id = studentId(user);
        String sql = """
                SELECT ten_thu, tiet_bat_dau, tiet_ket_thuc, tuan_bat_dau, tuan_ket_thuc,
                       ma_lop_hp, ten_hp, ma_phong, giang_vien
                FROM v_thoi_khoa_bieu
                WHERE sinh_vien_id = ? AND ma_hoc_ky = ?
                ORDER BY thu, tiet_bat_dau, ma_lop_hp
                """;
        List<TimetableRow> result = new ArrayList<>();
        try (var connection = Database.getConnection();
             var statement = connection.prepareStatement(sql)) {
            statement.setInt(1, id);
            statement.setString(2, term);
            try (var rows = statement.executeQuery()) {
                while (rows.next()) {
                    result.add(new TimetableRow(rows.getString("ten_thu"),
                            rows.getInt("tiet_bat_dau"), rows.getInt("tiet_ket_thuc"),
                            rows.getInt("tuan_bat_dau"), rows.getInt("tuan_ket_thuc"),
                            rows.getString("ma_lop_hp"), rows.getString("ten_hp"),
                            rows.getString("ma_phong"), rows.getString("giang_vien")));
                }
            }
        }
        return List.copyOf(result);
    }

    public GradeReport grades(UserSession user, String term) throws SQLException {
        int id = studentId(user);
        String sql = """
                SELECT ma_hoc_ky, ma_hp, ten_hp, so_tin_chi, diem_qua_trinh, diem_thi,
                       diem_tong_ket, diem_chu, diem_he_4, ket_qua, khong_tinh_gpa
                FROM v_bang_diem
                WHERE sinh_vien_id = ?
                """ + (term == null ? "" : " AND ma_hoc_ky = ?")
                + " ORDER BY ma_hoc_ky DESC, ma_hp";
        List<GradeRow> grades = new ArrayList<>();
        Gpa gpa = null;
        try (var connection = Database.getConnection()) {
            try (PreparedStatement statement = connection.prepareStatement(sql)) {
                statement.setInt(1, id);
                if (term != null) statement.setString(2, term);
                try (ResultSet rows = statement.executeQuery()) {
                    while (rows.next()) {
                        grades.add(new GradeRow(rows.getString("ma_hoc_ky"), rows.getString("ma_hp"),
                                rows.getString("ten_hp"), rows.getInt("so_tin_chi"),
                                rows.getBigDecimal("diem_qua_trinh"), rows.getBigDecimal("diem_thi"),
                                rows.getBigDecimal("diem_tong_ket"), rows.getString("diem_chu"),
                                rows.getBigDecimal("diem_he_4"), rows.getString("ket_qua"),
                                rows.getBoolean("khong_tinh_gpa")));
                    }
                }
            }
            try (var statement = connection.prepareStatement("""
                    SELECT gpa_he_4, tc_tich_luy, tc_da_hoc, xep_loai
                    FROM v_gpa_sinh_vien WHERE sinh_vien_id = ?
                    """)) {
                statement.setInt(1, id);
                try (var row = statement.executeQuery()) {
                    if (row.next()) gpa = new Gpa(row.getBigDecimal("gpa_he_4"),
                            row.getInt("tc_tich_luy"), row.getInt("tc_da_hoc"),
                            row.getString("xep_loai"));
                }
            }
        }
        return new GradeReport(List.copyOf(grades), gpa);
    }
}
