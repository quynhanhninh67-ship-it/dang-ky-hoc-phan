package vn.utt.dkhp.ui;

import vn.utt.dkhp.model.OpenCourseSection;
import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.RegistrationRecord;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.JdbcAcademicReadRepository;
import vn.utt.dkhp.repository.JdbcCourseRegistrationRepository;
import vn.utt.dkhp.repository.StudentViewRepository;
import vn.utt.dkhp.repository.StudentViewRepository.GradeReport;
import vn.utt.dkhp.repository.StudentViewRepository.Term;
import vn.utt.dkhp.repository.StudentViewRepository.TimetableRow;
import vn.utt.dkhp.service.AcademicReadService;
import vn.utt.dkhp.service.CourseRegistrationService;

import javax.swing.*;
import javax.swing.border.EmptyBorder;
import javax.swing.table.DefaultTableModel;
import java.awt.*;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutionException;
import java.util.function.Consumer;

public final class CourseRegistrationFrame extends JFrame {
    private enum Page {
        OPEN("Đăng ký học phần"), HISTORY("Lịch sử đăng ký"),
        TIMETABLE("Thời khóa biểu"), GRADES("Bảng điểm");
        final String title;
        Page(String title) { this.title = title; }
    }

    private final UserSession user;
    private final AcademicReadService academics = new AcademicReadService(new JdbcAcademicReadRepository());
    private final CourseRegistrationService registration =
            new CourseRegistrationService(new JdbcCourseRegistrationRepository());
    private final StudentViewRepository views = new StudentViewRepository();

    // Nếu mất kết nối khi đăng ký, gửi lại cùng UUID cho cùng lớp trong phiên hiện tại.
    private final Map<Integer, UUID> pendingRequests = new HashMap<>();
    private final Map<Page, JButton> navigation = new HashMap<>();
    private final JComboBox<Term> semester = new JComboBox<>();
    private final JTextField keyword = new JTextField(18);
    private final JButton reload = UiStyle.button("Tải dữ liệu", UiStyle.BLUE, Color.WHITE);
    private final JButton action = UiStyle.button("Đăng ký lớp", UiStyle.BLUE, Color.WHITE);
    private final JButton logout = UiStyle.button("Đăng xuất", Color.WHITE, UiStyle.NAVY);
    private final JCheckBox allGrades = new JCheckBox("Tất cả học kỳ");
    private final JLabel title = UiStyle.label(Page.OPEN.title, 27, true, UiStyle.TEXT);
    private final JLabel count = UiStyle.label("", 15, true, UiStyle.TEXT);
    private final JLabel summary = UiStyle.label("", 14, false, UiStyle.MUTED);
    private final JLabel status = UiStyle.label("Đang chuẩn bị dữ liệu…", 13, false, UiStyle.MUTED);
    private final JTextArea details = new JTextArea(3, 50);
    private final JPanel resultPanel = UiStyle.whitePanel(new BorderLayout(0, 10));
    private final JPanel searchPanel = UiStyle.whitePanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
    private final JLabel termState = UiStyle.label("", 13, false, UiStyle.MUTED);
    private JTable table;
    private JScrollPane tableScroll;
    private List<OpenCourseSection> sections = List.of();
    private List<RegistrationRecord> history = List.of();
    private Page page = Page.OPEN;
    private boolean busy;
    private boolean loadingTerms;
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    public CourseRegistrationFrame(UserSession user) {
        super("DT04 - Hệ thống đăng ký học phần");
        if (user == null || user.role() != vn.utt.dkhp.model.Role.SINH_VIEN || user.studentId() == null
                || user.studentId() <= 0) {
            throw new SecurityException("Phiên đăng nhập sinh viên không hợp lệ.");
        }
        this.user = user;
        setDefaultCloseOperation(DO_NOTHING_ON_CLOSE);
        addWindowListener(new java.awt.event.WindowAdapter() {
            @Override public void windowClosing(java.awt.event.WindowEvent e) {
                if (!busy) dispose();
            }
        });
        setMinimumSize(new Dimension(900, 600));
        JPanel root = new JPanel(new BorderLayout());
        root.setBackground(UiStyle.LIGHT);
        root.add(sidebar(), BorderLayout.WEST);
        root.add(content(), BorderLayout.CENTER);
        setContentPane(root);
        Dimension screen = Toolkit.getDefaultToolkit().getScreenSize();
        setSize(Math.min(1350, Math.max(900, screen.width - 70)),
                Math.min(820, Math.max(600, screen.height - 100)));
        setLocationRelativeTo(null);
        semester.addActionListener(e -> {
            if (!loadingTerms && !busy) refresh();
        });
        reload.addActionListener(e -> {
            if (semester.getItemCount() == 0) loadTerms(); else refresh();
        });
        keyword.addActionListener(e -> refresh());
        allGrades.addActionListener(e -> refresh());
        action.addActionListener(e -> {
            if (page == Page.OPEN) registerSelected();
            else if (page == Page.HISTORY) dropSelected();
        });
        logout.addActionListener(e -> {
            if (busy) return;
            dispose();
            LoginDialog.showLogin();
        });
        showEmptyTable();
        loadTerms();
    }

    private JPanel sidebar() {
        JPanel p = new JPanel();
        p.setBackground(UiStyle.NAVY);
        p.setPreferredSize(new Dimension(218, 0));
        p.setBorder(new EmptyBorder(25, 14, 20, 14));
        p.setLayout(new BoxLayout(p, BoxLayout.Y_AXIS));
        JLabel logo = UiStyle.label("DT04", 32, true, Color.WHITE);
        logo.setAlignmentX(Component.LEFT_ALIGNMENT);
        p.add(logo);
        JLabel sub = UiStyle.label("Cổng học vụ sinh viên", 14, false, new Color(200, 220, 239));
        sub.setAlignmentX(Component.LEFT_ALIGNMENT);
        p.add(sub);
        p.add(Box.createVerticalStrut(36));
        for (Page v : Page.values()) {
            JButton b = UiStyle.button(v.title, UiStyle.NAVY, Color.WHITE);
            b.setHorizontalAlignment(SwingConstants.LEFT);
            b.setMaximumSize(new Dimension(Integer.MAX_VALUE, 43));
            b.setAlignmentX(Component.LEFT_ALIGNMENT);
            b.addActionListener(e -> selectPage(v));
            navigation.put(v, b);
            p.add(b);
            p.add(Box.createVerticalStrut(5));
        }
        p.add(Box.createVerticalGlue());
        logout.setAlignmentX(Component.LEFT_ALIGNMENT);
        logout.setMaximumSize(new Dimension(Integer.MAX_VALUE, 40));
        p.add(logout);
        return p;
    }

    private JPanel content() {
        JPanel main = new JPanel(new BorderLayout(0, 14));
        main.setBackground(UiStyle.LIGHT);
        main.setBorder(new EmptyBorder(20, 24, 16, 24));

        JPanel header = new JPanel(new BorderLayout(12, 4));
        header.setOpaque(false);
        header.add(title, BorderLayout.WEST);
        JPanel identity = new JPanel(new GridLayout(2, 1, 0, 2));
        identity.setOpaque(false);
        JLabel name = UiStyle.label(user.displayName() == null ? user.username() : user.displayName(),
                15, true, UiStyle.TEXT);
        name.setHorizontalAlignment(SwingConstants.RIGHT);
        JLabel id = UiStyle.label("Sinh viên · " + user.username(), 13, false, UiStyle.MUTED);
        id.setHorizontalAlignment(SwingConstants.RIGHT);
        identity.add(name); identity.add(id);
        header.add(identity, BorderLayout.EAST);

        JPanel top = new JPanel(new BorderLayout(0, 12));
        top.setOpaque(false);
        top.add(header, BorderLayout.NORTH);
        JPanel filters = UiStyle.whitePanel(new BorderLayout(8, 8));
        filters.setBorder(new EmptyBorder(12, 12, 12, 12));
        JPanel termPanel = UiStyle.whitePanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        termPanel.add(UiStyle.label("Học kỳ", 14, true, UiStyle.TEXT));
        semester.setFont(UiStyle.NORMAL);
        semester.setPreferredSize(new Dimension(215, 36));
        termPanel.add(semester);
        termPanel.add(termState);
        filters.add(termPanel, BorderLayout.NORTH);

        UiStyle.styleField(keyword);
        keyword.setToolTipText("Nhập mã hoặc tên học phần, rồi nhấn Enter");
        searchPanel.add(UiStyle.label("Tìm học phần", 14, true, UiStyle.TEXT));
        searchPanel.add(keyword);
        allGrades.setOpaque(false);
        allGrades.setFont(UiStyle.NORMAL);
        searchPanel.add(allGrades);
        allGrades.setVisible(false);
        searchPanel.add(reload);
        filters.add(searchPanel, BorderLayout.SOUTH);
        top.add(filters, BorderLayout.CENTER);
        main.add(top, BorderLayout.NORTH);

        resultPanel.setBorder(new EmptyBorder(14, 14, 12, 14));
        JPanel stats = UiStyle.whitePanel(new BorderLayout(8, 5));
        JPanel left = UiStyle.whitePanel(new GridLayout(2, 1, 0, 5));
        left.add(count); left.add(summary);
        stats.add(left, BorderLayout.CENTER);
        JPanel actions = UiStyle.whitePanel(new FlowLayout(FlowLayout.RIGHT, 0, 0));
        actions.add(action);
        stats.add(actions, BorderLayout.EAST);
        resultPanel.add(stats, BorderLayout.NORTH);
        main.add(resultPanel, BorderLayout.CENTER);

        JPanel bottom = UiStyle.whitePanel(new BorderLayout(0, 8));
        bottom.setBorder(new EmptyBorder(8, 12, 8, 12));
        details.setEditable(false);
        details.setFont(UiStyle.NORMAL);
        details.setForeground(UiStyle.TEXT);
        details.setLineWrap(true);
        details.setWrapStyleWord(true);
        details.setBorder(new EmptyBorder(4, 0, 4, 0));
        JScrollPane ds = new JScrollPane(details);
        ds.setBorder(BorderFactory.createEmptyBorder());
        bottom.add(ds, BorderLayout.CENTER);
        bottom.add(status, BorderLayout.SOUTH);
        main.add(bottom, BorderLayout.SOUTH);
        updateNavigation();
        return main;
    }

    private void updateNavigation() {
        navigation.forEach((p, b) -> b.setBackground(p == page ? UiStyle.BLUE : UiStyle.NAVY));
        title.setText(page.title);
        keyword.setVisible(page == Page.OPEN);
        // Nhãn ô tìm kiếm đứng trước keyword.
        searchPanel.getComponent(0).setVisible(page == Page.OPEN);
        allGrades.setVisible(page == Page.GRADES);
        action.setVisible(page == Page.OPEN || page == Page.HISTORY);
        action.setText(page == Page.HISTORY ? "Hủy lớp đã chọn" : "Đăng ký lớp đã chọn");
        action.setBackground(page == Page.HISTORY ? UiStyle.DANGER : UiStyle.BLUE);
        updateEnabled();
    }

    private void selectPage(Page selected) {
        if (busy) return;
        page = selected;
        updateNavigation();
        refresh();
    }

    private void loadTerms() {
        run("Đang lấy danh sách học kỳ…", () -> views.terms(user), terms -> {
            loadingTerms = true;
            try {
                semester.removeAllItems();
                terms.forEach(semester::addItem);
            } finally { loadingTerms = false; }
            if (terms.isEmpty()) {
                setStatus("CSDL chưa có học kỳ.", true);
            } else {
                refresh();
            }
        });
    }

    private void refresh() {
        if (busy) return;
        Term selected = (Term) semester.getSelectedItem();
        showEmptyTable();
        if (selected == null) {
            setStatus("Chưa có học kỳ. Bấm Tải dữ liệu để thử lại.", true);
            return;
        }
        String term = selected.code();
        termState.setText(termStatus(selected.status()));
        switch (page) {
            case OPEN -> {
                String search = keyword.getText().trim();
                run("Đang tra cứu lớp học phần…",
                        () -> academics.findOpenSections(user, user.studentId(), term, search),
                        this::displaySections);
            }
            case HISTORY -> run("Đang đọc lịch sử đăng ký…",
                    () -> academics.findRegistrationHistory(user, user.studentId(), term),
                    this::displayHistory);
            case TIMETABLE -> run("Đang lấy thời khóa biểu…",
                    () -> views.timetable(user, term), this::displayTimetable);
            case GRADES -> {
                String gradeTerm = allGrades.isSelected() ? null : term;
                run("Đang lấy điểm đã công bố…",
                        () -> views.grades(user, gradeTerm), this::displayGrades);
            }
        }
    }

    private void installTable(DefaultTableModel model, int... widths) {
        if (tableScroll != null) resultPanel.remove(tableScroll);
        table = UiStyle.table(model, widths);
        table.getSelectionModel().addListSelectionListener(e -> {
            if (!e.getValueIsAdjusting()) selectionChanged();
        });
        tableScroll = UiStyle.scroll(table);
        resultPanel.add(tableScroll, BorderLayout.CENTER);
        resultPanel.revalidate(); resultPanel.repaint();
        updateEnabled();
    }

    private void showEmptyTable() {
        sections = List.of(); history = List.of();
        count.setText("Chưa có dữ liệu");
        summary.setText(" ");
        details.setText(" ");
        installTable(UiStyle.model("Dữ liệu"), 400);
    }

    private void displaySections(List<OpenCourseSection> data) {
        sections = data;
        DefaultTableModel m = UiStyle.model("Mã lớp HP", "Tên học phần", "TC",
                "Sĩ số", "Còn chỗ", "Giảng viên", "Lịch học", "Điều kiện thiếu", "Trùng lịch");
        for (OpenCourseSection s : data) m.addRow(new Object[]{
                s.sectionCode(), s.courseName(), s.credits(), s.enrolled() + "/" + s.capacity(),
                s.seatsRemaining(), UiStyle.value(s.instructor()), UiStyle.value(s.schedule()),
                prerequisite(s), s.hasScheduleConflict() ? "Có" : "Không"
        });
        installTable(m, 145, 250, 55, 85, 78, 180, 245, 200, 95);
        count.setText(data.size() + " lớp đang mở đăng ký");
        summary.setText("Theo chương trình đào tạo của tài khoản");
        details.setText("Chọn một lớp để xem chi tiết; hệ thống CSDL quyết định có được đăng ký hay không.");
        setStatus(data.isEmpty() ? "Không có lớp phù hợp với kỳ hoặc từ khóa." : "Đã tải lớp học phần.", false);
    }

    private String prerequisite(OpenCourseSection s) {
        return s.missingPrerequisites() == null || s.missingPrerequisites().isBlank()
                ? "Không" : s.missingPrerequisites();
    }

    private void displayHistory(List<RegistrationRecord> data) {
        history = data;
        DefaultTableModel m = UiStyle.model("Mã lớp HP", "Học phần", "TC", "Trạng thái",
                "Đăng ký lúc", "Hủy lúc", "Lý do hủy", "Điểm TK");
        for (RegistrationRecord r : data) m.addRow(new Object[]{
                r.sectionCode(), r.courseName(), r.credits(), registrationStatus(r.status()),
                r.registeredAt() == null ? "—" : r.registeredAt().format(TIME),
                r.droppedAt() == null ? "—" : r.droppedAt().format(TIME),
                UiStyle.value(r.dropReason()), UiStyle.value(r.finalScore())
        });
        installTable(m, 145, 250, 55, 125, 150, 150, 200, 85);
        long active = data.stream().filter(r -> "DA_DANG_KY".equals(r.status())).count();
        int credits = data.stream().filter(r -> "DA_DANG_KY".equals(r.status()))
                .mapToInt(RegistrationRecord::credits).sum();
        count.setText(active + " lớp hiệu lực  ·  " + credits + " tín chỉ");
        summary.setText(data.size() + " lượt đăng ký trong kỳ, gồm cả các lượt đã hủy");
        details.setText("Chọn lượt đang có hiệu lực để hủy. Hạn hủy và quyền được kiểm tra tại CSDL.");
        setStatus(data.isEmpty() ? "Chưa có lượt đăng ký trong kỳ này." : "Đã tải lịch sử đăng ký.", false);
    }

    private void displayTimetable(List<TimetableRow> data) {
        DefaultTableModel m = UiStyle.model("Thứ", "Tiết", "Tuần", "Mã lớp HP",
                "Học phần", "Phòng", "Giảng viên");
        for (TimetableRow r : data) m.addRow(new Object[]{
                r.day(), r.firstPeriod() + "–" + r.lastPeriod(), r.firstWeek() + "–" + r.lastWeek(),
                r.section(), r.course(), r.room(), r.teacher()
        });
        installTable(m, 105, 75, 80, 155, 240, 105, 190);
        count.setText(data.size() + " buổi học theo lịch");
        summary.setText("Sắp xếp theo thứ và tiết bắt đầu");
        details.setText("Các buổi học lấy từ lượt đăng ký còn hiệu lực của bạn.");
        setStatus(data.isEmpty() ? "Chưa có thời khóa biểu trong kỳ này." : "Đã tải thời khóa biểu.", false);
    }

    private void displayGrades(GradeReport report) {
        DefaultTableModel m = UiStyle.model("Học kỳ", "Mã HP", "Học phần", "TC",
                "Quá trình", "Thi", "Tổng kết", "Chữ", "Hệ 4", "Kết quả", "Tính GPA");
        for (var g : report.grades()) m.addRow(new Object[]{
                g.semester(), g.courseCode(), g.course(), g.credits(),
                UiStyle.value(g.process()), UiStyle.value(g.exam()), UiStyle.value(g.total()),
                g.letter(), UiStyle.value(g.scale4()), g.outcome(), g.excluded() ? "Không" : "Có"
        });
        installTable(m, 80, 100, 225, 55, 90, 75, 88, 58, 66, 110, 85);
        var gpa = report.cumulative();
        count.setText(gpa == null ? "GPA tích lũy: chưa có dữ liệu"
                : "GPA tích lũy: " + UiStyle.value(gpa.value()) + "/4  ·  " + gpa.earnedCredits() + " TC tích lũy");
        summary.setText(gpa == null ? " " : "TC đã học: " + gpa.studiedCredits()
                + "  ·  Xếp loại: " + UiStyle.value(gpa.classification()));
        details.setText("GPA là GPA tích lũy toàn khóa theo view của CSDL. Bảng chỉ hiện điểm đã công bố"
                + (allGrades.isSelected() ? " ở mọi học kỳ." : " trong học kỳ đang chọn."));
        setStatus(report.grades().size() + " kết quả đã công bố.", false);
    }

    private void selectionChanged() {
        int i = selectedIndex();
        if (i >= 0 && page == Page.OPEN && i < sections.size()) {
            var s = sections.get(i);
            details.setText(s.courseCode() + " · " + s.courseName() + " (" + s.sectionCode()
                    + ")\nLịch: " + UiStyle.value(s.schedule()) + " | Còn " + s.seatsRemaining()
                    + " chỗ | Trùng lịch: " + (s.hasScheduleConflict() ? "Có" : "Không")
                    + "\nĐiều kiện thiếu: " + prerequisite(s));
        } else if (i >= 0 && page == Page.HISTORY && i < history.size()) {
            var r = history.get(i);
            details.setText(r.courseCode() + " · " + r.courseName() + " (" + r.sectionCode()
                    + ")\nTrạng thái: " + registrationStatus(r.status())
                    + "\nLý do hủy: " + UiStyle.value(r.dropReason()));
        }
        updateEnabled();
    }

    private int selectedIndex() {
        if (table == null || table.getSelectedRow() < 0) return -1;
        return table.convertRowIndexToModel(table.getSelectedRow());
    }

    private void registerSelected() {
        int i = selectedIndex();
        if (busy || page != Page.OPEN || i < 0 || i >= sections.size()) return;
        OpenCourseSection s = sections.get(i);
        int answer = JOptionPane.showConfirmDialog(this,
                "Đăng ký " + s.courseName() + " (" + s.sectionCode() + ")?",
                "Xác nhận đăng ký", JOptionPane.YES_NO_OPTION);
        if (answer != JOptionPane.YES_OPTION) return;
        UUID key = pendingRequests.computeIfAbsent(s.sectionId(), id -> UUID.randomUUID());
        run("Đang gửi yêu cầu đăng ký…",
                () -> registration.register(user, user.studentId(), s.sectionId(), key),
                result -> {
                    // Chỉ bỏ UUID khi đã nhận được phản hồi rõ ràng từ thủ tục.
                    pendingRequests.remove(s.sectionId());
                    showResult(result);
                    refresh();
                });
    }

    private void dropSelected() {
        int i = selectedIndex();
        if (busy || page != Page.HISTORY || i < 0 || i >= history.size()) return;
        RegistrationRecord r = history.get(i);
        if (!"DA_DANG_KY".equals(r.status())) return;
        String reason = JOptionPane.showInputDialog(this,
                "Nhập lý do hủy lớp " + r.sectionCode() + ":", "Xác nhận hủy",
                JOptionPane.QUESTION_MESSAGE);
        if (reason == null) return;
        reason = reason.trim();
        if (reason.isEmpty() || reason.length() > 255) {
            JOptionPane.showMessageDialog(this, "Lý do phải có từ 1 đến 255 ký tự.");
            return;
        }
        String finalReason = reason;
        run("Đang gửi yêu cầu hủy…",
                () -> registration.drop(user, r.registrationId(), finalReason),
                result -> { showResult(result); refresh(); });
    }

    private void showResult(ProcedureResult result) {
        JOptionPane.showMessageDialog(this, UiStyle.value(result.message())
                        + "\nMã kết quả: " + result.code(),
                result.succeeded() ? "Đã xử lý" : "Yêu cầu không được chấp nhận",
                result.succeeded() ? JOptionPane.INFORMATION_MESSAGE : JOptionPane.WARNING_MESSAGE);
    }

    private <T> void run(String progress, Callable<T> operation, Consumer<T> finished) {
        if (busy) return;
        busy = true;
        setStatus(progress, false);
        updateEnabled();
        new SwingWorker<T, Void>() {
            @Override protected T doInBackground() throws Exception { return operation.call(); }
            @Override protected void done() {
                busy = false;
                updateEnabled();
                try {
                    finished.accept(get());
                } catch (InterruptedException ex) {
                    Thread.currentThread().interrupt();
                    setStatus("Thao tác bị gián đoạn. Hãy tải lại dữ liệu.", true);
                } catch (ExecutionException ex) {
                    Throwable cause = ex.getCause();
                    String message = cause instanceof SecurityException ? cause.getMessage()
                            : "Không thể xử lý. Kiểm tra MySQL, quyền app_rw và cấu hình .env.";
                    setStatus(message, true);
                    if (cause instanceof java.sql.SQLException sql)
                        System.err.println("DT04 SQLState=" + sql.getSQLState() + ", code=" + sql.getErrorCode());
                    JOptionPane.showMessageDialog(CourseRegistrationFrame.this,
                            message + "\nNếu vừa gửi đăng ký/hủy, kiểm tra lịch sử trước khi thử lại.",
                            "Lỗi thao tác", JOptionPane.ERROR_MESSAGE);
                }
            }
        }.execute();
    }

    private void updateEnabled() {
        navigation.values().forEach(b -> b.setEnabled(!busy));
        reload.setEnabled(!busy);
        logout.setEnabled(!busy);
        semester.setEnabled(!busy && !(page == Page.GRADES && allGrades.isSelected()));
        keyword.setEnabled(!busy);
        allGrades.setEnabled(!busy);
        if (table != null) table.setEnabled(!busy);
        int i = selectedIndex();
        boolean allowed = page == Page.OPEN && i >= 0 && i < sections.size()
                || page == Page.HISTORY && i >= 0 && i < history.size()
                && "DA_DANG_KY".equals(history.get(i).status());
        action.setEnabled(!busy && allowed);
    }

    private void setStatus(String text, boolean error) {
        status.setText(text);
        status.setForeground(error ? UiStyle.DANGER : UiStyle.MUTED);
    }

    private static String registrationStatus(String s) {
        return switch (s) {
            case "DA_DANG_KY" -> "Đã đăng ký";
            case "DA_HUY" -> "Đã hủy";
            default -> s;
        };
    }

    private static String termStatus(String s) {
        return switch (s) {
            case "MO_DANG_KY" -> "Đang mở đăng ký";
            case "DANG_HOC" -> "Đang học";
            case "DA_CHOT" -> "Đã chốt";
            default -> s;
        };
    }
}
