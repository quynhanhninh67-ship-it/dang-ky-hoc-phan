package vn.utt.dkhp.model;

public record TimetableEntry(
        int weekday,
        String weekdayName,
        int startPeriod,
        int endPeriod,
        int startWeek,
        int endWeek,
        String courseCode,
        String courseName,
        int credits,
        String sectionCode,
        String roomCode,
        String roomType,
        String instructor) {
}
