package vn.utt.dkhp.model;

public record UserSession(
        int accountId,
        String username,
        String displayName,
        Role role,
        Integer studentId,
        Integer lecturerId) {
}
