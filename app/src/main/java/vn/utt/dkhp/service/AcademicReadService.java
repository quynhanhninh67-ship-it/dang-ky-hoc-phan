package vn.utt.dkhp.service;

import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.TimetableEntry;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.AcademicReadRepository;

import java.sql.SQLException;
import java.util.List;
import java.util.Objects;

public final class AcademicReadService {
    private final AcademicReadRepository academics;

    public AcademicReadService(AcademicReadRepository academics) {
        this.academics = Objects.requireNonNull(academics);
    }

    public List<OpenCourseSection> findOpenSections(
            UserSession user, int studentId, String semesterCode, String keyword) throws SQLException {
        requireAcademicReadAccess(user, studentId);
        if (semesterCode == null || semesterCode.isBlank()) {
            throw new IllegalArgumentException("semesterCode must not be blank");
        }
        return academics.findOpenSections(studentId, semesterCode.trim(), keyword);
    }

    public List<RegistrationRecord> findRegistrationHistory(
            UserSession user, int studentId, String semesterCode) throws SQLException {
        requireAcademicReadAccess(user, studentId);
        return academics.findRegistrationHistory(studentId, semesterCode);
    }

    public List<TimetableEntry> findTimetable(
            UserSession user, int studentId, String semesterCode) throws SQLException {
        requireAcademicReadAccess(user, studentId);
        if (semesterCode == null || semesterCode.isBlank()) {
            throw new IllegalArgumentException("semesterCode must not be blank");
        }
        return academics.findTimetable(studentId, semesterCode.trim());
    }

    private static void requireAcademicReadAccess(UserSession user, int studentId) {
        Objects.requireNonNull(user, "user");
        if (studentId <= 0) {
            throw new IllegalArgumentException("studentId must be positive");
        }
        if (user.role() == Role.SINH_VIEN) {
            if (user.studentId() == null || user.studentId() != studentId) {
                throw new SecurityException("Sinh viên chỉ được xem dữ liệu học vụ của mình.");
            }
        } else if (user.role() != Role.PHONG_DAO_TAO && user.role() != Role.QUAN_TRI) {
            throw new SecurityException("Tài khoản không có quyền xem dữ liệu học vụ.");
        }
    }
}
