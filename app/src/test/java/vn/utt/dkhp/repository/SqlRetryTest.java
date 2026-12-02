package vn.utt.dkhp.repository;

import org.junit.jupiter.api.Test;

import java.sql.SQLException;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

class SqlRetryTest {
    @Test
    void retriesDeadlocksAndReturnsSuccessfulAttempt() throws Exception {
        AtomicInteger attempts = new AtomicInteger();

        String result = SqlRetry.execute(() -> {
            if (attempts.incrementAndGet() < 3) {
                throw new SQLException("Deadlock found", "40001", 1213);
            }
            return "ok";
        });

        assertEquals("ok", result);
        assertEquals(3, attempts.get());
    }

    @Test
    void doesNotRetryOtherSqlErrors() {
        AtomicInteger attempts = new AtomicInteger();

        SQLException error = assertThrows(SQLException.class,
                () -> SqlRetry.execute(() -> {
                    attempts.incrementAndGet();
                    throw new SQLException("Duplicate key", "23000", 1062);
                }));

        assertEquals(1062, error.getErrorCode());
        assertEquals(1, attempts.get());
    }

    @Test
    void stopsAfterMaximumAttempts() {
        AtomicInteger attempts = new AtomicInteger();

        assertThrows(SQLException.class,
                () -> SqlRetry.execute(() -> {
                    attempts.incrementAndGet();
                    throw new SQLException("Deadlock found", "40001", 1213);
                }));

        assertEquals(3, attempts.get());
    }
}
