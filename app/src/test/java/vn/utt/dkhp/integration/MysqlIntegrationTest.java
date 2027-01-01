package vn.utt.dkhp.integration;

import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.containers.MySQLContainer;
import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.JdbcAccountRepository;
import vn.utt.dkhp.repository.JdbcAcademicReadRepository;
import vn.utt.dkhp.repository.JdbcCourseRegistrationRepository;
import vn.utt.dkhp.service.AcademicReadService;
import vn.utt.dkhp.service.AuthenticationException;
import vn.utt.dkhp.service.AuthenticationService;
import vn.utt.dkhp.service.CourseRegistrationService;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.*;

@Testcontainers(disabledWithoutDocker = true)
class MysqlIntegrationTest {
    private static final String DATABASE = "dang_ky_hoc_phan";
    private static final String APP_PASSWORD = "change_me_app_password";
    private static final String ROOT_PASSWORD = APP_PASSWORD;

    @Container
    private static final MySQLContainer<?> MYSQL = new MySQLContainer<>("mysql:8.0.36")
            .withDatabaseName(DATABASE)
            .withUsername("app_rw")
            .withPassword(APP_PASSWORD)
            .withEnv("MYSQL_ROOT_PASSWORD", ROOT_PASSWORD)
            .withCommand("mysqld", "--character-set-server=utf8mb4", "--collation-server=utf8mb4_unicode_ci", "--init-connect=SET @ctx_thoi_diem='2026-12-01 10:00:00'").withLogConsumer(frame -> System.out.print(frame.getUtf8String()));

    private static final String[] DATABASE_SCRIPTS = {
            "database/seed/02_seed_demo.sql",
            "database/programmability/functions.sql",
            "database/programmability/views.sql",
            "database/programmability/triggers.sql",
            "database/programmability/procedures.sql",
            "database/performance/indexes.sql",
            "database/security/roles_and_grants.sql"
    };

    private static Path repositoryRoot;

    @BeforeAll
    static void initializeDatabase() throws Exception {
        repositoryRoot = findRepositoryRoot();
        // DDL được Flyway quản lý và chạy thật trên MySQL mới của Testcontainers.
        var flyway = org.flywaydb.core.Flyway.configure()
                .dataSource(rootJdbcUrl(), "root", ROOT_PASSWORD)
                .locations("filesystem:" + repositoryRoot.resolve("database/migrations/flyway"))
                .defaultSchema(DATABASE)
                .baselineOnMigrate(false)
                .cleanDisabled(true)
                .load();
        assertEquals(1, flyway.migrate().migrationsExecuted, "Flyway must apply V1");
        flyway.validate();
        assertEquals(0, flyway.migrate().migrationsExecuted, "V1 must not be reapplied");
        try (Connection connection = openRootConnection()) {
            try (var st = connection.createStatement();
                 var rows = st.executeQuery("""
                         SELECT COUNT(*) FROM information_schema.tables
                         WHERE table_schema = 'dang_ky_hoc_phan' AND table_type = 'BASE TABLE'
                           AND table_name <> 'flyway_schema_history'
                         """)) {
                assertTrue(rows.next());
                assertEquals(20, rows.getInt(1));
            }
            System.out.println("PASS Flyway: V1 applied, checksum validated, 20 business tables; rerun applied 0 migrations");

            for (String script : DATABASE_SCRIPTS) {
                executeScript(connection, repositoryRoot.resolve(script));
            }
            createRegistrationFixture(connection);
        }

        System.setProperty("DB_HOST", MYSQL.getHost());
        System.setProperty("DB_PORT", Integer.toString(MYSQL.getMappedPort(3306)));
        System.setProperty("DB_NAME", DATABASE);
        System.setProperty("DB_APP_USER", "app_rw");
        System.setProperty("DB_APP_PASSWORD", APP_PASSWORD);
    }

    @AfterAll
    static void clearDatabaseProperties() {
        for (String name : List.of("DB_HOST", "DB_PORT", "DB_NAME", "DB_APP_USER", "DB_APP_PASSWORD")) {
            System.clearProperty(name);
        }
    }

    @Test
    void authenticatesDemoStudentAndRejectsIncorrectPassword() throws Exception {
        AuthenticationService authentication = new AuthenticationService(new JdbcAccountRepository());
        UserSession student = authentication.authenticate("2401010001", "123456");

        assertEquals(Role.SINH_VIEN, student.role());
        assertEquals(1, student.studentId());
        assertEquals("Nguyễn Văn An", student.displayName());
        assertThrows(AuthenticationException.class,
                () -> authentication.authenticate("2401010001", "not-the-password"));
    }

    @Test
    void listsAndFiltersOpenSectionsAndReadsRegistrationHistory() throws Exception {
        UserSession student = authenticateStudent();
        AcademicReadService academics = new AcademicReadService(new JdbcAcademicReadRepository());

        List<OpenCourseSection> sections =
                academics.findOpenSections(student, student.studentId(), "20262", "");
        List<OpenCourseSection> filtered =
                academics.findOpenSections(student, student.studentId(), "20262", "IT3106");
        List<RegistrationRecord> history =
                academics.findRegistrationHistory(student, student.studentId(), "20262");
        var timetable = academics.findTimetable(student, student.studentId(), "20261");

        assertFalse(sections.isEmpty());
        assertFalse(filtered.isEmpty());
        assertTrue(filtered.stream().allMatch(section -> section.courseCode().contains("IT3106")
                || section.courseName().contains("IT3106")));
        assertFalse(history.isEmpty());
        assertFalse(timetable.isEmpty());
        for (RegistrationRecord record : history) {
            if (record.finalScore() != null) {
                assertTrue(isGradePublished(student.studentId(), record.registrationId()));
            }
        }
    }

    @Test
    void serviceRejectsAcademicDataForAnotherStudent() throws Exception {
        UserSession student = authenticateStudent();
        AcademicReadService academics = new AcademicReadService(new JdbcAcademicReadRepository());

        assertThrows(SecurityException.class,
                () -> academics.findRegistrationHistory(student, 13, "20262"));
    }

    @Test
    void registrationUsesProcedureAndIdempotencyAndDropIsAppliedOnce() throws Exception {
        UserSession student = authenticateStudent();
        CourseRegistrationService registrations =
                new CourseRegistrationService(new JdbcCourseRegistrationRepository());
        int sectionId = findRegistrationFixtureId();
        UUID requestId = UUID.fromString("33333333-3333-4333-8333-333333333333");

        int initialCount = countActiveRegistrations(sectionId);
        int initialCounter = queryInt("SELECT si_so_hien_tai FROM lop_hoc_phan WHERE lop_hp_id = " + sectionId);
        ProcedureResult registered =
                registrations.register(student, student.studentId(), sectionId, requestId);
        ProcedureResult duplicate =
                registrations.register(student, student.studentId(), sectionId, requestId);

        assertEquals("THANH_CONG", registered.code());
        assertEquals("DA_XU_LY", duplicate.code());
        assertEquals(registered.registrationId(), duplicate.registrationId());

        assertNotNull(registered.registrationId());
        assertEquals(initialCount + 1, countActiveRegistrations(sectionId));
        assertEquals(initialCounter + 1, queryInt("SELECT si_so_hien_tai FROM lop_hoc_phan WHERE lop_hp_id = " + sectionId));
        long registrationId = registered.registrationId();
        int countBeforeDrop = countActiveRegistrations(sectionId);
        ProcedureResult dropped = registrations.drop(student, registrationId, "Kiểm thử Testcontainers");
        ProcedureResult repeatedDrop = registrations.drop(student, registrationId, "Hủy lặp");

        assertEquals("THANH_CONG", dropped.code());
        assertEquals("DA_XU_LY", repeatedDrop.code());
        assertEquals(countBeforeDrop - 1, countActiveRegistrations(sectionId));
        assertEquals(initialCounter, queryInt("SELECT si_so_hien_tai FROM lop_hoc_phan WHERE lop_hp_id = " + sectionId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM audit_logs WHERE bang_tac_dong = 'dang_ky' AND khoa_ban_ghi = '" + registrationId + "' AND hanh_dong = 'DANG_KY'"));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM audit_logs WHERE bang_tac_dong = 'dang_ky' AND khoa_ban_ghi = '" + registrationId + "' AND hanh_dong = 'HUY_DANG_KY'"));
    }


    @Test
    void rejectsUnknownAccount() {
        var authentication = new AuthenticationService(new JdbcAccountRepository());
        assertThrows(AuthenticationException.class,
                () -> authentication.authenticate("dt04-no-such-account", "123456"));
    }

    @Test
    void trainingOfficeCanReadStudentHistory() throws Exception {
        UserSession office = new AuthenticationService(new JdbcAccountRepository())
                .authenticate("phongdaotao", "123456");
        assertEquals(Role.PHONG_DAO_TAO, office.role());
        var history = new AcademicReadService(new JdbcAcademicReadRepository())
                .findRegistrationHistory(office, 1, "20252");
        assertEquals(5, history.size());
        assertTrue(history.stream().allMatch(record -> "20252".equals(record.semesterCode())));
    }

    @Test
    void unmatchedCourseSearchReturnsEmptyList() throws Exception {
        UserSession student = authenticateStudent();
        var academics = new AcademicReadService(new JdbcAcademicReadRepository());
        assertTrue(academics.findOpenSections(student, student.studentId(), "20262",
                "DT04-NO-SUCH-COURSE").isEmpty());
    }

    @Test
    void openSectionListExcludesAlreadyPassedCourse() throws Exception {
        UserSession student = authenticateStudent();
        var academics = new AcademicReadService(new JdbcAcademicReadRepository());
        var sections = academics.findOpenSections(student, student.studentId(), "20262", "");
        assertFalse(sections.isEmpty());
        assertTrue(sections.stream().noneMatch(section -> "IT2005".equals(section.courseCode())));
        assertTrue(sections.stream().anyMatch(section -> "IT3106".equals(section.courseCode())));
    }

    @Test
    void publishedGradeIsCalculatedFromStoredScores() throws Exception {
        UserSession student = authenticateStudent();
        var history = new AcademicReadService(new JdbcAcademicReadRepository())
                .findRegistrationHistory(student, student.studentId(), "20252");
        RegistrationRecord result = history.stream()
                .filter(record -> record.registrationId() == 472L).findFirst().orElseThrow();
        assertEquals("IT2005", result.courseCode());
        assertNotNull(result.finalScore());
        assertEquals(0, new java.math.BigDecimal("7.5").compareTo(result.finalScore()));
        assertTrue(isGradePublished(student.studentId(), result.registrationId()));
    }

    @Test
    void unpublishedGradesAreNotExposedAsFinalScores() throws Exception {
        UserSession student = authenticateStudent();
        var history = new AcademicReadService(new JdbcAcademicReadRepository())
                .findRegistrationHistory(student, student.studentId(), "20261");
        assertEquals(4, history.size());
        assertTrue(history.stream().anyMatch(record -> record.registrationId() == 684L));
        assertTrue(history.stream().allMatch(record -> record.finalScore() == null));
        assertFalse(isGradePublished(student.studentId(), 684L));
    }

    @Test
    void timetableReturnsExpectedSessionsInOrder() throws Exception {
        UserSession student = authenticateStudent();
        var timetable = new AcademicReadService(new JdbcAcademicReadRepository())
                .findTimetable(student, student.studentId(), "20261");
        assertEquals(5, timetable.size());
        assertEquals(4, timetable.get(0).weekday());
        assertEquals(7, timetable.get(0).startPeriod());
        assertEquals("IT3101-20261-01", timetable.get(0).sectionCode());
        assertEquals(2L, timetable.stream().filter(entry -> "IT3101".equals(entry.courseCode())).count());
        for (int i = 1; i < timetable.size(); i++) {
            var previous = timetable.get(i - 1);
            var current = timetable.get(i);
            assertTrue(previous.weekday() < current.weekday()
                    || (previous.weekday() == current.weekday()
                    && previous.startPeriod() <= current.startPeriod()));
        }
    }

    @Test
    void activeStudentHoldBlocksRegistration() throws Exception {
        UserSession student = new AuthenticationService(new JdbcAccountRepository())
                .authenticate("2503060001", "123456");
        assertRegistrationRejected(student, 86, UUID.randomUUID(), "LOI_BR04_BI_KHOA");
    }

    @Test
    void registrationOutsideCohortWindowIsRejected() throws Exception {
        assertRegistrationRejected(authenticateStudent(), 65, UUID.randomUUID(), "LOI_BR03_NGOAI_DOT");
    }

    @Test
    void registrationForPreviouslyPassedCourseIsRejected() throws Exception {
        assertRegistrationRejected(authenticateStudent(), 77, UUID.randomUUID(), "LOI_BR05_DA_DAT");
    }

    @Test
    void newRequestForAlreadyRegisteredSectionDoesNotAddSeat() throws Exception {
        assertRegistrationRejected(authenticateStudent(), 80, UUID.randomUUID(), "LOI_DA_DANG_KY");
    }

    @Test
    void reusedIdempotencyKeyForDifferentSectionIsRejected() throws Exception {
        UUID key = UUID.fromString("1879530a-b410-4000-b43b-af89e3007a62");
        assertRegistrationRejected(authenticateStudent(), findRegistrationFixtureId(),
                key, "LOI_BR16_KHOA_TRUNG");
    }

    @Test
    void lockedSectionDoesNotAcceptRegistration() throws Exception {
        assertRegistrationRejected(authenticateStudent(), findSectionId("IT3108-20262-T02"),
                UUID.randomUUID(), "LOI_BR08_HET_CHO");
    }

    @Test
    void secondGroupOfSameCourseIsRejected() throws Exception {
        assertRegistrationRejected(authenticateStudent(), findSectionId("IT3102-20262-T03"),
                UUID.randomUUID(), "LOI_BR07_TRUNG_MON");
    }

    @Test
    void cannotCancelAnotherStudentsRegistration() throws Exception {
        UserSession student = authenticateStudent();
        var registrations = new CourseRegistrationService(new JdbcCourseRegistrationRepository());
        int before = countActiveRegistrations(80);
        ProcedureResult result = registrations.drop(student, 858L, "Unauthorized cancellation test");
        assertEquals("LOI_BR01_KHONG_CO_QUYEN", result.code());
        assertEquals(before, countActiveRegistrations(80));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM dang_ky WHERE dang_ky_id = 858 AND trang_thai = 'DA_DANG_KY'"));
    }

    @Test
    void cannotCancelAfterSemesterDeadline() throws Exception {
        UserSession student = authenticateStudent();
        var registrations = new CourseRegistrationService(new JdbcCourseRegistrationRepository());
        int before = countActiveRegistrations(45);
        ProcedureResult result = registrations.drop(student, 472L, "Late cancellation test");
        assertEquals("LOI_BR11_QUA_HAN", result.code());
        assertEquals(before, countActiveRegistrations(45));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM dang_ky WHERE dang_ky_id = 472 AND trang_thai = 'DA_DANG_KY'"));
    }

    @Test
    void applicationDatabaseRoleCannotUpdateRegistrationDirectly() throws Exception {
        // A direct no-op UPDATE must also be denied by the database role.
        try (Connection connection = vn.utt.dkhp.config.Database.getConnection();
             Statement statement = connection.createStatement()) {
            SQLException failure = assertThrows(SQLException.class, () -> statement.executeUpdate(
                    "UPDATE dang_ky SET trang_thai = trang_thai WHERE dang_ky_id = 855"));
            assertTrue(failure.getErrorCode() == 1142 || failure.getErrorCode() == 1143,
                    "Expected MySQL privilege denial, got: " + failure.getErrorCode());
        }
        assertEquals(1, queryInt("SELECT COUNT(*) FROM dang_ky WHERE dang_ky_id = 855 AND trang_thai = 'DA_DANG_KY'"));
    }

    @Test
    void staffAdminCanReadAccountsWithoutPasswordHashes() throws Exception {
        var admin = staff("admin");
        assertEquals(Role.QUAN_TRI, admin.role());
        var repo = new vn.utt.dkhp.repository.StaffRepository(admin);
        var accounts = repo.load(vn.utt.dkhp.repository.StaffCatalog.ACCOUNT);
        assertFalse(accounts.rows().isEmpty());
        assertFalse(accounts.columns().contains("mat_khau_hash"));
        assertThrows(SecurityException.class, () ->
                repo.load(vn.utt.dkhp.repository.StaffCatalog.PROFILE));
    }

    @Test
    void educationOfficeCanReadCatalogButNotAccounts() throws Exception {
        var repo = new vn.utt.dkhp.repository.StaffRepository(staff("phongdaotao"));
        assertFalse(repo.load(vn.utt.dkhp.repository.StaffCatalog.COURSE).rows().isEmpty());
        assertThrows(SecurityException.class, () -> repo.load(vn.utt.dkhp.repository.StaffCatalog.ACCOUNT));
    }

    @Test
    void lecturerOnlySeesAssignedSections() throws Exception {
        var lecturer = staff("gv0001");
        assertEquals(Role.GIANG_VIEN, lecturer.role());
        var repo = new vn.utt.dkhp.repository.StaffRepository(lecturer);
        var sections = repo.load(vn.utt.dkhp.repository.StaffCatalog.LECTURER_CLASSES);
        assertEquals(queryInt("SELECT COUNT(*) FROM lop_hoc_phan WHERE giang_vien_id=" + lecturer.lecturerId()), sections.rows().size());
        int other = queryInt("SELECT MIN(lop_hp_id) FROM lop_hoc_phan WHERE giang_vien_id <> " + lecturer.lecturerId());
        assertTrue(repo.roster(other).rows().isEmpty());
        assertFalse(repo.publish(other).ok());
    }

    @Test
    void studentCannotUseStaffPages() throws Exception {
        var repo = new vn.utt.dkhp.repository.StaffRepository(authenticateStudent());
        assertThrows(SecurityException.class, () -> repo.load(vn.utt.dkhp.repository.StaffCatalog.COURSE));
        assertThrows(SecurityException.class, () -> repo.roster(1));
    }

    @Test
    void officeCreatesAndDisablesDemoRoom() throws Exception {
        var repo = new vn.utt.dkhp.repository.StaffRepository(staff("phongdaotao"));
        var values = new java.util.HashMap<>(java.util.Map.of("ma_phong","TST-ROOM","toa_nha","TST","tang","1",
                "suc_chua","45","loai_phong","LY_THUYET","is_active","1"));
        repo.save(vn.utt.dkhp.repository.StaffCatalog.ROOM,null,values,null);
        int id = queryInt("SELECT phong_id FROM phong_hoc WHERE ma_phong='TST-ROOM'");
        values.put("is_active","0");
        repo.save(vn.utt.dkhp.repository.StaffCatalog.ROOM,new Object[]{id},values,null);
        assertEquals(0,queryInt("SELECT is_active FROM phong_hoc WHERE phong_id="+id));
    }

    @Test
    void officeCreatesOpensAndStartsDemoTerm() throws Exception {
        var repo = new vn.utt.dkhp.repository.StaffRepository(staff("phongdaotao"));
        repo.save(vn.utt.dkhp.repository.StaffCatalog.TERM,null,java.util.Map.of(
                "ma_hoc_ky","20971","nam_hoc","2097-2098","so_thu_tu","1","ngay_bat_dau","2097-09-01",
                "ngay_ket_thuc","2098-01-20","han_huy_dang_ky","2097-10-01 00:00:00",
                "tin_chi_toi_thieu","10","tin_chi_toi_da","25"),null);
        int termId = queryInt("SELECT hoc_ky_id FROM hoc_ky WHERE ma_hoc_ky='20971'");
        assertFalse(repo.phase(termId,"DANG_HOC").ok());
        assertTrue(repo.phase(termId,"MO_DANG_KY").ok());
        assertTrue(repo.phase(termId,"DANG_HOC").ok());
        assertEquals(1,queryInt("SELECT COUNT(*) FROM hoc_ky WHERE hoc_ky_id="+termId+" AND trang_thai='DANG_HOC'"));
    }

    @Test
    void adminCreatesAndLocksDemoAccount() throws Exception {
        var repo = new vn.utt.dkhp.repository.StaffRepository(staff("admin"));
        var values = new java.util.HashMap<>(java.util.Map.of("ten_dang_nhap","dt04-test-admin",
                "vai_tro","QUAN_TRI","ten_hien_thi","Tài khoản kiểm thử","sinh_vien_id","",
                "giang_vien_id","","trang_thai","HOAT_DONG"));
        String secret = "Demo-test-942!";
        repo.save(vn.utt.dkhp.repository.StaffCatalog.ACCOUNT,null,values,secret.toCharArray());
        var auth = new AuthenticationService(new JdbcAccountRepository());
        var account = auth.authenticate("dt04-test-admin",secret);
        assertEquals(Role.QUAN_TRI,account.role());
        values.put("trang_thai","KHOA");
        repo.save(vn.utt.dkhp.repository.StaffCatalog.ACCOUNT,new Object[]{account.accountId()},values,null);
        assertThrows(AuthenticationException.class,()->auth.authenticate("dt04-test-admin",secret));
        assertTrue(queryInt("SELECT COUNT(*) FROM audit_logs WHERE hanh_dong='PHAN_QUYEN' AND khoa_ban_ghi='"+account.accountId()+"'") >= 2);
    }

    @Test
    void lecturerEntersPublishesAndOfficeAdjustsDemoGrade() throws Exception {
        // Isolated fixtures in a separate term, not the student/term checked by existing tests.
        try(Connection c=openRootConnection(); Statement st=c.createStatement()) {
            st.executeUpdate("INSERT INTO hoc_ky(ma_hoc_ky,nam_hoc,so_thu_tu,ngay_bat_dau,ngay_ket_thuc,han_huy_dang_ky,trang_thai) VALUES('20972','2097-2098',2,'2098-02-01','2098-06-30','2098-02-10 00:00:00','DANG_HOC')");
            st.executeUpdate("INSERT INTO dot_dang_ky(hoc_ky_id,ten_dot,bat_dau,ket_thuc) SELECT hoc_ky_id,'TEST-GRADE','2098-01-01 00:00:00','2098-01-10 00:00:00' FROM hoc_ky WHERE ma_hoc_ky='20972'");
            st.executeUpdate("INSERT INTO lop_hoc_phan(ma_lop_hp,hoc_phan_id,hoc_ky_id,nhom,giang_vien_id,trang_thai) SELECT 'TEST-GRADE-20972',(SELECT MIN(hoc_phan_id) FROM hoc_phan),hoc_ky_id,1,1,'DANG_HOC' FROM hoc_ky WHERE ma_hoc_ky='20972'");
int sv = queryInt("SELECT MAX(sinh_vien_id) FROM sinh_vien");
int lhp = queryInt("SELECT lop_hp_id FROM lop_hoc_phan WHERE ma_lop_hp='TEST-GRADE-20972'");
int dot = queryInt("SELECT dot_id FROM dot_dang_ky WHERE ten_dot='TEST-GRADE'");
st.executeUpdate("INSERT INTO dang_ky(sinh_vien_id,lop_hp_id,dot_id) VALUES (" + sv + "," + lhp + "," + dot + ")");        }
        long section = queryInt("SELECT lop_hp_id FROM lop_hoc_phan WHERE ma_lop_hp='TEST-GRADE-20972'");
        long registration = queryInt("SELECT dang_ky_id FROM dang_ky WHERE lop_hp_id="+section);
        var lecturer = new vn.utt.dkhp.repository.StaffRepository(staff("gv0001"));
        var qt = new java.math.BigDecimal("8.00");
        var thi = new java.math.BigDecimal("7.50");
        lecturer.enterGrade(registration,qt,thi,1,"Kiểm thử");
        assertTrue(lecturer.publish(section).ok());
        assertThrows(SecurityException.class,()->lecturer.enterGrade(registration,qt,thi,1,"Không được sửa"));
        var office = new vn.utt.dkhp.repository.StaffRepository(staff("phongdaotao"));
        assertTrue(office.adjust(registration,new java.math.BigDecimal("8.50"),thi,"Kiểm thử phúc khảo").ok());
        assertEquals(1,queryInt("SELECT COUNT(*) FROM ket_qua_hoc_tap WHERE dang_ky_id="+registration+" AND diem_qua_trinh=8.50"));
        assertTrue(office.closeTerm(queryInt("SELECT hoc_ky_id FROM hoc_ky WHERE ma_hoc_ky='20972'")).ok());
    }

    @Test
    void ormReadsSixOperationsAndApiRestrictsAccounts() throws Exception {
        String studentAuth = basic("2401010001");
        try (var api = new vn.utt.dkhp.api.ApiServer("127.0.0.1", 0)) {
            var terms = apiRequest(api.port(), "/api/terms", studentAuth, null);
            assertEquals(200, terms.statusCode(), terms.body());
            var mapper = new com.fasterxml.jackson.databind.ObjectMapper();
            assertTrue(mapper.readTree(terms.body()).size() >= 8);
            for (String path : List.of("/api/sections?term=20262", "/api/registrations?term=20252",
                    "/api/timetable?term=20261", "/api/grades?term=20252", "/api/gpa")) {
                var response = apiRequest(api.port(), path, studentAuth, null);
                assertEquals(200, response.statusCode(), path + ": " + response.body());
                assertTrue(mapper.readTree(response.body()).isArray(), path);
                assertFalse(mapper.readTree(response.body()).isEmpty(), path);
            }
            assertEquals(401, apiRequest(api.port(), "/api/grades?term=20252", null, null).statusCode());
            assertEquals(403, apiRequest(api.port(), "/api/grades?term=20252", basic("gv0001"), null).statusCode());
            assertEquals(400, apiRequest(api.port(), "/api/grades?term=bad", studentAuth, null).statusCode());
            var spec = apiRequest(api.port(), "/openapi.json", null, null);
            assertEquals(200, spec.statusCode());
            assertTrue(mapper.readTree(spec.body()).get("paths").has("/api/register"));
        }
    }

    @Test
    void ormProceduresRegisterAndDropThroughHttp() throws Exception {
        // Separate test fixture so existing 29 tests retain their original data.
        try (var connection = openRootConnection(); var st = connection.createStatement()) {
            assertEquals(1, st.executeUpdate("""
                    INSERT INTO lop_hoc_phan
                        (ma_lop_hp,hoc_phan_id,hoc_ky_id,nhom,si_so_toi_da,si_so_toi_thieu,trang_thai)
                    SELECT 'IT3108-20262-ORM',hp.hoc_phan_id,hk.hoc_ky_id,94,40,1,'MO_DANG_KY'
                    FROM hoc_phan hp CROSS JOIN hoc_ky hk
                    WHERE hp.ma_hp='IT3108' AND hk.ma_hoc_ky='20262'
                    """));
        }
        int section = findSectionId("IT3108-20262-ORM");
        var mapper = new com.fasterxml.jackson.databind.ObjectMapper();
        String auth = basic("2401010001");
        String request = mapper.writeValueAsString(java.util.Map.of(
                "sectionId",section,"requestId","76543210-1234-4234-8234-765432109876"));
        try (var api = new vn.utt.dkhp.api.ApiServer("127.0.0.1",0)) {
            var response = apiRequest(api.port(),"/api/register",auth,request);
            assertEquals(200,response.statusCode(),response.body());
            var body = mapper.readTree(response.body());
            assertEquals("THANH_CONG",body.get("code").asText());
            long id = body.get("registrationId").asLong();
            assertTrue(id > 0);
            assertEquals(1,countActiveRegistrations(section));
            var duplicate=apiRequest(api.port(),"/api/register",auth,request);
            assertEquals(200,duplicate.statusCode(),duplicate.body());
            assertEquals("DA_XU_LY",mapper.readTree(duplicate.body()).get("code").asText());
            String drop=mapper.writeValueAsString(java.util.Map.of("registrationId",id,"reason","Kiểm thử ORM"));
            assertEquals(403,apiRequest(api.port(),"/api/drop",basic("2401010002"),drop).statusCode());
            var cancelled=apiRequest(api.port(),"/api/drop",auth,drop);
            assertEquals(200,cancelled.statusCode(),cancelled.body());
            assertEquals("THANH_CONG",mapper.readTree(cancelled.body()).get("code").asText());
            assertEquals(0,countActiveRegistrations(section));
        }
    }

    private static String basic(String username) {
        return "Basic " + java.util.Base64.getEncoder().encodeToString(
                (username+":123456").getBytes(java.nio.charset.StandardCharsets.UTF_8));
    }

    private static java.net.http.HttpResponse<String> apiRequest(int port,String path,String auth,String body)
            throws Exception {
        var builder=java.net.http.HttpRequest.newBuilder(java.net.URI.create("http://127.0.0.1:"+port+path))
                .timeout(java.time.Duration.ofSeconds(30));
        if(auth!=null) builder.header("Authorization",auth);
        if(body!=null) builder.header("Content-Type","application/json")
                .POST(java.net.http.HttpRequest.BodyPublishers.ofString(body));
        else builder.GET();
        return java.net.http.HttpClient.newHttpClient().send(builder.build(),
                java.net.http.HttpResponse.BodyHandlers.ofString());
    }

    private static UserSession staff(String username) throws Exception {
        return new AuthenticationService(new JdbcAccountRepository()).authenticate(username, "123456");
    }

    private static void assertRegistrationRejected(UserSession student, int sectionId, UUID key,
                                                    String expectedCode) throws SQLException {
        int before = countActiveRegistrations(sectionId);
        int counterBefore = queryInt("SELECT si_so_hien_tai FROM lop_hoc_phan WHERE lop_hp_id = " + sectionId);
        var registrations = new CourseRegistrationService(new JdbcCourseRegistrationRepository());
        ProcedureResult result = registrations.register(student, student.studentId(), sectionId, key);
        assertEquals(expectedCode, result.code());
        assertEquals(before, countActiveRegistrations(sectionId));
        assertEquals(counterBefore, queryInt("SELECT si_so_hien_tai FROM lop_hoc_phan WHERE lop_hp_id = " + sectionId));
    }

    private static int queryInt(String sql) throws SQLException {
        try (Connection connection = vn.utt.dkhp.config.Database.getConnection();
             Statement statement = connection.createStatement();
             var result = statement.executeQuery(sql)) {
            assertTrue(result.next(), "Expected a result row");
            return result.getInt(1);
        }
    }

    private static UserSession authenticateStudent() throws Exception {
        return new AuthenticationService(new JdbcAccountRepository()).authenticate("2401010001", "123456");
    }

    private static boolean isGradePublished(int studentId, long registrationId) throws SQLException {
        String sql = """
                SELECT l.diem_cong_bo_luc IS NOT NULL
                FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id = d.lop_hp_id
                WHERE d.sinh_vien_id = ? AND d.dang_ky_id = ?
                """;
        try (Connection connection = vn.utt.dkhp.config.Database.getConnection();
             var statement = connection.prepareStatement(sql)) {
            statement.setInt(1, studentId);
            statement.setLong(2, registrationId);
            try (var result = statement.executeQuery()) {
                return result.next() && result.getBoolean(1);
            }
        }
    }

    private static int findRegistrationFixtureId() throws SQLException {
        return findSectionId("IT3108-20262-T01");
    }

    private static int findSectionId(String sectionCode) throws SQLException {
        try (Connection connection = vn.utt.dkhp.config.Database.getConnection();
             var statement = connection.prepareStatement("SELECT lop_hp_id FROM lop_hoc_phan WHERE ma_lop_hp = ?")) {
            statement.setString(1, sectionCode);
            try (var result = statement.executeQuery()) {
                if (!result.next()) throw new SQLException("Missing test fixture: " + sectionCode);
                return result.getInt(1);
            }
        }
    }

    private static int countActiveRegistrations(int sectionId) throws SQLException {
        try (Connection connection = vn.utt.dkhp.config.Database.getConnection();
             var statement = connection.prepareStatement(
                     "SELECT COUNT(*) FROM dang_ky WHERE lop_hp_id = ? AND trang_thai = 'DA_DANG_KY'")) {
            statement.setInt(1, sectionId);
            try (var result = statement.executeQuery()) {
                result.next();
                return result.getInt(1);
            }
        }
    }

    @Test
    void q21GroupByHavingReturnsExactlyClassesMeetingMinimumEnrollment() throws Exception {
        // Execute the actual Q21 from queries.sql, not a copy of that query.
        String file = Files.readString(repositoryRoot.resolve("database/queries.sql"));
        int marker = file.indexOf("-- Q21.");
        assertTrue(marker >= 0);
        String sql = file.substring(file.indexOf("SELECT l.lop_hp_id", marker)).trim();
        var actual = new java.util.HashSet<Integer>();
        try (var c = vn.utt.dkhp.config.Database.getConnection();
             var st = c.createStatement();
             var rows = st.executeQuery(sql)) {
            while (rows.next()) {
                assertTrue(rows.getInt("so_sinh_vien") >= rows.getInt("si_so_toi_thieu"));
                assertTrue(actual.add(rows.getInt("lop_hp_id")), "duplicate section");
            }
        }
        var expected = new java.util.HashSet<Integer>();
        try (var c = vn.utt.dkhp.config.Database.getConnection();
             var st = c.createStatement();
             var rows = st.executeQuery("""
                     SELECT l.lop_hp_id FROM lop_hoc_phan l
                     WHERE l.si_so_toi_thieu <=
                       (SELECT COUNT(*) FROM dang_ky d WHERE d.lop_hp_id=l.lop_hp_id
                          AND d.trang_thai='DA_DANG_KY')
                     """)) {
            while (rows.next()) expected.add(rows.getInt(1));
        }
        assertFalse(expected.isEmpty());
        assertEquals(expected, actual);
        System.out.println("PASS Q21 GROUP BY + HAVING: " + actual.size() + " qualifying sections");
    }

    @Test
    void reproducesLostUpdateAndPreventsItWithRowLock() throws Exception {
        // Isolated experimental tables in the disposable Testcontainers database, not real
        // registration tables. Counter CHECK alone cannot prevent two stale readers.
        try (Connection c = openRootConnection(); Statement st = c.createStatement()) {
            st.execute("CREATE TABLE ci_race_class (id INT PRIMARY KEY, capacity INT NOT NULL, enrolled INT NOT NULL, CHECK(enrolled BETWEEN 0 AND capacity)) ENGINE=InnoDB");
            st.execute("CREATE TABLE ci_race_registration (student_id INT PRIMARY KEY) ENGINE=InnoDB");
            st.execute("INSERT INTO ci_race_class VALUES (1,1,0)");
        }
        try {
            // BEFORE: two independent SQL sessions both read 0 before either commits.
            try (Connection one = openRootConnection(); Connection two = openRootConnection()) {
                one.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);
                two.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);
                one.setAutoCommit(false);
                two.setAutoCommit(false);
                int a = raceRead(one, false), b = raceRead(two, false);
                assertEquals(0, a);
                assertEquals(0, b);
                raceWrite(one, 1, a);
                one.commit();
                raceWrite(two, 2, b);
                two.commit();
            }
            assertEquals(1, queryInt("SELECT enrolled FROM ci_race_class WHERE id=1"));
            assertEquals(2, queryInt("SELECT COUNT(*) FROM ci_race_registration"));
            System.out.println("BEFORE (no lock): capacity=1; counter=1; registrations=2 — LOST UPDATE / overbooking");
            try (Connection c = openRootConnection(); Statement st = c.createStatement()) {
                st.executeUpdate("DELETE FROM ci_race_registration");
                st.executeUpdate("UPDATE ci_race_class SET enrolled=0 WHERE id=1");
            }

            // AFTER: same model and two sessions, now both must read under a row lock.
            // Barrier starts them concurrently; first session locks, writes and commits;
            // second reads the committed counter, observes full capacity and rejects.
            var start = new java.util.concurrent.CyclicBarrier(2);
            try (var executor = java.util.concurrent.Executors.newFixedThreadPool(2)) {
                var first = executor.submit(() -> raceLockedAttempt(1, start));
                var second = executor.submit(() -> raceLockedAttempt(2, start));
                int successes = (first.get(20, java.util.concurrent.TimeUnit.SECONDS) ? 1 : 0)
                        + (second.get(20, java.util.concurrent.TimeUnit.SECONDS) ? 1 : 0);
                assertEquals(1, successes);
            }
            assertEquals(1, queryInt("SELECT enrolled FROM ci_race_class WHERE id=1"));
            assertEquals(1, queryInt("SELECT COUNT(*) FROM ci_race_registration"));
            System.out.println("AFTER (SELECT FOR UPDATE + READ COMMITTED): capacity=1; counter=1; registrations=1; rejected=1 — PASS");
        } finally {
            try (Connection c = openRootConnection(); Statement st = c.createStatement()) {
                st.execute("DROP TABLE IF EXISTS ci_race_registration");
                st.execute("DROP TABLE IF EXISTS ci_race_class");
            }
        }
    }

    private static int raceRead(Connection c, boolean lock) throws SQLException {
        try (var st = c.createStatement();
             var rows = st.executeQuery("SELECT enrolled FROM ci_race_class WHERE id=1"
                     + (lock ? " FOR UPDATE" : ""))) {
            if (!rows.next()) throw new SQLException("No race fixture");
            return rows.getInt(1);
        }
    }

    private static void raceWrite(Connection c, int student, int oldValue) throws SQLException {
        try (var insert = c.prepareStatement("INSERT INTO ci_race_registration(student_id) VALUES(?)");
             var update = c.prepareStatement("UPDATE ci_race_class SET enrolled=? WHERE id=1")) {
            insert.setInt(1,student);
            insert.executeUpdate();
            update.setInt(1,oldValue+1);
            update.executeUpdate();
        }
    }

    private static boolean raceLockedAttempt(int student, java.util.concurrent.CyclicBarrier start) throws Exception {
        try (Connection c = openRootConnection()) {
            c.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);
            try (var st = c.createStatement()) {
                st.execute("SET SESSION innodb_lock_wait_timeout=10");
            }
            c.setAutoCommit(false);
            try {
                start.await(10, java.util.concurrent.TimeUnit.SECONDS);
                int enrolled = raceRead(c, true);
                if (enrolled >= 1) {
                    c.rollback();
                    return false;
                }
                raceWrite(c, student, enrolled);
                c.commit();
                return true;
            } catch (Exception failure) {
                c.rollback();
                throw failure;
            }
        }
    }

    private static String rootJdbcUrl() {
        return "jdbc:mysql://" + MYSQL.getHost() + ":" + MYSQL.getMappedPort(3306) + "/" + DATABASE
                + "?characterEncoding=UTF-8&serverTimezone=Asia/Ho_Chi_Minh&allowMultiQueries=true";
    }

    private static Connection openRootConnection() throws SQLException {
        return DriverManager.getConnection(rootJdbcUrl(), "root", ROOT_PASSWORD);
    }

    private static void createRegistrationFixture(Connection connection) throws SQLException {
        try (Statement statement = connection.createStatement()) {
            int affected = statement.executeUpdate("""
                    INSERT INTO lop_hoc_phan
                        (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, si_so_toi_da, si_so_toi_thieu, trang_thai)
                    SELECT 'IT3108-20262-T01', hp.hoc_phan_id, hk.hoc_ky_id, 91, 40, 1, 'MO_DANG_KY'
                    FROM hoc_phan hp CROSS JOIN hoc_ky hk
                    WHERE hp.ma_hp = 'IT3108' AND hk.ma_hoc_ky = '20262'
                    """);
            if (affected != 1) {
                throw new SQLException("Could not create IT3108 registration fixture");
            }
            int locked = statement.executeUpdate("""
                    INSERT INTO lop_hoc_phan
                        (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, si_so_toi_da, si_so_toi_thieu, trang_thai)
                    SELECT 'IT3108-20262-T02', hp.hoc_phan_id, hk.hoc_ky_id, 92, 40, 1, 'DA_KHOA_DK'
                    FROM hoc_phan hp CROSS JOIN hoc_ky hk
                    WHERE hp.ma_hp = 'IT3108' AND hk.ma_hoc_ky = '20262'
                    """);
            int alternate = statement.executeUpdate("""
                    INSERT INTO lop_hoc_phan
                        (ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, si_so_toi_da, si_so_toi_thieu, trang_thai)
                    SELECT 'IT3102-20262-T03', hp.hoc_phan_id, hk.hoc_ky_id, 93, 40, 1, 'MO_DANG_KY'
                    FROM hoc_phan hp CROSS JOIN hoc_ky hk
                    WHERE hp.ma_hp = 'IT3102' AND hk.ma_hoc_ky = '20262'
                    """);
            if (locked != 1 || alternate != 1) throw new SQLException("Missing negative registration fixtures");
        }
    }

    private static Path findRepositoryRoot() throws IOException {
        Path directory = Path.of("").toAbsolutePath();
        while (directory != null) {
            if (Files.isRegularFile(directory.resolve("app/pom.xml"))
                    && Files.isDirectory(directory.resolve("database"))) {
                return directory;
            }
            directory = directory.getParent();
        }
        throw new IOException("Could not locate repository root from the test working directory");
    }

    private static void executeScript(Connection connection, Path file) throws IOException, SQLException {
        String delimiter = ";";
        StringBuilder pending = new StringBuilder();
        for (String line : Files.readAllLines(file)) {
            String trimmed = line.trim();
            if (trimmed.startsWith("DELIMITER ")) {
                delimiter = trimmed.substring("DELIMITER ".length()).trim();
                continue;
            }
            if (trimmed.isEmpty() || trimmed.startsWith("--")) {
                continue;
            }
            int inlineComment = line.indexOf("--");
            if (inlineComment > 0 && line.substring(0, inlineComment).trim().endsWith(delimiter)
                    && line.substring(inlineComment - 1, inlineComment).isBlank()) {
                line = line.substring(0, inlineComment);
                trimmed = line.trim();
            }
            pending.append(line).append('\n');
            if (trimmed.endsWith(delimiter)) {
                String sql = pending.toString().trim();
                sql = sql.substring(0, sql.length() - delimiter.length()).trim();
                try (Statement statement = connection.createStatement()) {
                    statement.execute(sql);
                }
                pending.setLength(0);
            }
        }
        if (!pending.toString().isBlank()) {
            throw new SQLException("Unterminated SQL statement in " + file);
        }
    }
    
// KIEM THU RANG BUOC CSDL

private void assertConstraintViolation(String sql, int errorCode)
        throws SQLException {
    try (Connection c = openRootConnection();
         Statement st = c.createStatement()) {
        c.setAutoCommit(false);
        try {
            SQLException ex = assertThrows(
                    SQLException.class,
                    () -> st.executeUpdate(sql)
            );
            assertEquals(errorCode, ex.getErrorCode());
        } finally {
            c.rollback();
        }
    }
}

@Test
void rejectsDuplicatePrimaryKey() throws SQLException {
    assertConstraintViolation("""
        INSERT INTO phong_hoc
            (phong_id, ma_phong, toa_nha, suc_chua)
        SELECT phong_id, 'TEST-PK', 'A', 50
        FROM phong_hoc LIMIT 1
        """, 1062);
}

@Test
void rejectsInvalidForeignKey() throws SQLException {
    assertConstraintViolation("""
        UPDATE sinh_vien
        SET lop_id = 4294967295
        WHERE ma_sv = '2401010001'
        """, 1452);
}

@Test
void rejectsDuplicateUniqueStudentCode() throws SQLException {
    assertConstraintViolation("""
        INSERT INTO sinh_vien
            (ma_sv, ho_dem, ten, ngay_sinh,
             gioi_tinh, email, lop_id)
        SELECT ma_sv, 'Kiem', 'Thu', ngay_sinh,
               gioi_tinh, 'test.unique@example.com', lop_id
        FROM sinh_vien LIMIT 1
        """, 1062);
}

@Test
void rejectsInvalidCheckConstraint() throws SQLException {
    assertConstraintViolation("""
        INSERT INTO phong_hoc
            (ma_phong, toa_nha, suc_chua)
        VALUES ('TEST-CHECK', 'A', 501)
        """, 3819);
}

@Test
void rejectsNullRequiredColumn() throws SQLException {
    assertConstraintViolation("""
        INSERT INTO phong_hoc
            (ma_phong, toa_nha, suc_chua)
        VALUES ('TEST-NULL', NULL, 50)
        """, 1048);
}

@Test
void appliesDefaultValues() throws SQLException {
    try (Connection c = openRootConnection();
         Statement st = c.createStatement()) {
        c.setAutoCommit(false);
        try {
            assertEquals(1, st.executeUpdate("""
                INSERT INTO phong_hoc
                    (ma_phong, toa_nha, suc_chua)
                VALUES ('TEST-DEF', 'A', 50)
                """));

            try (var rs = st.executeQuery("""
                SELECT tang, loai_phong, is_active
                FROM phong_hoc
                WHERE ma_phong = 'TEST-DEF'
                """)) {
                assertTrue(rs.next());
                assertEquals(1, rs.getInt("tang"));
                assertEquals("LY_THUYET",
                             rs.getString("loai_phong"));
                assertTrue(rs.getBoolean("is_active"));
            }
        } finally {
            c.rollback();
        }
    }
}

}

