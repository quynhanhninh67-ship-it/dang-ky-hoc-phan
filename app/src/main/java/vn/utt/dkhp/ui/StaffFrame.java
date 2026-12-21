package vn.utt.dkhp.ui;

import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.repository.StaffCatalog;
import vn.utt.dkhp.repository.StaffRepository;
import javax.swing.*;
import javax.swing.border.EmptyBorder;
import javax.swing.table.*;
import javax.swing.event.DocumentListener;
import javax.swing.event.DocumentEvent;
import java.awt.*;
import java.math.BigDecimal;
import java.util.*;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.function.Consumer;
import java.util.regex.Pattern;

public final class StaffFrame extends JFrame {
    private final UserSession user;
    private final StaffRepository repo;
    private final JList<StaffCatalog> menu;
    private final JPanel content=new JPanel(new BorderLayout(0,12));
    private final JPanel actions=new JPanel(new FlowLayout(FlowLayout.LEFT,8,5));
    private final JLabel title=UiStyle.label("",27,true,UiStyle.TEXT);
    private final JLabel status=UiStyle.label("Đang tải dữ liệu…",13,false,UiStyle.MUTED);
    private final JTextField search=new JTextField(22);
    private final JPanel tablePanel=UiStyle.whitePanel(new BorderLayout());
    private final List<JButton> buttons=new ArrayList<>();
    private JButton logout;
    private StaffCatalog current;
    private StaffRepository.GridData data;
    private JTable table;
    private Long rosterSection;
    private boolean busy;

    public StaffFrame(UserSession user){
        super("DT04 - "+roleName(user.role()));this.user=user;this.repo=new StaffRepository(user);
        setDefaultCloseOperation(EXIT_ON_CLOSE);setMinimumSize(new Dimension(940,600));setSize(1280,780);
        JPanel root=new JPanel(new BorderLayout());root.setBackground(UiStyle.LIGHT);
        JPanel sidebar=new JPanel(new BorderLayout(0,16));sidebar.setBackground(UiStyle.NAVY);
        sidebar.setPreferredSize(new Dimension(245,720));sidebar.setBorder(new EmptyBorder(22,14,18,14));
        JPanel brand=new JPanel();brand.setLayout(new BoxLayout(brand,BoxLayout.Y_AXIS));brand.setOpaque(false);
        brand.add(UiStyle.label("DT04",36,true,Color.WHITE));
        brand.add(Box.createVerticalStrut(5));brand.add(UiStyle.label(roleName(user.role()),15,true,new Color(195,218,241)));
        sidebar.add(brand,BorderLayout.NORTH);
        StaffCatalog[] allowed=Arrays.stream(StaffCatalog.values()).filter(p->p.allows(user.role())).toArray(StaffCatalog[]::new);
        menu=new JList<>(allowed);menu.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        menu.setFixedCellHeight(37);menu.setBackground(UiStyle.NAVY);menu.setForeground(Color.WHITE);menu.setFont(UiStyle.NORMAL);
        menu.setCellRenderer(new DefaultListCellRenderer(){
            @Override public Component getListCellRendererComponent(JList<?> l,Object value,int i,boolean selected,boolean focus){
                JLabel label=(JLabel)super.getListCellRendererComponent(l,value,i,selected,focus);
                label.setBorder(new EmptyBorder(5,10,5,5));label.setFont(UiStyle.NORMAL.deriveFont(selected?Font.BOLD:Font.PLAIN));
                label.setBackground(selected?UiStyle.BLUE:UiStyle.NAVY);label.setForeground(Color.WHITE);return label;
            }
        });
        JScrollPane nav=new JScrollPane(menu);nav.setBorder(null);nav.getViewport().setBackground(UiStyle.NAVY);sidebar.add(nav,BorderLayout.CENTER);
        logout=UiStyle.button("Đăng xuất",Color.WHITE,UiStyle.NAVY);
        logout.addActionListener(e->{dispose();LoginDialog.showLogin();});sidebar.add(logout,BorderLayout.SOUTH);
        root.add(sidebar,BorderLayout.WEST);
        content.setBackground(UiStyle.LIGHT);content.setBorder(new EmptyBorder(22,24,18,24));
        JPanel header=new JPanel(new BorderLayout());header.setOpaque(false);
        header.add(title,BorderLayout.WEST);
        JPanel account=new JPanel();account.setLayout(new BoxLayout(account,BoxLayout.Y_AXIS));account.setOpaque(false);
        JLabel name=UiStyle.label(user.displayName(),16,true,UiStyle.TEXT);name.setAlignmentX(Component.RIGHT_ALIGNMENT);account.add(name);
        JLabel role=UiStyle.label(roleName(user.role())+" · "+user.username(),13,false,UiStyle.MUTED);role.setAlignmentX(Component.RIGHT_ALIGNMENT);account.add(role);header.add(account,BorderLayout.EAST);
        JPanel top=new JPanel(new BorderLayout(0,10));top.setOpaque(false);top.add(header,BorderLayout.NORTH);
        JPanel bar=UiStyle.whitePanel(new BorderLayout(8,5));bar.setBorder(new EmptyBorder(10,10,10,10));
        JPanel searchRow=UiStyle.whitePanel(new FlowLayout(FlowLayout.LEFT,8,0));
        searchRow.add(UiStyle.label("Tìm kiếm",14,true,UiStyle.TEXT));UiStyle.styleField(search);searchRow.add(search);bar.add(searchRow,BorderLayout.NORTH);
        actions.setOpaque(false);bar.add(actions,BorderLayout.CENTER);top.add(bar,BorderLayout.CENTER);content.add(top,BorderLayout.NORTH);
        tablePanel.setBorder(new EmptyBorder(10,10,10,10));content.add(tablePanel,BorderLayout.CENTER);content.add(status,BorderLayout.SOUTH);
        root.add(content,BorderLayout.CENTER);setContentPane(root);setLocationRelativeTo(null);
        menu.addListSelectionListener(e->{if(!e.getValueIsAdjusting()&&menu.getSelectedValue()!=null&&!busy){current=menu.getSelectedValue();rosterSection=null;search.setText("");refresh();}});
        search.getDocument().addDocumentListener(new DocumentListener(){
            public void insertUpdate(DocumentEvent e){filter();}public void removeUpdate(DocumentEvent e){filter();}public void changedUpdate(DocumentEvent e){filter();}
        });
        menu.setSelectedIndex(0);
    }
    private static String roleName(Role r){return switch(r){case QUAN_TRI->"Quản trị viên";case PHONG_DAO_TAO->"Phòng đào tạo";case GIANG_VIEN->"Giảng viên";case SINH_VIEN->"Sinh viên";};}
    private void button(String text,Runnable r){
        JButton b=UiStyle.button(text,UiStyle.BLUE,Color.WHITE);b.addActionListener(e->{
            try{r.run();}catch(RuntimeException error){showError(error);}
        });buttons.add(b);actions.add(b);
    }
    private void rebuildActions(){
        actions.removeAll();buttons.clear();
        button("Tải dữ liệu",this::refresh);
        if(rosterSection!=null){
            button("Quay lại lớp",()->{rosterSection=null;refresh();});
            button("Nhập / sửa điểm",()->gradeDialog(false));
            button("Công bố điểm",()->publish(rosterSection));
        }else if(current.editable()){
            button("Thêm mới",()->edit(false));button("Chỉnh sửa",()->edit(true));
            if(current.canDelete)button("Xóa cấu hình",this::remove);
            if(current==StaffCatalog.TERM){
                button("Mở đăng ký",()->changePhase("MO_DANG_KY"));button("Bắt đầu học",()->changePhase("DANG_HOC"));button("Chốt học kỳ",this::closeTerm);
            }
        }else switch(current){
            case HOLDS -> {button("Khóa đăng ký",this::addHold);button("Gỡ khóa",this::liftHold);}
            case PUBLISHED -> button("Điều chỉnh điểm",()->gradeDialog(true));
            case LECTURER_CLASSES -> {button("Danh sách sinh viên",()->{rosterSection=selectedId("lop_hp_id");search.setText("");refresh();});button("Công bố điểm",()->publish(selectedId("lop_hp_id")));}
            default -> {}
        }
        actions.revalidate();actions.repaint();
    }
    private void refresh(){
        title.setText(rosterSection==null?current.title:"Danh sách sinh viên & điểm");
        rebuildActions();data=null;table=null;tablePanel.removeAll();
        tablePanel.add(UiStyle.label("Đang tải từ MySQL…",16,false,UiStyle.MUTED),BorderLayout.CENTER);tablePanel.revalidate();tablePanel.repaint();
        run(()->rosterSection==null?repo.load(current):repo.roster(rosterSection),this::showData);
    }
    private void showData(StaffRepository.GridData result){
        data=result;
        DefaultTableModel model=UiStyle.model(data.columns().stream().map(StaffFrame::label).toArray(String[]::new));
        data.rows().forEach(model::addRow);
        int[] widths=data.columns().stream().mapToInt(c->c.contains("ten")||c.contains("ly_do")||c.contains("ghi_chu")||c.contains("dia_chi")?220:c.endsWith("_id")?100:c.contains("thoi_gian")||c.contains("_luc")||c.contains("ngay_")?165:140).toArray();
        table=UiStyle.table(model,widths);tablePanel.removeAll();tablePanel.add(UiStyle.scroll(table),BorderLayout.CENTER);
        tablePanel.revalidate();tablePanel.repaint();filter();
    }
    private void filter(){
        if(table==null)return;
        @SuppressWarnings("unchecked") TableRowSorter<TableModel> sorter=(TableRowSorter<TableModel>)table.getRowSorter();
        String q=search.getText().trim();sorter.setRowFilter(q.isEmpty()?null:RowFilter.regexFilter("(?iu)"+Pattern.quote(q)));
        status.setText(table.getRowCount()+" / "+data.rows().size()+" bản ghi");
    }
    private Object[] selected(){
        if(table==null||table.getSelectedRow()<0)throw new IllegalArgumentException("Hãy chọn một dòng trong bảng trước.");
        return data.rows().get(table.convertRowIndexToModel(table.getSelectedRow()));
    }
    private Object value(Object[] row,String col){int i=data.columns().indexOf(col);return i<0?null:row[i];}
    private long selectedId(String col){return Long.parseLong(String.valueOf(value(selected(),col)));}
    private String str(Object[] row,String col){Object v=value(row,col);return v==null?"":v instanceof Boolean b?(b?"1":"0"):String.valueOf(v);}
    private Object[] keys(Object[] row){return current.keys.stream().map(k->value(row,k)).toArray();}
    private void edit(boolean editing){
        StaffCatalog page=current;Object[] row=editing?selected():null;
        if(editing&&page==StaffCatalog.ACCOUNT&&selectedId("tai_khoan_id")==user.accountId()){throw new IllegalArgumentException("Không chỉnh sửa tài khoản đang đăng nhập.");}
        List<StaffCatalog.Field> fields=page.editFields(!editing);
        Form form=new Form();
        for(StaffCatalog.Field f:fields){
            String initial=editing?str(row,f.name()):f.initial();
            form.add(f.name(),label(f.name())+(f.nullable()?" (không bắt buộc)":" *"),initial,f.choices());
        }
        JPasswordField password=null;
        if(page==StaffCatalog.ACCOUNT){password=new JPasswordField(25);UiStyle.styleField(password);form.addComponent("Mật khẩu "+(editing?"mới (để trống nếu giữ nguyên)":"(tối thiểu 8 ký tự)"),password);}
        if(!form.show((editing?"Chỉnh sửa ":"Thêm ")+page.title,"Ngày: YYYY-MM-DD  ·  Ngày giờ: YYYY-MM-DD HH:MM:SS. ID tham chiếu lấy từ bảng tương ứng."))return;
        char[] secret=password==null?null:password.getPassword();Map<String,String> vals=form.values();Object[] ids=editing?keys(row):null;
        run(()->{try{repo.save(page,ids,vals,secret);return "Đã lưu dữ liệu.";}finally{if(secret!=null)Arrays.fill(secret,'\0');}},this::saved);
    }
    private void remove(){
        StaffCatalog page=current;Object[] ids=keys(selected());
        if(confirm("Xóa cấu hình đã chọn?"))run(()->{repo.remove(page,ids);return "Đã xóa cấu hình.";},this::saved);
    }
    private void addHold(){
        Form form=new Form();form.add("sv","ID sinh viên *","",List.of());form.add("type","Loại khóa *","HOC_PHI",List.of("HOC_PHI","HOC_VU","KY_LUAT","HANH_CHINH"));form.add("reason","Lý do *","",List.of());form.add("until","Kết thúc (không bắt buộc)","",List.of());
        if(form.show("Khóa đăng ký","Tra ID tại mục Sinh viên. Ngày giờ: YYYY-MM-DD HH:MM:SS.")){
            Map<String,String> v=form.values();long student=Long.parseLong(v.get("sv"));
            run(()->{repo.addHold(student,v.get("type"),v.get("reason"),v.get("until"));return "Đã khóa đăng ký.";},this::saved);
        }
    }
    private void liftHold(){long id=selectedId("hold_id");if(confirm("Gỡ khóa đã chọn?"))run(()->{repo.liftHold(id);return "Đã gỡ khóa.";},this::saved);}
    private void gradeDialog(boolean adjust){
        Object[] row=selected();long id=selectedId("dang_ky_id");Form form=new Form();
        form.add("qt","Điểm quá trình",str(row,"diem_qua_trinh"),List.of());
        form.add("thi","Điểm thi",str(row,"diem_thi"),List.of());
        if(adjust)form.add("reason","Lý do điều chỉnh *","",List.of());
        else {form.add("attempt","Lần thi",str(row,"lan_thi").isBlank()?"1":str(row,"lan_thi"),List.of("1","2"));form.add("note","Ghi chú",str(row,"ghi_chu"),List.of());}
        if(!form.show(adjust?"Điều chỉnh điểm đã công bố":"Nhập điểm sinh viên",str(row,"ma_sv")+" · "+str(row,"ho_ten")+" · Điểm từ 0–10"+(adjust?"":" (để trống nếu chưa có)")))return;
        Map<String,String> v=form.values();BigDecimal qt=decimal(v.get("qt")),thi=decimal(v.get("thi"));
        if(adjust)run(()->repo.adjust(id,qt,thi,v.get("reason")),this::result);
        else run(()->{repo.enterGrade(id,qt,thi,Integer.parseInt(v.get("attempt")),v.get("note"));return "Đã lưu điểm.";},this::saved);
    }
    private static BigDecimal decimal(String s){return s.isBlank()?null:new BigDecimal(s);}
    private void publish(long id){if(confirm("Công bố điểm lớp đã chọn? Sau khi công bố, giảng viên không thể sửa trực tiếp."))run(()->repo.publish(id),this::result);}
    private void changePhase(String phase){long id=selectedId("hoc_ky_id");if(confirm("Chuyển trạng thái học kỳ sang "+phase+"?"))run(()->repo.phase(id,phase),this::result);}
    private void closeTerm(){long id=selectedId("hoc_ky_id");if(confirm("Chốt học kỳ? Không thể mở lại kỳ đã chốt."))run(()->repo.closeTerm(id),this::result);}
    private boolean confirm(String s){return JOptionPane.showConfirmDialog(this,s,"Xác nhận",JOptionPane.YES_NO_OPTION)==JOptionPane.YES_OPTION;}
    private void saved(String message){JOptionPane.showMessageDialog(this,message,"Thành công",JOptionPane.INFORMATION_MESSAGE);refresh();}
    private void result(StaffRepository.Result result){JOptionPane.showMessageDialog(this,result.message()+"\nMã kết quả: "+result.code(),"Kết quả",result.ok()?JOptionPane.INFORMATION_MESSAGE:JOptionPane.WARNING_MESSAGE);if(result.ok())refresh();}
    private void showError(Throwable e){String msg=e.getMessage();if(msg==null||msg.isBlank())msg=e.getClass().getSimpleName();JOptionPane.showMessageDialog(this,msg,"Không thể thực hiện",JOptionPane.WARNING_MESSAGE);status.setText("Thao tác không thành công.");}
    private void setBusy(boolean value){busy=value;menu.setEnabled(!value);logout.setEnabled(!value);buttons.forEach(b->b.setEnabled(!value));if(value)status.setText("Đang xử lý với MySQL…");}
    private <T> void run(Callable<T> work,Consumer<T> completed){
        if(busy)return;setBusy(true);
        new SwingWorker<T,Void>(){
            protected T doInBackground()throws Exception{return work.call();}
            protected void done(){setBusy(false);if(!isDisplayable())return;try{completed.accept(get());}catch(Exception e){showError(e.getCause()==null?e:e.getCause());}}
        }.execute();
    }
    private final class Form{
        private final JPanel panel=UiStyle.whitePanel(new GridBagLayout());
        private final Map<String,JComponent> inputs=new LinkedHashMap<>();
        private int row;
        void add(String key,String title,String initial,List<String> options){
            JComponent input;
            if(options.isEmpty()){JTextField f=new JTextField(initial,28);UiStyle.styleField(f);input=f;}
            else{JComboBox<String> box=new JComboBox<>(options.toArray(String[]::new));box.setFont(UiStyle.NORMAL);box.setSelectedItem(initial);input=box;}
            inputs.put(key,input);addComponent(title,input);
        }
        void addComponent(String title,JComponent input){
            GridBagConstraints c=new GridBagConstraints();c.gridx=0;c.gridy=row;c.anchor=GridBagConstraints.WEST;c.insets=new Insets(5,8,5,8);panel.add(UiStyle.label(title,13,true,UiStyle.TEXT),c);
            c.gridx=1;c.fill=GridBagConstraints.HORIZONTAL;c.weightx=1;panel.add(input,c);row++;
        }
        boolean show(String heading,String hint){
            JScrollPane sc=new JScrollPane(panel);sc.setPreferredSize(new Dimension(660,Math.min(450,Math.max(120,row*46+20))));sc.setBorder(null);
            JPanel root=new JPanel(new BorderLayout(0,10));JTextArea note=new JTextArea(hint);note.setLineWrap(true);note.setWrapStyleWord(true);note.setOpaque(false);note.setEditable(false);note.setFont(UiStyle.NORMAL);root.add(note,BorderLayout.NORTH);root.add(sc,BorderLayout.CENTER);
            return JOptionPane.showConfirmDialog(StaffFrame.this,root,heading,JOptionPane.OK_CANCEL_OPTION,JOptionPane.PLAIN_MESSAGE)==JOptionPane.OK_OPTION;
        }
        Map<String,String> values(){
            Map<String,String> out=new LinkedHashMap<>();inputs.forEach((k,v)->out.put(k,v instanceof JTextField f?f.getText().trim():String.valueOf(((JComboBox<?>)v).getSelectedItem())));return out;
        }
    }
    private static String label(String name){
        return switch(name){
            case "khoa_id"->"ID khoa";case "bo_mon_id"->"ID bộ môn";case "nganh_id"->"ID ngành";case "hoc_phan_id"->"ID học phần";case "hoc_phan_dk_id"->"ID học phần điều kiện";case "sinh_vien_id"->"ID sinh viên";case "giang_vien_id"->"ID giảng viên";case "lop_id"->"ID lớp hành chính";case "lop_hp_id"->"ID lớp học phần";case "hoc_ky_id"->"ID học kỳ";case "phong_id"->"ID phòng";case "tai_khoan_id"->"ID tài khoản";case "dang_ky_id"->"ID đăng ký";case "hold_id"->"ID khóa";case "dot_id"->"ID đợt";
            case "ma_khoa"->"Mã khoa";case "ten_khoa"->"Tên khoa";case "ma_bo_mon"->"Mã bộ môn";case "ten_bo_mon"->"Tên bộ môn";case "ma_nganh"->"Mã ngành";case "ten_nganh"->"Tên ngành";case "ma_hp"->"Mã HP";case "ten_hp"->"Học phần";case "ma_sv"->"Mã SV";case "ma_gv"->"Mã GV";case "ma_lop_hp"->"Mã lớp HP";case "ma_lop"->"Mã lớp";case "ten_lop"->"Tên lớp";case "ma_hoc_ky"->"Mã học kỳ";case "ma_phong"->"Mã phòng";case "ho_ten"->"Họ tên";case "ho_dem"->"Họ đệm";case "ten"->"Tên";case "trang_thai"->"Trạng thái";case "vai_tro"->"Vai trò";case "ten_dang_nhap"->"Tên đăng nhập";case "ten_hien_thi"->"Tên hiển thị";case "is_active"->"Hoạt động (1/0)";case "diem_qua_trinh"->"Điểm quá trình";case "diem_thi"->"Điểm thi";case "diem_cong_bo_luc"->"Công bố lúc";case "si_so_hien_tai"->"Sĩ số hiện tại";case "si_so_toi_da"->"Sĩ số tối đa";case "si_so_toi_thieu"->"Sĩ số tối thiểu";case "so_tin_chi"->"Tín chỉ";case "ly_do"->"Lý do";case "ghi_chu"->"Ghi chú";case "lan_thi"->"Lần thi";case "thoi_gian"->"Thời gian";case "hanh_dong"->"Hành động";case "ten_dot"->"Tên đợt";
            case "trinh_do"->"Trình độ";case "tong_tin_chi_ctdt"->"Tổng tín chỉ CTĐT";case "hoc_ky_goi_y"->"Học kỳ gợi ý";case "loai_hp"->"Loại học phần";case "khoi_kien_thuc"->"Khối kiến thức";case "loai_dieu_kien"->"Loại điều kiện";case "so_tiet_lt"->"Tiết lý thuyết";case "so_tiet_th"->"Tiết thực hành";case "ty_le_qua_trinh"->"Tỷ lệ quá trình";case "mo_ta"->"Mô tả";case "ngay_thanh_lap"->"Ngày thành lập";
            case "nam_hoc"->"Năm học";case "so_thu_tu"->"Học kỳ thứ";case "ngay_bat_dau"->"Ngày bắt đầu";case "ngay_ket_thuc"->"Ngày kết thúc";case "han_huy_dang_ky"->"Hạn hủy đăng ký";case "tin_chi_toi_thieu"->"TC tối thiểu";case "tin_chi_toi_da"->"TC tối đa";case "khoa_ap_dung"->"Khóa áp dụng";case "bat_dau"->"Bắt đầu";case "ket_thuc"->"Kết thúc";
            case "toa_nha"->"Tòa nhà";case "tang"->"Tầng";case "suc_chua"->"Sức chứa";case "loai_phong"->"Loại phòng";case "nhom"->"Nhóm";case "buoi_so"->"Buổi số";case "thu"->"Thứ (2–8)";case "tiet_bat_dau"->"Tiết bắt đầu";case "so_tiet"->"Số tiết";case "tuan_bat_dau"->"Tuần bắt đầu";case "tuan_ket_thuc"->"Tuần kết thúc";
            case "gioi_tinh"->"Giới tính";case "hoc_vi"->"Học vị";case "dien_thoai"->"Điện thoại";case "quan_ly_id"->"ID quản lý";case "co_van_id"->"ID cố vấn";case "nam_nhap_hoc"->"Năm nhập học";case "ngay_vao_lam"->"Ngày vào làm";case "ngay_sinh"->"Ngày sinh";case "so_cccd"->"Số CCCD";case "ngay_cap_cccd"->"Ngày cấp CCCD";case "noi_sinh"->"Nơi sinh";case "que_quan"->"Quê quán";case "dia_chi_thuong_tru"->"Địa chỉ thường trú";case "dan_toc"->"Dân tộc";case "ton_giao"->"Tôn giáo";case "ho_ten_phu_huynh"->"Họ tên phụ huynh";case "dien_thoai_phu_huynh"->"Điện thoại phụ huynh";
            case "loai_khoa"->"Loại khóa";case "nguoi_tao_id"->"ID người tạo";case "nguoi_go_id"->"ID người gỡ";case "thoi_gian_go"->"Thời gian gỡ";case "lan_dang_nhap_cuoi"->"Đăng nhập cuối";case "bang_tac_dong"->"Bảng tác động";case "khoa_ban_ghi"->"Khóa bản ghi";case "du_lieu_cu"->"Dữ liệu cũ";case "du_lieu_moi"->"Dữ liệu mới";case "ty_le_lap_day"->"Lấp đầy (%)";
            default -> name.replace('_',' ');
        };
    }
}
