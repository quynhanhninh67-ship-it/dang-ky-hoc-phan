package vn.utt.dkhp.ui;

import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.JdbcAccountRepository;
import vn.utt.dkhp.service.AuthenticationException;
import vn.utt.dkhp.service.AuthenticationService;

import javax.swing.*;
import javax.swing.border.EmptyBorder;
import java.awt.*;
import java.util.Arrays;
import java.util.concurrent.ExecutionException;

public final class LoginDialog extends JFrame {
    private final JTextField username = new JTextField(20);
    private final JPasswordField password = new JPasswordField(20);
    private final JButton login = UiStyle.button("Đăng nhập", UiStyle.BLUE, Color.WHITE);
    private final JLabel status = UiStyle.label("Nhập tài khoản của bạn.", 13, false, UiStyle.MUTED);

    public static void showLogin() { new LoginDialog().setVisible(true); }

    private LoginDialog() {
        super("DT04 - Đăng nhập");
        setDefaultCloseOperation(EXIT_ON_CLOSE);
        setResizable(false);
        JPanel root = new JPanel(new BorderLayout());
        root.setBackground(Color.WHITE);
        JPanel brand = new JPanel();
        brand.setLayout(new BoxLayout(brand, BoxLayout.Y_AXIS));
        brand.setBackground(UiStyle.NAVY);
        brand.setBorder(new EmptyBorder(35, 30, 35, 30));
        brand.setPreferredSize(new Dimension(280, 420));
        JLabel project = UiStyle.label("DT04", 42, true, Color.WHITE);
        brand.add(project);
        brand.add(Box.createVerticalStrut(22));
        brand.add(UiStyle.label("ĐĂNG KÝ", 23, true, Color.WHITE));
        brand.add(UiStyle.label("HỌC PHẦN", 23, true, Color.WHITE));
        brand.add(Box.createVerticalStrut(14));
        brand.add(UiStyle.label("Hệ thống quản lý học vụ", 14, false, new Color(186, 211, 235)));
        brand.add(Box.createVerticalGlue());
        brand.add(UiStyle.label("Đồ án cơ sở dữ liệu · UTT", 13, false, new Color(186, 211, 235)));
        root.add(brand, BorderLayout.WEST);

        JPanel form = UiStyle.whitePanel(new GridBagLayout());
        form.setBorder(new EmptyBorder(24, 32, 24, 32));
        GridBagConstraints c = new GridBagConstraints();
        c.gridx = 0; c.weightx = 1; c.fill = GridBagConstraints.HORIZONTAL;
        c.anchor = GridBagConstraints.WEST;
        c.insets = new Insets(5, 0, 5, 0);
        c.gridy = 0; form.add(UiStyle.label("Đăng nhập", 26, true, UiStyle.TEXT), c);
        c.gridy++; form.add(UiStyle.label("Tên đăng nhập", 14, true, UiStyle.TEXT), c);
        UiStyle.styleField(username);
        c.gridy++; form.add(username, c);
        c.gridy++; form.add(UiStyle.label("Mật khẩu", 14, true, UiStyle.TEXT), c);
        UiStyle.styleField(password);
        c.gridy++; form.add(password, c);
        char echo = password.getEchoChar();
        JCheckBox reveal = new JCheckBox("Hiện mật khẩu");
        reveal.setOpaque(false);
        reveal.addActionListener(e -> password.setEchoChar(reveal.isSelected() ? (char) 0 : echo));
        c.gridy++; form.add(reveal, c);
        c.gridy++; c.insets = new Insets(12, 0, 6, 0); form.add(login, c);
        c.gridy++; c.insets = new Insets(4, 0, 4, 0); form.add(status, c);
        root.add(form, BorderLayout.CENTER);
        setContentPane(root);
        getRootPane().setDefaultButton(login);
        login.addActionListener(e -> authenticate());
        setSize(760, 440);
        setLocationRelativeTo(null);
    }

    private void authenticate() {
        String name = username.getText().trim();
        char[] secret = password.getPassword();
        if (name.isEmpty() || secret.length == 0) {
            Arrays.fill(secret, '\0');
            message("Vui lòng điền tên đăng nhập và mật khẩu.", true);
            return;
        }
        login.setEnabled(false); username.setEnabled(false); password.setEnabled(false);
        message("Đang xác thực với MySQL…", false);
        new SwingWorker<UserSession, Void>() {
            @Override protected UserSession doInBackground() throws Exception {
                try {
                    return new AuthenticationService(new JdbcAccountRepository())
                            .authenticate(name, new String(secret));
                } finally { Arrays.fill(secret, '\0'); }
            }
            @Override protected void done() {
                login.setEnabled(true); username.setEnabled(true); password.setEnabled(true);
                password.setText("");
                try {
                    UserSession user = get();
                    if ((user.role() == Role.SINH_VIEN && user.studentId() == null)
                            || (user.role() == Role.GIANG_VIEN && user.lecturerId() == null)) {
                        message("Tài khoản chưa được liên kết hồ sơ.", true);
                        return;
                    }
                    JFrame next = user.role() == Role.SINH_VIEN
                            ? new CourseRegistrationFrame(user) : new StaffFrame(user);
                    dispose();
                    next.setVisible(true);
                } catch (InterruptedException ex) {
                    Thread.currentThread().interrupt(); message("Đăng nhập bị gián đoạn.", true);
                } catch (ExecutionException ex) {
                    Throwable cause = ex.getCause();
                    message(cause instanceof AuthenticationException
                            ? "Tên đăng nhập hoặc mật khẩu không đúng."
                            : "Không thể đăng nhập. Kiểm tra MySQL và .env.", true);
                }
            }
        }.execute();
    }

    private void message(String text, boolean error) {
        status.setText(text);
        status.setForeground(error ? UiStyle.DANGER : UiStyle.MUTED);
    }
}
