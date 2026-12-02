package vn.utt.dkhp.model;

import java.math.BigDecimal;
import java.time.LocalDateTime;

public record RegistrationRecord(
        long registrationId,
        String semesterCode,
        String sectionCode,
        String courseCode,
        String courseName,
        int credits,
        String status,
        LocalDateTime registeredAt,
        LocalDateTime droppedAt,
        String dropReason,
        BigDecimal finalScore) {
}
