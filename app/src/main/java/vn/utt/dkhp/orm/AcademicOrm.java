package vn.utt.dkhp.orm;

import jakarta.persistence.*;
import org.hibernate.Session;
import org.hibernate.SessionFactory;
import org.hibernate.annotations.Immutable;
import org.hibernate.cfg.Configuration;
import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.Role;
import vn.utt.dkhp.model.UserSession;

import java.io.Serializable;
import java.math.BigDecimal;
import java.util.*;

/**
 * Hibernate/JPA: đọc thực thể và view hiện có, gọi procedure đã kiểm thử để ghi.
 * Không tạo/sửa bảng bằng Hibernate: migrations SQL là nguồn lược đồ duy nhất.
 * Mỗi request dùng một Session riêng; procedure tự quản lý transaction MySQL.
 */
public final class AcademicOrm implements AutoCloseable {

    private final SessionFactory factory;

    public AcademicOrm() {
        Configuration config = new Configuration();
        config.getProperties().put("hibernate.connection.datasource", Database.dataSource());
        config.setProperty("hibernate.hbm2ddl.auto", "none");
        config.setProperty("hibernate.show_sql", "false");
        for (Class<?> entity : List.of(Term.class, Course.class, Section.class, Registration.class,
                OpenSection.class, Timetable.class, Grade.class, Gpa.class)) {
            config.addAnnotatedClass(entity);
        }
        factory = config.buildSessionFactory();
    }

    private static int student(UserSession user) {
        if (user == null || user.role() != Role.SINH_VIEN || user.studentId() == null || user.studentId() <= 0)
            throw new SecurityException("Chức năng dành riêng cho sinh viên.");
        return user.studentId();
    }

    private static String semester(String value) {
        if (value == null || !value.matches("[0-9]{4}[123]"))
            throw new IllegalArgumentException("Mã học kỳ phải gồm năm và học kỳ, ví dụ 20262.");
        return value;
    }

    // Tra cứu và lựa chọn học kỳ.
    public List<Map<String,Object>> terms(UserSession user) {
        student(user);
        try (Session s = factory.openSession()) {
            return rows(s.createQuery("""
                    select t.code,t.year,t.number,t.status from Term t order by t.code desc
                    """, Object[].class).getResultList(), "ma_hoc_ky","nam_hoc","hoc_ky","trang_thai");
        }
    }

    // Danh mục mở đăng ký: phép tra cứu chung. SP vẫn kiểm tra CTĐT, tiên quyết, lịch, sĩ số.
    public List<Map<String,Object>> sections(UserSession user, String term, String keyword) {
        student(user);
        try (Session s = factory.openSession()) {
            return rows(s.createQuery("""
                    select v.id,v.code,v.courseCode,v.course,v.credits,v.free,v.teacher,v.schedule
                    from OpenSection v
                    where v.term=:term and v.status='MO_DANG_KY'
                    and (v.courseCode like :q or v.course like :q)
                    order by v.courseCode,v.code
                    """, Object[].class)
                    .setParameter("term", semester(term))
                    .setParameter("q", "%" + (keyword == null ? "" : keyword.strip()) + "%")
                    .getResultList(), "lop_hp_id","ma_lop_hp","ma_hp","ten_hp","so_tin_chi","con_trong","giang_vien","lich_hoc");
        }
    }

    // Lịch sử đăng ký/hủy; ORM ManyToOne nối lượt đăng ký với lớp, học kỳ và học phần.
    public List<Map<String,Object>> history(UserSession user, String term) {
        int id = student(user);
        try (Session s = factory.openSession()) {
            return rows(s.createQuery("""
                    select r.id, r.section.code, r.section.course.code, r.section.course.title,
                           r.section.course.credits, r.status, r.reason
                    from Registration r where r.studentId=:id and r.section.term.code=:term
                    order by r.section.course.code, r.id
                    """, Object[].class).setParameter("id",id).setParameter("term",semester(term))
                    .getResultList(), "dang_ky_id","ma_lop_hp","ma_hp","ten_hp","so_tin_chi","trang_thai","ly_do_huy");
        }
    }

    public List<Map<String,Object>> timetable(UserSession user, String term) {
        int id = student(user);
        try (Session s = factory.openSession()) {
            return rows(s.createQuery("""
                    select t.dayName,t.startPeriod,t.endPeriod,t.startWeek,t.endWeek,t.course,t.section,t.room,t.teacher
                    from Timetable t where t.studentId=:id and t.term=:term
                    order by t.day,t.startPeriod,t.section
                    """, Object[].class).setParameter("id",id).setParameter("term",semester(term))
                    .getResultList(),"thu","tiet_bat_dau","tiet_ket_thuc","tuan_bat_dau","tuan_ket_thuc","ten_hp","ma_lop_hp","ma_phong","giang_vien");
        }
    }

    // View v_bang_diem giữ nguyên quy tắc chỉ công bố điểm khi đủ điều kiện.
    public List<Map<String,Object>> grades(UserSession user, String term) {
        int id = student(user);
        try (Session s = factory.openSession()) {
            return rows(s.createQuery("""
                    select g.courseCode,g.course,g.section,g.credits,g.process,g.exam,g.total,g.letter,g.scale4,g.outcome
                    from Grade g where g.studentId=:id and g.term=:term order by g.courseCode,g.section
                    """, Object[].class).setParameter("id",id).setParameter("term",semester(term))
                    .getResultList(),"ma_hp","ten_hp","ma_lop_hp","so_tin_chi","diem_qua_trinh","diem_thi","diem_tong_ket","diem_chu","diem_he_4","ket_qua");
        }
    }

    public List<Map<String,Object>> gpa(UserSession user) {
        int id = student(user);
        try (Session s = factory.openSession()) {
            return rows(s.createQuery("""
                    select g.value,g.earned,g.studied,g.classification from Gpa g where g.studentId=:id
                    """, Object[].class).setParameter("id",id).getResultList(),
                    "gpa_he_4","tc_tich_luy","tc_da_hoc","xep_loai");
        }
    }

    public ProcedureResult register(UserSession user, int sectionId, UUID requestId) {
        int id = student(user);
        if (sectionId <= 0 || requestId == null) throw new IllegalArgumentException("Thiếu lớp hoặc mã yêu cầu.");
        // Không bao transaction ngoài: SP tự START TRANSACTION/COMMIT hoặc ROLLBACK.
        try (Session s = factory.openSession()) {
            StoredProcedureQuery p = s.createStoredProcedureQuery("sp_register_course")
                    .registerStoredProcedureParameter(1,Integer.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(2,Integer.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(3,String.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(4,Integer.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(5,Long.class,ParameterMode.OUT)
                    .registerStoredProcedureParameter(6,String.class,ParameterMode.OUT)
                    .registerStoredProcedureParameter(7,String.class,ParameterMode.OUT)
                    .setParameter(1,id).setParameter(2,sectionId)
                    .setParameter(3,requestId.toString()).setParameter(4,user.accountId());
            p.execute();
            Number registration = (Number)p.getOutputParameterValue(5);
            String code = (String)p.getOutputParameterValue(6);
            if (code == null) throw new IllegalStateException("Procedure không trả mã kết quả.");
            return new ProcedureResult(registration == null ? null : registration.longValue(),code,(String)p.getOutputParameterValue(7));
        }
    }

    public ProcedureResult drop(UserSession user, long registrationId, String reason) {
        int id = student(user);
        if (registrationId <= 0 || reason == null || reason.isBlank() || reason.length() > 255)
            throw new IllegalArgumentException("Mã đăng ký hoặc lý do hủy không hợp lệ.");
        try (Session s = factory.openSession()) {
            Registration row = s.find(Registration.class,registrationId);
            if (row == null || row.studentId != id) throw new SecurityException("Không được hủy đăng ký của người khác.");
        }
        // Stored procedure kiểm tra lại chủ sở hữu và điều kiện trong transaction riêng.
        try (Session s = factory.openSession()) {
            StoredProcedureQuery p = s.createStoredProcedureQuery("sp_drop_course")
                    .registerStoredProcedureParameter(1,Long.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(2,String.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(3,Integer.class,ParameterMode.IN)
                    .registerStoredProcedureParameter(4,String.class,ParameterMode.OUT)
                    .registerStoredProcedureParameter(5,String.class,ParameterMode.OUT)
                    .setParameter(1,registrationId).setParameter(2,reason).setParameter(3,user.accountId());
            p.execute();
            String code = (String)p.getOutputParameterValue(4);
            if (code == null) throw new IllegalStateException("Procedure không trả mã kết quả.");
            return new ProcedureResult(registrationId,code,(String)p.getOutputParameterValue(5));
        }
    }

    private static List<Map<String,Object>> rows(List<Object[]> values,String... names) {
        return values.stream().map(v -> {
            Map<String,Object> row = new LinkedHashMap<>();
            for (int i=0;i<names.length;i++) row.put(names[i],v[i]);
            return row;
        }).toList();
    }

    @Override public void close() { factory.close(); }

    @Entity(name="Term") @Table(name="hoc_ky") @Immutable
    public static class Term {
        @Id @Column(name="hoc_ky_id") Integer id;
        @Column(name="ma_hoc_ky") String code;
        @Column(name="nam_hoc") String year;
        @Column(name="so_thu_tu") Integer number;
        @Column(name="trang_thai") String status;
    }
    @Entity(name="Course") @Table(name="hoc_phan") @Immutable
    public static class Course {
        @Id @Column(name="hoc_phan_id") Integer id;
        @Column(name="ma_hp") String code;
        @Column(name="ten_hp") String title;
        @Column(name="so_tin_chi") Integer credits;
    }
    @Entity(name="Section") @Table(name="lop_hoc_phan") @Immutable
    public static class Section {
        @Id @Column(name="lop_hp_id") Integer id;
        @Column(name="ma_lop_hp") String code;
        @ManyToOne(fetch=FetchType.LAZY) @JoinColumn(name="hoc_phan_id") Course course;
        @ManyToOne(fetch=FetchType.LAZY) @JoinColumn(name="hoc_ky_id") Term term;
    }
    @Entity(name="Registration") @Table(name="dang_ky") @Immutable
    public static class Registration {
        @Id @Column(name="dang_ky_id") Long id;
        @Column(name="sinh_vien_id") int studentId;
        @ManyToOne(fetch=FetchType.LAZY) @JoinColumn(name="lop_hp_id") Section section;
        @Column(name="trang_thai") String status;
        @Column(name="ly_do_huy") String reason;
    }
    @Entity(name="OpenSection") @Table(name="v_lop_hoc_phan_mo") @Immutable
    public static class OpenSection {
        @Id @Column(name="lop_hp_id") Integer id;
        @Column(name="ma_lop_hp") String code;
        @Column(name="ma_hoc_ky") String term;
        @Column(name="ma_hp") String courseCode;
        @Column(name="ten_hp") String course;
        @Column(name="so_tin_chi") Integer credits;
        @Column(name="con_trong") Long free;
        @Column(name="giang_vien") String teacher;
        @Column(name="lich_hoc") String schedule;
        @Column(name="trang_thai") String status;
    }
    // uq_dk_sv_lhp + uq_lich_lop_thu_tiet đảm bảo định danh của mỗi dòng view.
    public static class TimetableKey implements Serializable {
        public Integer studentId;
        public String section;
        public Integer day;
        public Integer startPeriod;
        public TimetableKey() {}
        @Override public boolean equals(Object o) {
            return o instanceof TimetableKey k && Objects.equals(studentId,k.studentId) &&
                    Objects.equals(section,k.section) && Objects.equals(day,k.day) && Objects.equals(startPeriod,k.startPeriod);
        }
        @Override public int hashCode() { return Objects.hash(studentId,section,day,startPeriod); }
    }
    @Entity(name="Timetable") @Table(name="v_thoi_khoa_bieu") @IdClass(TimetableKey.class) @Immutable
    public static class Timetable {
        @Id @Column(name="sinh_vien_id") Integer studentId;
        @Id @Column(name="ma_lop_hp") String section;
        @Id @Column(name="thu") Integer day;
        @Id @Column(name="tiet_bat_dau") Integer startPeriod;
        @Column(name="ma_hoc_ky") String term;
        @Column(name="ten_thu") String dayName;
        @Column(name="tiet_ket_thuc") Integer endPeriod;
        @Column(name="tuan_bat_dau") Integer startWeek;
        @Column(name="tuan_ket_thuc") Integer endWeek;
        @Column(name="ten_hp") String course;
        @Column(name="ma_phong") String room;
        @Column(name="giang_vien") String teacher;
    }
    public static class GradeKey implements Serializable {
        public Integer studentId;
        public String section;
        public GradeKey() {}
        @Override public boolean equals(Object o) {
            return o instanceof GradeKey k && Objects.equals(studentId,k.studentId) && Objects.equals(section,k.section);
        }
        @Override public int hashCode() { return Objects.hash(studentId,section); }
    }
    @Entity(name="Grade") @Table(name="v_bang_diem") @IdClass(GradeKey.class) @Immutable
    public static class Grade {
        @Id @Column(name="sinh_vien_id") Integer studentId;
        @Id @Column(name="ma_lop_hp") String section;
        @Column(name="ma_hoc_ky") String term;
        @Column(name="ma_hp") String courseCode;
        @Column(name="ten_hp") String course;
        @Column(name="so_tin_chi") Integer credits;
        @Column(name="diem_qua_trinh") BigDecimal process;
        @Column(name="diem_thi") BigDecimal exam;
        @Column(name="diem_tong_ket") BigDecimal total;
        @Column(name="diem_chu") String letter;
        @Column(name="diem_he_4") BigDecimal scale4;
        @Column(name="ket_qua") String outcome;
    }
    @Entity(name="Gpa") @Table(name="v_gpa_sinh_vien") @Immutable
    public static class Gpa {
        @Id @Column(name="sinh_vien_id") Integer studentId;
        @Column(name="gpa_he_4") BigDecimal value;
        @Column(name="tc_tich_luy") Long earned;
        @Column(name="tc_da_hoc") Long studied;
        @Column(name="xep_loai") String classification;
    }
}
