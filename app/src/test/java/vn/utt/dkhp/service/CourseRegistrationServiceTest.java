package vn.utt.dkhp.service;

import org.junit.jupiter.api.Test;
import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.CourseRegistrationRepository;

import java.util.UUID;

import static org.junit.jupiter.api.Assertions.*;

class CourseRegistrationServiceTest {
    @Test
    void studentCanRegisterOnlyForTheirOwnAccount() throws Exception {
        FakeRegistrationRepository repository = new FakeRegistrationRepository();
        CourseRegistrationService service = new CourseRegistrationService(repository);

        ProcedureResult result = service.register(student(), 42, 12, UUID.randomUUID());

        assertEquals("THANH_CONG", result.code());
        assertEquals(42, repository.studentId);
        assertEquals(12, repository.sectionId);
        assertEquals(7, repository.accountId);
    }

    @Test
    void rejectsRegisteringForAnotherStudentBeforeCallingDatabase() {
        FakeRegistrationRepository repository = new FakeRegistrationRepository();
        CourseRegistrationService service = new CourseRegistrationService(repository);

        assertThrows(SecurityException.class,
                () -> service.register(student(), 43, 12, UUID.randomUUID()));
        assertFalse(repository.called);
    }

    @Test
    void rejectsLecturerFromRegistering() {
        FakeRegistrationRepository repository = new FakeRegistrationRepository();
        UserSession lecturer = new UserSession(8, "lecturer", "Lecturer", Role.GIANG_VIEN, null, 2);

        assertThrows(SecurityException.class,
                () -> new CourseRegistrationService(repository).register(lecturer, 42, 12, UUID.randomUUID()));
        assertFalse(repository.called);
    }

    private static UserSession student() {
        return new UserSession(7, "student1", "Student", Role.SINH_VIEN, 42, null);
    }

    private static final class FakeRegistrationRepository implements CourseRegistrationRepository {
        private boolean called;
        private int studentId;
        private int sectionId;
        private int accountId;

        @Override
        public ProcedureResult register(int studentId, int sectionId, UUID idempotencyKey, int accountId) {
            called = true;
            this.studentId = studentId;
            this.sectionId = sectionId;
            this.accountId = accountId;
            return new ProcedureResult(99L, "THANH_CONG", "Đăng ký thành công");
        }

        @Override
        public ProcedureResult drop(long registrationId, String reason, int accountId) {
            called = true;
            return new ProcedureResult(null, "THANH_CONG", "Hủy đăng ký thành công");
        }
    }
}
