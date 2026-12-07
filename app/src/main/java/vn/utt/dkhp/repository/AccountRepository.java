package vn.utt.dkhp.repository;

import vn.utt.dkhp.model.StoredAccount;

import java.sql.SQLException;
import java.util.Optional;

public interface AccountRepository {
    Optional<StoredAccount> findByUsername(String username) throws SQLException;

    void updateLastLogin(int accountId) throws SQLException;
}
