package vn.utt.dkhp.model;

public record StoredAccount(
        int accountId,
        String username,
        String passwordHash,
        String status,
        String displayName,
        Role role,
        Integer studentId,
        Integer lecturerId) {
}
