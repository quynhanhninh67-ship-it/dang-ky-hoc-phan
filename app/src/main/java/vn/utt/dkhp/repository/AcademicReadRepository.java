package vn.utt.dkhp.repository;

import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.TimetableEntry;

import java.sql.SQLException;
import java.util.List;

public interface AcademicReadRepository {
    List<OpenCourseSection> findOpenSections(int studentId, String semesterCode, String keyword)
            throws SQLException;

    List<RegistrationRecord> findRegistrationHistory(int studentId, String semesterCode)
            throws SQLException;

    List<TimetableEntry> findTimetable(int studentId, String semesterCode) throws SQLException;
}
