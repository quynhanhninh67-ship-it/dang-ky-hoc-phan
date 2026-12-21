package vn.utt.dkhp.service;

import org.junit.jupiter.api.Test;
import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.TimetableEntry;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.AcademicReadRepository;

import java.sql.SQLException;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;

class AcademicReadServiceTest {
    @Test
    void studentCanReadOwnHistory() throws Exception {
        FakeAcademicRepository repository = new FakeAcademicRepository();

        List<RegistrationRecord> history = new AcademicReadService(repository)
                .findRegistrationHistory(student(), 42, null);

        assertTrue(history.isEmpty());
        assertEquals(42, repository.studentId);
    }

    @Test
    void studentCanReadOwnTimetable() throws Exception {
        FakeAcademicRepository repository = new FakeAcademicRepository();

        List<TimetableEntry> timetable = new AcademicReadService(repository)
                .findTimetable(student(), 42, " 20261 ");

        assertTrue(timetable.isEmpty());
        assertEquals(42, repository.studentId);
        assertEquals("20261", repository.semesterCode);
    }

    @Test
    void studentCannotReadAnotherStudentsTimetable() {
        FakeAcademicRepository repository = new FakeAcademicRepository();

        assertThrows(SecurityException.class,
                () -> new AcademicReadService(repository).findTimetable(student(), 43, "20261"));
        assertFalse(repository.called);
    }

    @Test
    void studentCannotReadAnotherStudentsOpenSections() {
        FakeAcademicRepository repository = new FakeAcademicRepository();

        assertThrows(SecurityException.class,
                () -> new AcademicReadService(repository).findOpenSections(student(), 43, "20262", ""));
        assertFalse(repository.called);
    }

    @Test
    void lecturerCannotUseStudentAcademicSearch() {
        FakeAcademicRepository repository = new FakeAcademicRepository();
        UserSession lecturer = new UserSession(8, "lecturer", "Lecturer", Role.GIANG_VIEN, null, 2);

        assertThrows(SecurityException.class,
                () -> new AcademicReadService(repository).findRegistrationHistory(lecturer, 42, null));
        assertFalse(repository.called);
    }

    private static UserSession student() {
        return new UserSession(7, "student1", "Student", Role.SINH_VIEN, 42, null);
    }

    private static final class FakeAcademicRepository implements AcademicReadRepository {
        private boolean called;
        private int studentId;
        private String semesterCode;

        @Override
        public List<OpenCourseSection> findOpenSections(int studentId, String semesterCode, String keyword) {
            called = true;
            this.studentId = studentId;
            return List.of();
        }

        @Override
        public List<RegistrationRecord> findRegistrationHistory(int studentId, String semesterCode)
                throws SQLException {
            called = true;
            this.studentId = studentId;
            return List.of();
        }

        @Override
        public List<TimetableEntry> findTimetable(int studentId, String semesterCode) {
            called = true;
            this.studentId = studentId;
            this.semesterCode = semesterCode;
            return List.of();
        }
    }
}
