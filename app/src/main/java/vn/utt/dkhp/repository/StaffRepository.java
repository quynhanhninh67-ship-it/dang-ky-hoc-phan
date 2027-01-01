package vn.utt.dkhp.repository;

import at.favre.lib.crypto.bcrypt.BCrypt;
import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.*;
import java.math.BigDecimal;
import java.sql.*;
import java.util.*;
import java.util.stream.Collectors;

/** Operations for authenticated staff. SQL identifiers come exclusively from StaffCatalog. */
public final class StaffRepository {
    private final UserSession user;
    public StaffRepository(UserSession user) { this.user=Objects.requireNonNull(user); }
    public record GridData(List<String> columns,List<Object[]> rows) {}
    public record Result(String code,String message) {
        public boolean ok(){return "THANH_CONG".equals(code)||"DA_XU_LY".equals(code);}
    }
    private void permission(boolean allowed) { if(!allowed) throw new SecurityException("Bạn không có quyền thực hiện chức năng này."); }
    private void verify(Connection c) throws SQLException {
        permission(user.role()!=Role.SINH_VIEN);
        try(PreparedStatement p=c.prepareStatement("SELECT vai_tro,giang_vien_id FROM tai_khoan WHERE tai_khoan_id=? AND trang_thai='HOAT_DONG'")){
            p.setInt(1,user.accountId());
            try(ResultSet r=p.executeQuery()){
                permission(r.next()&&user.role().name().equals(r.getString(1))&&
                    (user.role()!=Role.GIANG_VIEN||(user.lecturerId()!=null&&user.lecturerId().equals(r.getObject(2,Integer.class)))));
            }
        }
        execute(c,"SET @ctx_tai_khoan_id=?",user.accountId());
    }
    private static void bind(PreparedStatement p,Object... args)throws SQLException{
        for(int i=0;i<args.length;i++) p.setObject(i+1,args[i]);
    }
    private static int execute(Connection c,String sql,Object... args)throws SQLException {
        try(PreparedStatement p=c.prepareStatement(sql)){bind(p,args);return p.executeUpdate();}
    }
    private static GridData query(Connection c,String sql,Object... args)throws SQLException {
        try(PreparedStatement p=c.prepareStatement(sql)){bind(p,args);try(ResultSet r=p.executeQuery()){
            List<String> columns=new ArrayList<>(); List<Object[]> rows=new ArrayList<>();
            for(int i=1;i<=r.getMetaData().getColumnCount();i++)columns.add(r.getMetaData().getColumnLabel(i));
while (r.next()) {
    Object[] row = new Object[columns.size()];

    for (int i = 0; i < row.length; i++) {
        Object value = r.getObject(i + 1);

        if (value instanceof java.time.temporal.TemporalAccessor
                || value instanceof java.util.Date) {
            row[i] = value.toString();
        } else {
            row[i] = value;
        }
    }

    rows.add(row);
}            return new GridData(columns,rows);
        }}
    }
    private static Object scalar(Connection c,String sql,Object... params)throws SQLException{
        GridData data=query(c,sql,params);return data.rows().isEmpty()?null:data.rows().get(0)[0];
    }
    private static String rosterSql(){
        return "SELECT d.dang_ky_id,l.ma_lop_hp,s.ma_sv,CONCAT(s.ho_dem,' ',s.ten) AS ho_ten,"+
            "k.diem_qua_trinh,k.diem_thi,k.lan_thi,k.ghi_chu,l.diem_cong_bo_luc "+
            "FROM dang_ky d JOIN lop_hoc_phan l ON l.lop_hp_id=d.lop_hp_id "+
            "JOIN sinh_vien s ON s.sinh_vien_id=d.sinh_vien_id LEFT JOIN ket_qua_hoc_tap k ON k.dang_ky_id=d.dang_ky_id "+
            "WHERE d.trang_thai='DA_DANG_KY' ";
    }
    public GridData load(StaffCatalog page)throws SQLException {
        permission(page.allows(user.role()));
        try(Connection c=Database.getConnection()){
            verify(c);
            return switch(page){
                case LECTURER_CLASSES -> query(c,"SELECT l.lop_hp_id,l.ma_lop_hp,hp.ten_hp,hk.ma_hoc_ky,l.si_so_hien_tai,l.trang_thai,l.diem_cong_bo_luc FROM lop_hoc_phan l JOIN hoc_phan hp ON hp.hoc_phan_id=l.hoc_phan_id JOIN hoc_ky hk ON hk.hoc_ky_id=l.hoc_ky_id WHERE l.giang_vien_id=? ORDER BY hk.ma_hoc_ky DESC,l.ma_lop_hp",user.lecturerId());
                case PUBLISHED -> query(c,rosterSql()+"AND l.diem_cong_bo_luc IS NOT NULL AND k.dang_ky_id IS NOT NULL ORDER BY l.ma_lop_hp,s.ma_sv");
                case STUDENT_DIRECTORY -> query(c,"SELECT sinh_vien_id,ma_sv,CONCAT(ho_dem,' ',ten) AS ho_ten,trang_thai FROM sinh_vien ORDER BY ma_sv");
                case TEACHER_DIRECTORY -> query(c,"SELECT giang_vien_id,ma_gv,CONCAT(ho_dem,' ',ten) AS ho_ten,trang_thai FROM giang_vien ORDER BY ma_gv");
                case AUDIT -> query(c,"SELECT audit_id,thoi_gian,tai_khoan_id,hanh_dong,bang_tac_dong,khoa_ban_ghi,ly_do,du_lieu_cu,du_lieu_moi FROM audit_logs ORDER BY audit_id DESC LIMIT 1000");
                case REPORT -> query(c,"SELECT hk.ma_hoc_ky,l.ma_lop_hp,hp.ten_hp,l.si_so_hien_tai,l.si_so_toi_da,ROUND(100.0*l.si_so_hien_tai/l.si_so_toi_da,1) AS ty_le_lap_day,l.trang_thai,l.diem_cong_bo_luc FROM lop_hoc_phan l JOIN hoc_ky hk ON hk.hoc_ky_id=l.hoc_ky_id JOIN hoc_phan hp ON hp.hoc_phan_id=l.hoc_phan_id ORDER BY hk.ma_hoc_ky DESC,l.ma_lop_hp");
                case GPA -> query(c,"SELECT * FROM v_gpa_sinh_vien");
                default -> query(c,"SELECT "+String.join(",",page.columns())+" FROM "+page.table+" ORDER BY "+String.join(",",page.keys));
            };
        }
    }
    public GridData roster(long section)throws SQLException{
        permission(user.role()==Role.GIANG_VIEN);
        try(Connection c=Database.getConnection()){
            verify(c);
            return query(c,rosterSql()+"AND l.lop_hp_id=? AND l.giang_vien_id=? ORDER BY s.ma_sv",section,user.lecturerId());
        }
    }
    private static Map<String,Object> values(StaffCatalog page,boolean creating,Map<String,String> input){
        Map<String,Object> result=new LinkedHashMap<>();
        for(StaffCatalog.Field f:page.editFields(creating)){
            String v=input.getOrDefault(f.name(),"").trim();
            if(v.isEmpty()&&!f.nullable()) throw new IllegalArgumentException("Cần nhập "+f.name());
            if(!f.choices().isEmpty()&&!f.choices().contains(v))throw new IllegalArgumentException("Giá trị không hợp lệ: "+f.name());
            Object value=v.isEmpty()?null:v;
            if(f.name().equals("is_active"))value=Integer.parseInt(v);
            result.put(f.name(),value);
        }
        return result;
    }
    private static String where(StaffCatalog page){return page.keys.stream().map(k->k+"=?").collect(Collectors.joining(" AND "));}
    private static String placeholders(int n){return String.join(",",Collections.nCopies(n,"?"));}
    private static long id(Object v){return Long.parseLong(String.valueOf(v));}
    private void checkClass(Connection c,Object section,boolean scheduling)throws SQLException{
        GridData data=query(c,"SELECT l.trang_thai,l.diem_cong_bo_luc,l.si_so_hien_tai,h.trang_thai FROM lop_hoc_phan l JOIN hoc_ky h ON h.hoc_ky_id=l.hoc_ky_id WHERE l.lop_hp_id=? FOR UPDATE",section);
        if(data.rows().isEmpty())throw new IllegalArgumentException("Không tìm thấy lớp học phần.");
        Object[] row=data.rows().get(0);
        if(row[1]!=null||"DA_CHOT".equals(row[3])||List.of("KET_THUC","HUY").contains(String.valueOf(row[0])))throw new IllegalStateException("Không thể chỉnh sửa lớp đã kết thúc, hủy, công bố điểm hoặc chốt kỳ.");
        if(scheduling&&id(row[2])>0)throw new IllegalStateException("Lớp đã có sinh viên đăng ký; không sửa lịch trực tiếp để tránh trùng lịch của sinh viên.");
    }
    private void checkTerm(Connection c,Object term)throws SQLException {
        Object state=scalar(c,"SELECT trang_thai FROM hoc_ky WHERE hoc_ky_id=? FOR UPDATE",term);
        if(!"CHUAN_BI".equals(state))throw new IllegalStateException("Chỉ chỉnh sửa thông tin kỳ ở trạng thái CHUAN_BI.");
    }
    public void save(StaffCatalog page,Object[] key,Map<String,String> input,char[] password)throws SQLException {
        permission(page.allows(user.role())&&page.editable());
        boolean creating=key==null;
        Map<String,Object> vals=values(page,creating,input);
        if(!creating&&key.length!=page.keys.size())throw new IllegalArgumentException("Khóa bản ghi không hợp lệ.");
        if(page==StaffCatalog.ACCOUNT){
            if(!creating&&id(key[0])==user.accountId())throw new IllegalStateException("Không sửa hoặc khóa chính tài khoản đang đăng nhập.");
            if(creating||password!=null&&password.length>0){
                if(password==null||password.length<8||java.nio.charset.StandardCharsets.UTF_8.encode(java.nio.CharBuffer.wrap(password)).remaining()>72)throw new IllegalArgumentException("Mật khẩu mới cần ít nhất 8 ký tự và tối đa 72 byte UTF-8.");
                vals.put("mat_khau_hash",BCrypt.withDefaults().hashToString(12,password));
            }
        }
        try(Connection c=Database.getConnection()){
            verify(c);c.setAutoCommit(false);
            try{
                if(page==StaffCatalog.SECTION){
                    if(creating){Object state=scalar(c,"SELECT trang_thai FROM hoc_ky WHERE hoc_ky_id=? FOR UPDATE",vals.get("hoc_ky_id"));if(!List.of("CHUAN_BI","MO_DANG_KY").contains(String.valueOf(state)))throw new IllegalStateException("Chỉ mở lớp cho học kỳ chuẩn bị hoặc đang đăng ký.");}
                    else checkClass(c,key[0],false);
                }
                if(page==StaffCatalog.TERM&&!creating)checkTerm(c,key[0]);
                if(page==StaffCatalog.SCHEDULE)checkClass(c,creating?vals.get("lop_hp_id"):key[0],true);
                if(page==StaffCatalog.WINDOW){
                    if(!creating){Object old=scalar(c,"SELECT hoc_ky_id FROM dot_dang_ky WHERE dot_id=?",key[0]);checkTerm(c,old);}
                    checkTerm(c,vals.get("hoc_ky_id"));
                }
                List<Object> params=new ArrayList<>(vals.values());String sql;
                if(creating)sql="INSERT INTO "+page.table+" ("+String.join(",",vals.keySet())+") VALUES ("+placeholders(vals.size())+")";
                else {sql="UPDATE "+page.table+" SET "+vals.keySet().stream().map(k->k+"=?").collect(Collectors.joining(","))+" WHERE "+where(page);params.addAll(Arrays.asList(key));}
                execute(c,sql,params.toArray());c.commit();
            }catch(SQLException|RuntimeException e){c.rollback();throw e;}
        }
    }
    public void remove(StaffCatalog page,Object[] key)throws SQLException {
        permission(page.allows(user.role())&&page.canDelete&&key.length==page.keys.size());
        try(Connection c=Database.getConnection()){
            verify(c);c.setAutoCommit(false);
            try{if(page==StaffCatalog.SCHEDULE)checkClass(c,key[0],true);execute(c,"DELETE FROM "+page.table+" WHERE "+where(page),key);c.commit();}
            catch(SQLException|RuntimeException e){c.rollback();throw e;}
        }
    }
    public void addHold(long student,String type,String reason,String until)throws SQLException{
        permission(user.role()==Role.PHONG_DAO_TAO);
        if(reason.isBlank()||!List.of("HOC_PHI","HOC_VU","KY_LUAT","HANH_CHINH").contains(type))throw new IllegalArgumentException("Cần loại khóa và lý do.");
        try(Connection c=Database.getConnection()){verify(c);execute(c,"INSERT INTO student_holds(sinh_vien_id,loai_khoa,ly_do,ket_thuc,nguoi_tao_id) VALUES (?,?,?,?,?)",student,type,reason,until.isBlank()?null:until,user.accountId());}
    }
    public void liftHold(long hold)throws SQLException {
        permission(user.role()==Role.PHONG_DAO_TAO);
        try(Connection c=Database.getConnection()){verify(c);if(execute(c,"UPDATE student_holds SET thoi_gian_go=NOW(),nguoi_go_id=? WHERE hold_id=? AND thoi_gian_go IS NULL",user.accountId(),hold)==0)throw new IllegalStateException("Lệnh khóa không tồn tại hoặc đã được gỡ.");}
    }
    private static void grade(BigDecimal x,boolean nullable){
        if(x==null&&nullable)return;
        if(x==null||x.compareTo(BigDecimal.ZERO)<0||x.compareTo(BigDecimal.TEN)>0||x.scale()>2)throw new IllegalArgumentException("Điểm phải từ 0 đến 10, tối đa 2 chữ số thập phân.");
    }
    public void enterGrade(long registration,BigDecimal qt,BigDecimal thi,int attempt,String note)throws SQLException {
        permission(user.role()==Role.GIANG_VIEN);grade(qt,true);grade(thi,true);
        if(attempt!=1&&attempt!=2)throw new IllegalArgumentException("Lần thi phải là 1 hoặc 2.");
        try(Connection c=Database.getConnection()){
            verify(c);c.setAutoCommit(false);
            try{
                Object section=scalar(c,"SELECT lop_hp_id FROM dang_ky WHERE dang_ky_id=? AND trang_thai='DA_DANG_KY'",registration);
                if(section==null)throw new IllegalStateException("Lượt đăng ký không còn hiệu lực.");
                Object owner=scalar(c,"SELECT l.giang_vien_id FROM lop_hoc_phan l JOIN hoc_ky h ON h.hoc_ky_id=l.hoc_ky_id WHERE l.lop_hp_id=? AND l.diem_cong_bo_luc IS NULL AND h.trang_thai<>'DA_CHOT' AND l.trang_thai NOT IN ('KET_THUC','HUY') FOR UPDATE",section);
                permission(owner!=null&&id(owner)==user.lecturerId());
                execute(c,"INSERT INTO ket_qua_hoc_tap(dang_ky_id,diem_qua_trinh,diem_thi,lan_thi,ghi_chu) VALUES (?,?,?,?,?) ON DUPLICATE KEY UPDATE diem_qua_trinh=?,diem_thi=?,lan_thi=?,ghi_chu=?",registration,qt,thi,attempt,note,qt,thi,attempt,note);c.commit();
            }catch(SQLException|RuntimeException e){c.rollback();throw e;}
        }
    }
    private Result routine(String name,Object... inputs)throws SQLException{
        try(Connection c=Database.getConnection()){
            verify(c);int n=inputs.length;
            try(CallableStatement p=c.prepareCall("{CALL "+name+"("+placeholders(n+2)+")}")){
                bind(p,inputs);p.registerOutParameter(n+1,Types.VARCHAR);p.registerOutParameter(n+2,Types.VARCHAR);
                boolean results=p.execute();
                while(results||p.getUpdateCount()!=-1){if(results){try(ResultSet ignored=p.getResultSet()){}}results=p.getMoreResults();}
                return new Result(p.getString(n+1),p.getString(n+2));
            }
        }
    }
    public Result publish(long section)throws SQLException{
        permission(user.role()==Role.GIANG_VIEN);return routine("sp_publish_grades",section,user.accountId());
    }
    public Result adjust(long registration,BigDecimal qt,BigDecimal thi,String reason)throws SQLException{
        permission(user.role()==Role.PHONG_DAO_TAO);grade(qt,false);grade(thi,false);
        if(reason.trim().length()<5)throw new IllegalArgumentException("Lý do điều chỉnh cần ít nhất 5 ký tự.");
        return routine("sp_adjust_grade",registration,qt,thi,reason,user.accountId());
    }
    public Result closeTerm(long term)throws SQLException{
        permission(user.role()==Role.PHONG_DAO_TAO);return routine("sp_close_term",term,user.accountId());
    }
    public Result phase(long term,String phase)throws SQLException{
        permission(user.role()==Role.PHONG_DAO_TAO);
        if(!List.of("MO_DANG_KY","DANG_HOC").contains(phase))throw new IllegalArgumentException("Trạng thái không hợp lệ.");
        return routine("sp_set_term_phase",term,phase,user.accountId());
    }
}
