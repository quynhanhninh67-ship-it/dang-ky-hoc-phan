package vn.utt.dkhp.ui;

import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.TimetableEntry;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.JdbcAcademicReadRepository;
import vn.utt.dkhp.repository.JdbcCourseRegistrationRepository;
import vn.utt.dkhp.service.AcademicReadService;
import vn.utt.dkhp.service.CourseRegistrationService;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JFrame;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JTabbedPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.SwingWorker;
import javax.swing.table.AbstractTableModel;
import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.Font;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutionException;
import java.util.function.Consumer;

public final class CourseRegistrationFrame extends JFrame {
    private final UserSession session;
    private final AcademicReadService academics = new AcademicReadService(new JdbcAcademicReadRepository());
    private final CourseRegistrationService registrations =
            new CourseRegistrationService(new JdbcCourseRegistrationRepository());
    private final SectionTableModel sectionModel = new SectionTableModel();
    private final RegistrationTableModel registrationModel = new RegistrationTableModel();
    private final TimetableTableModel timetableModel = new TimetableTableModel();
    private final JTable sectionTable = new JTable(sectionModel);
    private final JTable registrationTable = new JTable(registrationModel);
    private final JTable timetableTable = new JTable(timetableModel);
    private final JTextField semesterField = new JTextField("20262", 8);
    private final JTextField keywordField = new JTextField(22);
    private final JButton registerButton = new JButton("Đăng ký lớp đã chọn");
    private final JButton dropButton = new JButton("Hủy đăng ký đã chọn");
    private final JLabel statusLabel = new JLabel(" ");
    private final Map<Integer, UUID> pendingRegistrationRequests = new HashMap<>();

    public CourseRegistrationFrame(UserSession session) {
        super("Đăng ký học phần");
        this.session = session;
        setDefaultCloseOperation(EXIT_ON_CLOSE);
        setSize(1100, 680);
        setLocationRelativeTo(null);

        JLabel welcome = new JLabel("Xin chào, " + session.displayName() + "  ·  " + session.username());
        welcome.setFont(welcome.getFont().deriveFont(Font.BOLD, 16f));
        welcome.setBorder(BorderFactory.createEmptyBorder(14, 16, 8, 16));
        add(welcome, BorderLayout.NORTH);

        JPanel filters = new JPanel(new FlowLayout(FlowLayout.LEADING));
        filters.add(new JLabel("Học kỳ"));
        filters.add(semesterField);
        filters.add(new JLabel("Tìm mã / tên học phần"));
        filters.add(keywordField);
        JButton refreshButton = new JButton("Tra cứu");
        filters.add(refreshButton);

        sectionTable.setAutoCreateRowSorter(true);
        registrationTable.setAutoCreateRowSorter(true);
        timetableTable.setAutoCreateRowSorter(true);
        JTabbedPane tabs = new JTabbedPane();
        tabs.addTab("Lớp đang mở", new JScrollPane(sectionTable));
        tabs.addTab("Đăng ký của tôi", new JScrollPane(registrationTable));
        tabs.addTab("Thời khóa biểu", new JScrollPane(timetableTable));

        registerButton.addActionListener(event -> registerSelectedSection());
        dropButton.addActionListener(event -> dropSelectedRegistration());
        refreshButton.addActionListener(event -> reload());
        keywordField.addActionListener(event -> reload());
        semesterField.addActionListener(event -> reload());

        JPanel footer = new JPanel(new BorderLayout());
        JPanel actions = new JPanel(new FlowLayout(FlowLayout.LEADING));
        actions.add(registerButton);
        actions.add(dropButton);
        footer.add(actions, BorderLayout.NORTH);
        footer.add(statusLabel, BorderLayout.SOUTH);
        footer.setBorder(BorderFactory.createEmptyBorder(4, 12, 10, 12));

        JPanel content = new JPanel(new BorderLayout(8, 8));
        content.add(filters, BorderLayout.NORTH);
        content.add(tabs, BorderLayout.CENTER);
        content.add(footer, BorderLayout.SOUTH);
        add(content, BorderLayout.CENTER);
        reload();
    }

    private void reload() {
        String semester = semesterField.getText().trim();
        String keyword = keywordField.getText().trim();
        if (semester.isEmpty()) {
            JOptionPane.showMessageDialog(this, "Nhập mã học kỳ cần tra cứu.",
                    "Thiếu thông tin", JOptionPane.WARNING_MESSAGE);
            return;
        }
        runAsync("Đang tải dữ liệu học vụ…", () -> new DashboardData(
                academics.findOpenSections(session, session.studentId(), semester, keyword),
                academics.findRegistrationHistory(session, session.studentId(), semester),
                academics.findTimetable(session, session.studentId(), semester)),
                data -> {
                    sectionModel.setRows(data.sections());
                    registrationModel.setRows(data.registrations());
                    timetableModel.setRows(data.timetable());
                    statusLabel.setText("Đã tải " + data.sections().size() + " lớp đang mở và "
                            + data.registrations().size() + " lượt đăng ký, "
                            + data.timetable().size() + " buổi học.");
                });
    }

    private void registerSelectedSection() {
        int selected = sectionTable.getSelectedRow();
        if (selected < 0) {
            JOptionPane.showMessageDialog(this, "Chọn một lớp học phần trước khi đăng ký.",
                    "Chưa chọn lớp", JOptionPane.WARNING_MESSAGE);
            return;
        }
        OpenCourseSection section = sectionModel.rowAt(sectionTable.convertRowIndexToModel(selected));
        int confirmation = JOptionPane.showConfirmDialog(this,
                "Đăng ký " + section.courseCode() + " — " + section.sectionCode() + "?",
                "Xác nhận đăng ký", JOptionPane.OK_CANCEL_OPTION);
        if (confirmation != JOptionPane.OK_OPTION) {
            return;
        }

        UUID requestId = pendingRegistrationRequests.computeIfAbsent(section.sectionId(), ignored -> UUID.randomUUID());
        runAsync("Đang gửi yêu cầu đăng ký…",
                () -> registrations.register(session, session.studentId(), section.sectionId(), requestId),
                result -> {
                    if ("THANH_CONG".equals(result.code()) || "DA_XU_LY".equals(result.code())) {
                        pendingRegistrationRequests.remove(section.sectionId());
                    }
                    showProcedureResult(result, "Đăng ký");
                });
    }

    private void dropSelectedRegistration() {
        int selected = registrationTable.getSelectedRow();
        if (selected < 0) {
            JOptionPane.showMessageDialog(this, "Chọn một lượt đăng ký trước khi hủy.",
                    "Chưa chọn lượt đăng ký", JOptionPane.WARNING_MESSAGE);
            return;
        }
        RegistrationRecord registration =
                registrationModel.rowAt(registrationTable.convertRowIndexToModel(selected));
        if (!"DA_DANG_KY".equals(registration.status())) {
            JOptionPane.showMessageDialog(this, "Chỉ có thể gửi yêu cầu hủy lượt đang có hiệu lực.",
                    "Không thể hủy", JOptionPane.WARNING_MESSAGE);
            return;
        }
        String reason = JOptionPane.showInputDialog(this, "Lý do hủy (có thể để trống):",
                "Hủy đăng ký", JOptionPane.QUESTION_MESSAGE);
        if (reason == null) {
            return;
        }
        runAsync("Đang gửi yêu cầu hủy…",
                () -> registrations.drop(session, registration.registrationId(), reason),
                result -> showProcedureResult(result, "Hủy đăng ký"));
    }

    private void showProcedureResult(ProcedureResult result, String action) {
        boolean success = "THANH_CONG".equals(result.code()) || "DA_XU_LY".equals(result.code());
        JOptionPane.showMessageDialog(this, result.message(),
                action + (success ? " hoàn tất" : " không thành công"),
                success ? JOptionPane.INFORMATION_MESSAGE : JOptionPane.WARNING_MESSAGE);
        reload();
    }

    private <T> void runAsync(String message, Callable<T> operation, Consumer<T> success) {
        statusLabel.setText(message);
        setActionsEnabled(false);
        new SwingWorker<T, Void>() {
            @Override
            protected T doInBackground() throws Exception {
                return operation.call();
            }

            @Override
            protected void done() {
                setActionsEnabled(true);
                try {
                    success.accept(get());
                } catch (InterruptedException exception) {
                    Thread.currentThread().interrupt();
                    showFailure("Tác vụ bị gián đoạn.");
                } catch (ExecutionException exception) {
                    Throwable cause = exception.getCause();
                    showFailure(cause.getMessage() == null
                            ? "Lỗi " + cause.getClass().getSimpleName()
                            : cause.getMessage());
                }
            }
        }.execute();
    }

    private void setActionsEnabled(boolean enabled) {
        registerButton.setEnabled(enabled);
        dropButton.setEnabled(enabled);
    }

    private void showFailure(String message) {
        statusLabel.setText("Không thể hoàn tất tác vụ.");
        JOptionPane.showMessageDialog(this, message, "Lỗi", JOptionPane.ERROR_MESSAGE);
    }

    private record DashboardData(
            List<OpenCourseSection> sections,
            List<RegistrationRecord> registrations,
            List<TimetableEntry> timetable) {
    }

    private static final class SectionTableModel extends AbstractTableModel {
        private static final String[] COLUMNS = {
                "Mã HP", "Tên học phần", "Lớp", "TC", "Đã đăng ký", "Còn chỗ",
                "Giảng viên", "Lịch học", "Điều kiện thiếu", "Trùng lịch"
        };
        private List<OpenCourseSection> rows = List.of();

        private void setRows(List<OpenCourseSection> rows) {
            this.rows = List.copyOf(rows);
            fireTableDataChanged();
        }

        private OpenCourseSection rowAt(int index) {
            return rows.get(index);
        }

        @Override
        public int getRowCount() {
            return rows.size();
        }

        @Override
        public int getColumnCount() {
            return COLUMNS.length;
        }

        @Override
        public String getColumnName(int column) {
            return COLUMNS[column];
        }

        @Override
        public Object getValueAt(int rowIndex, int columnIndex) {
            OpenCourseSection row = rows.get(rowIndex);
            return switch (columnIndex) {
                case 0 -> row.courseCode();
                case 1 -> row.courseName();
                case 2 -> row.sectionCode();
                case 3 -> row.credits();
                case 4 -> row.enrolled() + "/" + row.capacity();
                case 5 -> row.seatsRemaining();
                case 6 -> row.instructor();
                case 7 -> row.schedule() == null ? "Chưa xếp lịch" : row.schedule();
                case 8 -> row.missingPrerequisites() == null ? "Đủ" : row.missingPrerequisites();
                case 9 -> row.hasScheduleConflict() ? "Có" : "Không";
                default -> throw new IndexOutOfBoundsException("Unknown section column: " + columnIndex);
            };
        }
    }

    private static final class RegistrationTableModel extends AbstractTableModel {
        private static final String[] COLUMNS = {
                "Học kỳ", "Mã HP", "Tên học phần", "Lớp", "TC", "Trạng thái", "Điểm tổng kết", "Thời điểm đăng ký"
        };
        private List<RegistrationRecord> rows = List.of();

        private void setRows(List<RegistrationRecord> rows) {
            this.rows = List.copyOf(rows);
            fireTableDataChanged();
        }

        private RegistrationRecord rowAt(int index) {
            return rows.get(index);
        }

        @Override
        public int getRowCount() {
            return rows.size();
        }

        @Override
        public int getColumnCount() {
            return COLUMNS.length;
        }

        @Override
        public String getColumnName(int column) {
            return COLUMNS[column];
        }

        @Override
        public Object getValueAt(int rowIndex, int columnIndex) {
            RegistrationRecord row = rows.get(rowIndex);
            return switch (columnIndex) {
                case 0 -> row.semesterCode();
                case 1 -> row.courseCode();
                case 2 -> row.courseName();
                case 3 -> row.sectionCode();
                case 4 -> row.credits();
                case 5 -> row.status();
                case 6 -> row.finalScore() == null ? "Chưa công bố" : row.finalScore();
                case 7 -> row.registeredAt();
                default -> throw new IndexOutOfBoundsException("Unknown registration column: " + columnIndex);
            };
        }
    }

    private static final class TimetableTableModel extends AbstractTableModel {
        private static final String[] COLUMNS = {
                "Thứ", "Tiết", "Tuần", "Mã HP", "Tên học phần", "TC",
                "Lớp", "Phòng", "Loại phòng", "Giảng viên"
        };
        private List<TimetableEntry> rows = List.of();

        private void setRows(List<TimetableEntry> rows) {
            this.rows = List.copyOf(rows);
            fireTableDataChanged();
        }

        @Override
        public int getRowCount() {
            return rows.size();
        }

        @Override
        public int getColumnCount() {
            return COLUMNS.length;
        }

        @Override
        public String getColumnName(int column) {
            return COLUMNS[column];
        }

        @Override
        public Object getValueAt(int rowIndex, int columnIndex) {
            TimetableEntry row = rows.get(rowIndex);
            return switch (columnIndex) {
                case 0 -> row.weekdayName();
                case 1 -> row.startPeriod() + "–" + row.endPeriod();
                case 2 -> row.startWeek() + "–" + row.endWeek();
                case 3 -> row.courseCode();
                case 4 -> row.courseName();
                case 5 -> row.credits();
                case 6 -> row.sectionCode();
                case 7 -> row.roomCode();
                case 8 -> row.roomType();
                case 9 -> row.instructor();
                default -> throw new IndexOutOfBoundsException("Unknown timetable column: " + columnIndex);
            };
        }
    }
}
