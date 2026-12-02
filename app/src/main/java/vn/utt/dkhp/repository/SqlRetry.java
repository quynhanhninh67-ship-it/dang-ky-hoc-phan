package vn.utt.dkhp.repository;

import java.sql.SQLException;

final class SqlRetry {
    private static final int MAX_ATTEMPTS = 3;

    private SqlRetry() {
    }

    static <T> T execute(SqlOperation<T> operation) throws SQLException {
        for (int attempt = 1; ; attempt++) {
            try {
                return operation.run();
            } catch (SQLException exception) {
                if (attempt >= MAX_ATTEMPTS || !isTransactionConflict(exception)) {
                    throw exception;
                }
                try {
                    Thread.sleep(50L * attempt);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    SQLException failure = new SQLException("Interrupted while retrying a database transaction",
                            "HY008", interrupted);
                    failure.addSuppressed(exception);
                    throw failure;
                }
            }
        }
    }

    private static boolean isTransactionConflict(SQLException exception) {
        for (SQLException current = exception; current != null; current = current.getNextException()) {
            String state = current.getSQLState();
            if (current.getErrorCode() == 1213 || current.getErrorCode() == 1205
                    || (state != null && state.startsWith("40"))) {
                return true;
            }
        }
        return false;
    }

    @FunctionalInterface
    interface SqlOperation<T> {
        T run() throws SQLException;
    }
}
