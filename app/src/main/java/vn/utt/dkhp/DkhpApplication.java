package vn.utt.dkhp;

import vn.utt.dkhp.ui.LoginDialog;

import javax.swing.SwingUtilities;
import javax.swing.UIManager;

public final class DkhpApplication {
    private DkhpApplication() {
    }

    public static void main(String[] args) {
        SwingUtilities.invokeLater(() -> {
            try {
                UIManager.setLookAndFeel(UIManager.getSystemLookAndFeelClassName());
            } catch (ReflectiveOperationException | javax.swing.UnsupportedLookAndFeelException exception) {
                System.err.println("Không thể dùng giao diện hệ thống: " + exception.getMessage());
            }
            new LoginDialog().setVisible(true);
        });
    }
}
