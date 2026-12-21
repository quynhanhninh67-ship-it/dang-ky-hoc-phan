package vn.utt.dkhp.repository;

import org.junit.jupiter.api.Test;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;
import static org.junit.jupiter.api.Assertions.assertThrows;

class StudentViewRepositoryTest {
    private final StudentViewRepository views = new StudentViewRepository();

    @Test void rejectLecturerBeforeTimetableQuery() {
        var lecturer = new UserSession(1, "gv", "Giảng viên", Role.GIANG_VIEN, null, 1);
        assertThrows(SecurityException.class, () -> views.timetable(lecturer, "20261"));
    }

    @Test void rejectStudentWithoutIdBeforeGradesQuery() {
        var invalid = new UserSession(1, "sv", "Sinh viên", Role.SINH_VIEN, null, null);
        assertThrows(SecurityException.class, () -> views.grades(invalid, null));
    }

    @Test void rejectUnauthenticatedBeforeTermQuery() {
        assertThrows(SecurityException.class, () -> views.terms(null));
    }

    @Test void rejectAdminInStudentOnlyRepository() {
        var administrator = new UserSession(1, "admin", "Quản trị", Role.QUAN_TRI, null, null);
        assertThrows(SecurityException.class, () -> views.grades(administrator, "20261"));
    }
}
