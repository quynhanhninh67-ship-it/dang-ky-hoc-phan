package vn.utt.dkhp.service;

import org.junit.jupiter.api.Test;
import at.favre.lib.crypto.bcrypt.BCrypt;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.StoredAccount;
import vn.utt.dkhp.repository.AccountRepository;

import java.sql.SQLException;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;

class AuthenticationServiceTest {
    @Test
    void verifiesTheBcryptFormatUsedByDemoSeedAccounts() {
        String demoHash = "$2b$10$SCVMvcpiqdEtdl9CJ3rLre2i57upoT6mXRVjWtSOPN1RDVGAzJksm";

        assertTrue(BCrypt.verifyer().verify("123456".toCharArray(), demoHash).verified);
    }

    @Test
    void authenticatesActiveAccountAndUpdatesLastLogin() throws Exception {
        FakeAccountRepository repository = new FakeAccountRepository(
                account("HOAT_DONG", BCrypt.withDefaults().hashToString(10, "correct horse".toCharArray())));

        var session = new AuthenticationService(repository).authenticate("student1", "correct horse");

        assertEquals(7, session.accountId());
        assertEquals(Role.SINH_VIEN, session.role());
        assertEquals(42, session.studentId());
        assertTrue(repository.lastLoginUpdated);
    }

    @Test
    void rejectsWrongPasswordWithoutUpdatingLastLogin() {
        FakeAccountRepository repository = new FakeAccountRepository(
                account("HOAT_DONG", BCrypt.withDefaults().hashToString(10, "right".toCharArray())));

        assertThrows(AuthenticationException.class,
                () -> new AuthenticationService(repository).authenticate("student1", "wrong"));
        assertFalse(repository.lastLoginUpdated);
    }

    @Test
    void rejectsLockedAccount() {
        FakeAccountRepository repository = new FakeAccountRepository(
                account("KHOA", BCrypt.withDefaults().hashToString(10, "right".toCharArray())));

        assertThrows(AuthenticationException.class,
                () -> new AuthenticationService(repository).authenticate("student1", "right"));
        assertFalse(repository.lastLoginUpdated);
    }

    private static StoredAccount account(String status, String hash) {
        return new StoredAccount(7, "student1", hash, status, "Sinh viên thử nghiệm",
                Role.SINH_VIEN, 42, null);
    }

    private static final class FakeAccountRepository implements AccountRepository {
        private final StoredAccount account;
        private boolean lastLoginUpdated;

        private FakeAccountRepository(StoredAccount account) {
            this.account = account;
        }

        @Override
        public Optional<StoredAccount> findByUsername(String username) {
            return "student1".equals(username) ? Optional.of(account) : Optional.empty();
        }

        @Override
        public void updateLastLogin(int accountId) throws SQLException {
            if (accountId != account.accountId()) {
                throw new SQLException("Unexpected account");
            }
            lastLoginUpdated = true;
        }
    }
}
