package vn.utt.dkhp.service;

import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.CourseRegistrationRepository;

import java.sql.SQLException;
import java.util.Objects;
import java.util.UUID;

public final class CourseRegistrationService {
    private final CourseRegistrationRepository registrations;

    public CourseRegistrationService(CourseRegistrationRepository registrations) {
        this.registrations = Objects.requireNonNull(registrations);
    }

    public ProcedureResult register(UserSession user, int studentId, int sectionId, UUID idempotencyKey)
            throws SQLException {
        Objects.requireNonNull(user, "user");
        Objects.requireNonNull(idempotencyKey, "idempotencyKey");
        requirePositive(studentId, "studentId");
        requirePositive(sectionId, "sectionId");

        if (user.role() == Role.SINH_VIEN) {
            if (user.studentId() == null || user.studentId() != studentId) {
                throw new SecurityException("Sinh viên chỉ được đăng ký cho tài khoản của mình.");
            }
        } else if (user.role() != Role.PHONG_DAO_TAO && user.role() != Role.QUAN_TRI) {
            throw new SecurityException("Tài khoản không có quyền đăng ký học phần.");
        }

        return registrations.register(studentId, sectionId, idempotencyKey, user.accountId());
    }

    public ProcedureResult drop(UserSession user, long registrationId, String reason) throws SQLException {
        Objects.requireNonNull(user, "user");
        if (registrationId <= 0) {
            throw new IllegalArgumentException("registrationId must be positive");
        }
        if (user.role() != Role.SINH_VIEN && user.role() != Role.PHONG_DAO_TAO
                && user.role() != Role.QUAN_TRI) {
            throw new SecurityException("Tài khoản không có quyền hủy đăng ký học phần.");
        }
        return registrations.drop(registrationId, reason, user.accountId());
    }

    private static void requirePositive(int value, String name) {
        if (value <= 0) {
            throw new IllegalArgumentException(name + " must be positive");
        }
    }
}
