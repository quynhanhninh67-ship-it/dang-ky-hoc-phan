package vn.utt.dkhp;

import javax.swing.SwingUtilities;
import javax.swing.UIManager;
import vn.utt.dkhp.ui.LoginDialog;

public final class DkhpApplication {
    private DkhpApplication() { }

    public static void main(String[] args) {
        SwingUtilities.invokeLater(() -> {
            try {
                UIManager.setLookAndFeel(UIManager.getSystemLookAndFeelClassName());
            } catch (Exception ignored) {
                // Swing vẫn có giao diện mặc định khi hệ thống không hỗ trợ.
            }
            LoginDialog.showLogin();
        });
    }
}
