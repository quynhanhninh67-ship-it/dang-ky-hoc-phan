package vn.utt.dkhp.ui;

import org.junit.jupiter.api.Test;
import javax.swing.SwingUtilities;
import static org.junit.jupiter.api.Assertions.*;

class UiStyleTest {
    @Test void displayedTableIsNotEditable() {
        var model = UiStyle.model("Mã học phần", "Tên");
        model.addRow(new Object[]{"IT2008", "Lập trình web"});
        assertFalse(model.isCellEditable(0, 0));
        assertFalse(model.isCellEditable(0, 1));
        assertEquals("IT2008", model.getValueAt(0, 0));
    }

    @Test void sortingKeepsCorrectModelRow() throws Exception {
        SwingUtilities.invokeAndWait(() -> {
            var model = UiStyle.model("Mã lớp");
            model.addRow(new Object[]{"B"});
            model.addRow(new Object[]{"A"});
            var table = UiStyle.table(model, 120);
            table.getRowSorter().toggleSortOrder(0);
            assertEquals(1, table.convertRowIndexToModel(0));
        });
    }
}
