package vn.utt.dkhp.repository;

import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.ProcedureResult;

import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.SQLException;
import java.sql.Types;
import java.util.UUID;

public final class JdbcCourseRegistrationRepository implements CourseRegistrationRepository {
    @Override
    public ProcedureResult register(int studentId, int sectionId, UUID idempotencyKey, int accountId)
            throws SQLException {
        return SqlRetry.execute(() -> {
            String sql = "{call sp_register_course(?, ?, ?, ?, ?, ?, ?)}";
            try (Connection connection = Database.getConnection();
                 CallableStatement statement = connection.prepareCall(sql)) {
                statement.setInt(1, studentId);
                statement.setInt(2, sectionId);
                statement.setString(3, idempotencyKey.toString());
                statement.setInt(4, accountId);
                statement.registerOutParameter(5, Types.BIGINT);
                statement.registerOutParameter(6, Types.VARCHAR);
                statement.registerOutParameter(7, Types.VARCHAR);
                statement.execute();
                return readResult(statement, true);
            }
        });
    }

    @Override
    public ProcedureResult drop(long registrationId, String reason, int accountId) throws SQLException {
        return SqlRetry.execute(() -> {
            String sql = "{call sp_drop_course(?, ?, ?, ?, ?)}";
            try (Connection connection = Database.getConnection();
                 CallableStatement statement = connection.prepareCall(sql)) {
                statement.setLong(1, registrationId);
                statement.setString(2, reason);
                statement.setInt(3, accountId);
                statement.registerOutParameter(4, Types.VARCHAR);
                statement.registerOutParameter(5, Types.VARCHAR);
                statement.execute();
                return readResult(statement, false);
            }
        });
    }

    private static ProcedureResult readResult(CallableStatement statement, boolean hasRegistrationId)
            throws SQLException {
        Long registrationId = null;
        int codeIndex = hasRegistrationId ? 6 : 4;
        int messageIndex = hasRegistrationId ? 7 : 5;
        if (hasRegistrationId) {
            long value = statement.getLong(5);
            if (!statement.wasNull()) {
                registrationId = value;
            }
        }
        String code = statement.getString(codeIndex);
        String message = statement.getString(messageIndex);
        if (code == null) {
            throw new SQLException("Stored procedure returned no result code");
        }
        return new ProcedureResult(registrationId, code, message);
    }
}
