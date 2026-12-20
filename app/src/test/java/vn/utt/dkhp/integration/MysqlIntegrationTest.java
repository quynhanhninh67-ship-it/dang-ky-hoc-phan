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
            "database/migrations/01_create_tables_mysql.sql",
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
        try (Connection connection = openRootConnection()) {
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

        ProcedureResult registered =
                registrations.register(student, student.studentId(), sectionId, requestId);
        ProcedureResult duplicate =
                registrations.register(student, student.studentId(), sectionId, requestId);

        assertEquals("THANH_CONG", registered.code());
        assertEquals("DA_XU_LY", duplicate.code());
        assertEquals(registered.registrationId(), duplicate.registrationId());

        long registrationId = registered.registrationId();
        int countBeforeDrop = countActiveRegistrations(sectionId);
        ProcedureResult dropped = registrations.drop(student, registrationId, "Kiểm thử Testcontainers");
        ProcedureResult repeatedDrop = registrations.drop(student, registrationId, "Hủy lặp");

        assertEquals("THANH_CONG", dropped.code());
        assertEquals("DA_XU_LY", repeatedDrop.code());
        assertEquals(countBeforeDrop - 1, countActiveRegistrations(sectionId));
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
        try (Connection connection = vn.utt.dkhp.config.Database.getConnection();
             Statement statement = connection.createStatement();
             var result = statement.executeQuery(
                     "SELECT lop_hp_id FROM lop_hoc_phan WHERE ma_lop_hp = 'IT3108-20262-T01'")) {
            if (!result.next()) {
                throw new SQLException("Test registration fixture was not created");
            }
            return result.getInt(1);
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

    private static Connection openRootConnection() throws SQLException {
        String url = "jdbc:mysql://" + MYSQL.getHost() + ":" + MYSQL.getMappedPort(3306) + "/" + DATABASE
                + "?characterEncoding=UTF-8&serverTimezone=Asia/Ho_Chi_Minh&allowMultiQueries=true";
        return DriverManager.getConnection(url, "root", ROOT_PASSWORD);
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
}
