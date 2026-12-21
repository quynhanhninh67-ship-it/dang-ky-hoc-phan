package vn.utt.dkhp.ui;

import java.awt.*;
import javax.swing.*;
import javax.swing.border.EmptyBorder;
import javax.swing.table.DefaultTableModel;
import javax.swing.table.DefaultTableCellRenderer;

final class UiStyle {
    static final Color NAVY = new Color(26, 47, 77);
    static final Color BLUE = new Color(27, 102, 171);
    static final Color LIGHT = new Color(240, 245, 250);
    static final Color TEXT = new Color(32, 49, 68);
    static final Color MUTED = new Color(85, 105, 126);
    static final Color LINE = new Color(213, 225, 237);
    static final Color DANGER = new Color(159, 45, 42);
    static final Font NORMAL = new Font("Segoe UI", Font.PLAIN, 14);
    private UiStyle() { }

    static JLabel label(String text, int size, boolean bold, Color color) {
        JLabel label = new JLabel(text);
        label.setFont(new Font("Segoe UI", bold ? Font.BOLD : Font.PLAIN, size));
        label.setForeground(color);
        return label;
    }

    static JButton button(String title, Color background, Color foreground) {
        JButton b = new JButton(title);
        b.setUI(new javax.swing.plaf.basic.BasicButtonUI());
        b.setFont(NORMAL.deriveFont(Font.BOLD));
        b.setForeground(foreground);
        b.setBackground(background);
        b.setOpaque(true);
        b.setBorder(new EmptyBorder(10, 16, 10, 16));
        b.setFocusPainted(true);
        b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        return b;
    }

    static JPanel whitePanel(LayoutManager layout) {
        JPanel p = new JPanel(layout);
        p.setBackground(Color.WHITE);
        return p;
    }

    static void styleField(JTextField field) {
        field.setFont(NORMAL);
        field.setBorder(BorderFactory.createCompoundBorder(
                BorderFactory.createLineBorder(LINE), new EmptyBorder(8, 10, 8, 10)));
        field.setPreferredSize(new Dimension(220, 38));
    }

    static DefaultTableModel model(String... columns) {
        return new DefaultTableModel(columns, 0) {
            @Override public boolean isCellEditable(int row, int column) { return false; }
        };
    }

    static JTable table(DefaultTableModel model, int... widths) {
        JTable t = new JTable(model);
        t.setFont(NORMAL);
        t.setRowHeight(34);
        t.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        t.setAutoCreateRowSorter(true);
        t.setAutoResizeMode(JTable.AUTO_RESIZE_OFF);
        t.setShowVerticalLines(false);
        t.setGridColor(LINE);
        t.setSelectionBackground(new Color(218, 234, 249));
        t.setSelectionForeground(TEXT);
        t.getTableHeader().setFont(NORMAL.deriveFont(Font.BOLD));
        t.getTableHeader().setReorderingAllowed(false);
        t.getTableHeader().setPreferredSize(new Dimension(0, 38));
        DefaultTableCellRenderer renderer = new DefaultTableCellRenderer() {
            @Override public Component getTableCellRendererComponent(JTable table, Object value,
                         boolean selected, boolean focus, int row, int column) {
                super.getTableCellRendererComponent(table, value, selected, focus, row, column);
                setBorder(new EmptyBorder(0, 10, 0, 10));
                if (!selected) {
                    setBackground(row % 2 == 0 ? Color.WHITE : new Color(248, 250, 253));
                    setForeground(TEXT);
                }
                setToolTipText(value == null ? null : String.valueOf(value));
                return this;
            }
        };
        t.setDefaultRenderer(Object.class, renderer);
        for (int i = 0; i < widths.length; i++)
            t.getColumnModel().getColumn(i).setPreferredWidth(widths[i]);
        return t;
    }

    static JScrollPane scroll(JTable table) {
        JScrollPane p = new JScrollPane(table);
        table.setFillsViewportHeight(true);
        p.setBorder(BorderFactory.createLineBorder(LINE));
        p.getViewport().setBackground(Color.WHITE);
        return p;
    }

    static String value(Object v) { return v == null ? "—" : String.valueOf(v); }
}
