package vn.utt.dkhp.ui;

import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.repository.JdbcAccountRepository;
import vn.utt.dkhp.service.AuthenticationException;
import vn.utt.dkhp.service.AuthenticationService;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JDialog;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JPasswordField;
import javax.swing.JTextField;
import javax.swing.SwingWorker;
import java.awt.BorderLayout;
import java.awt.Dimension;
import java.awt.GridBagConstraints;
import java.awt.GridBagLayout;
import java.awt.Insets;
import java.sql.SQLException;

public final class LoginDialog extends JDialog {
    private final JTextField usernameField = new JTextField(22);
    private final JPasswordField passwordField = new JPasswordField(22);
    private final JButton loginButton = new JButton("Đăng nhập");

    public LoginDialog() {
        super((java.awt.Frame) null, "Đăng ký học phần", true);
        setDefaultCloseOperation(DISPOSE_ON_CLOSE);
        setLayout(new BorderLayout(12, 12));

        JLabel title = new JLabel("HỆ THỐNG ĐĂNG KÝ HỌC PHẦN");
        title.setBorder(BorderFactory.createEmptyBorder(18, 18, 4, 18));
        add(title, BorderLayout.NORTH);

        JPanel fields = new JPanel(new GridBagLayout());
        fields.setBorder(BorderFactory.createEmptyBorder(4, 18, 4, 18));
        GridBagConstraints constraints = new GridBagConstraints();
        constraints.insets = new Insets(6, 4, 6, 4);
        constraints.anchor = GridBagConstraints.LINE_START;
        constraints.gridx = 0;
        constraints.gridy = 0;
        fields.add(new JLabel("Tên đăng nhập"), constraints);
        constraints.gridx = 1;
        fields.add(usernameField, constraints);
        constraints.gridx = 0;
        constraints.gridy++;
        fields.add(new JLabel("Mật khẩu"), constraints);
        constraints.gridx = 1;
        fields.add(passwordField, constraints);
        add(fields, BorderLayout.CENTER);

        JPanel actions = new JPanel();
        actions.setBorder(BorderFactory.createEmptyBorder(0, 18, 18, 18));
        actions.add(loginButton);
        add(actions, BorderLayout.SOUTH);

        loginButton.addActionListener(event -> authenticate());
        passwordField.addActionListener(event -> authenticate());
        getRootPane().setDefaultButton(loginButton);
        pack();
        setMinimumSize(new Dimension(380, getHeight()));
        setLocationRelativeTo(null);
    }

    private void authenticate() {
        String username = usernameField.getText();
        char[] password = passwordField.getPassword();
        if (username.isBlank() || password.length == 0) {
            JOptionPane.showMessageDialog(this, "Nhập tên đăng nhập và mật khẩu.",
                    "Thiếu thông tin", JOptionPane.WARNING_MESSAGE);
            return;
        }

        loginButton.setEnabled(false);
        new SwingWorker<UserSession, Void>() {
            @Override
            protected UserSession doInBackground() throws SQLException, AuthenticationException {
                return new AuthenticationService(new JdbcAccountRepository())
                        .authenticate(username, new String(password));
            }

            @Override
            protected void done() {
                loginButton.setEnabled(true);
                java.util.Arrays.fill(password, '\0');
                try {
                    UserSession session = get();
                    if (session.role() != Role.SINH_VIEN) {
                        JOptionPane.showMessageDialog(LoginDialog.this,
                                "Giao diện hiện chỉ triển khai luồng dành cho sinh viên. "
                                        + "Màn hình nghiệp vụ cho cán bộ chưa có trong ứng dụng.",
                                "Chức năng chưa khả dụng", JOptionPane.INFORMATION_MESSAGE);
                        return;
                    }
                    dispose();
                    new CourseRegistrationFrame(session).setVisible(true);
                } catch (java.util.concurrent.ExecutionException exception) {
                    Throwable cause = exception.getCause();
                    String message = cause instanceof AuthenticationException
                            ? cause.getMessage()
                            : "Không thể đăng nhập: " + cause.getMessage();
                    JOptionPane.showMessageDialog(LoginDialog.this, message,
                            "Đăng nhập thất bại", JOptionPane.ERROR_MESSAGE);
                } catch (InterruptedException exception) {
                    Thread.currentThread().interrupt();
                    JOptionPane.showMessageDialog(LoginDialog.this, "Tác vụ đăng nhập bị gián đoạn.",
                            "Đăng nhập thất bại", JOptionPane.ERROR_MESSAGE);
                }
            }
        }.execute();
    }
}
