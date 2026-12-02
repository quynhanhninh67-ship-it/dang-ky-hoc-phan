package vn.utt.dkhp.service;

import at.favre.lib.crypto.bcrypt.BCrypt;
import vn.utt.dkhp.model.StoredAccount;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.AccountRepository;

import java.sql.SQLException;
import java.util.Objects;

public final class AuthenticationService {
    private final AccountRepository accounts;

    public AuthenticationService(AccountRepository accounts) {
        this.accounts = Objects.requireNonNull(accounts);
    }

    public UserSession authenticate(String username, String password)
            throws SQLException, AuthenticationException {
        if (username == null || username.isBlank() || password == null || password.isEmpty()) {
            throw new AuthenticationException();
        }

        StoredAccount account = accounts.findByUsername(username.trim())
                .orElseThrow(AuthenticationException::new);
        boolean passwordMatches = BCrypt.verifyer()
                .verify(password.toCharArray(), account.passwordHash()).verified;
        if (!passwordMatches || !"HOAT_DONG".equals(account.status())) {
            throw new AuthenticationException();
        }

        accounts.updateLastLogin(account.accountId());
        return new UserSession(
                account.accountId(),
                account.username(),
                account.displayName(),
                account.role(),
                account.studentId(),
                account.lecturerId());
    }
}
