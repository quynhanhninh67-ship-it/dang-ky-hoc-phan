package vn.utt.dkhp.repository;

import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.StoredAccount;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Optional;

public final class JdbcAccountRepository implements AccountRepository {
    private static final String FIND_BY_USERNAME = """
            SELECT tk.tai_khoan_id, tk.ten_dang_nhap, tk.mat_khau_hash, tk.trang_thai,
                   tk.vai_tro, tk.sinh_vien_id, tk.giang_vien_id,
                   COALESCE(tk.ten_hien_thi,
                            CONCAT(sv.ho_dem, ' ', sv.ten),
                            CONCAT(gv.hoc_vi, ' ', gv.ho_dem, ' ', gv.ten),
                            tk.ten_dang_nhap) AS ten_hien_thi
            FROM tai_khoan tk
            LEFT JOIN sinh_vien sv ON sv.sinh_vien_id = tk.sinh_vien_id
            LEFT JOIN giang_vien gv ON gv.giang_vien_id = tk.giang_vien_id
            WHERE tk.ten_dang_nhap = ?
            """;

    @Override
    public Optional<StoredAccount> findByUsername(String username) throws SQLException {
        try (Connection connection = Database.getConnection();
             PreparedStatement statement = connection.prepareStatement(FIND_BY_USERNAME)) {
            statement.setString(1, username);
            try (ResultSet result = statement.executeQuery()) {
                if (!result.next()) {
                    return Optional.empty();
                }
                return Optional.of(new StoredAccount(
                        result.getInt("tai_khoan_id"),
                        result.getString("ten_dang_nhap"),
                        result.getString("mat_khau_hash"),
                        result.getString("trang_thai"),
                        result.getString("ten_hien_thi"),
                        Role.valueOf(result.getString("vai_tro")),
                        nullableInt(result, "sinh_vien_id"),
                        nullableInt(result, "giang_vien_id")));
            }
        }
    }

    @Override
    public void updateLastLogin(int accountId) throws SQLException {
        String sql = "UPDATE tai_khoan SET lan_dang_nhap_cuoi = CURRENT_TIMESTAMP "
                + "WHERE tai_khoan_id = ? AND trang_thai = 'HOAT_DONG'";
        try (Connection connection = Database.getConnection();
             PreparedStatement statement = connection.prepareStatement(sql)) {
            statement.setInt(1, accountId);
            if (statement.executeUpdate() != 1) {
                throw new SQLException("Account is no longer active");
            }
        }
    }

    private static Integer nullableInt(ResultSet result, String column) throws SQLException {
        int value = result.getInt(column);
        return result.wasNull() ? null : value;
    }
}
