package vn.utt.dkhp.repository;

import vn.utt.dkhp.model.ProcedureResult;

import java.sql.SQLException;
import java.util.UUID;

public interface CourseRegistrationRepository {
    ProcedureResult register(int studentId, int sectionId, UUID idempotencyKey, int accountId)
            throws SQLException;

    ProcedureResult drop(long registrationId, String reason, int accountId) throws SQLException;
}
