package vn.utt.dkhp.model;

public record OpenCourseSection(
        int sectionId,
        String sectionCode,
        String courseCode,
        String courseName,
        String semesterCode,
        int credits,
        int capacity,
        int enrolled,
        int seatsRemaining,
        String instructor,
        String schedule,
        String missingPrerequisites,
        boolean hasScheduleConflict) {
}
