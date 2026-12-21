package vn.utt.dkhp.repository;

import vn.utt.dkhp.model.Role;
import java.util.*;

public enum StaffCatalog {
    FACULTY("Khoa", "khoa", "khoa_id", "ma_khoa ten_khoa ngay_thanh_lap? dien_thoai? email? is_active=1", ""),
    DEPARTMENT("Bộ môn", "bo_mon", "bo_mon_id", "ma_bo_mon ten_bo_mon khoa_id is_active=1", ""),
    MAJOR("Ngành đào tạo", "nganh", "nganh_id", "ma_nganh ten_nganh khoa_id trinh_do=DAI_HOC|CAO_DANG tong_tin_chi_ctdt=150 is_active=1", ""),
    CURRICULUM("Chương trình đào tạo", "chuong_trinh_dao_tao", "nganh_id hoc_phan_id", "hoc_ky_goi_y loai_hp=BAT_BUOC|TU_CHON khoi_kien_thuc=DAI_CUONG|CO_SO_NGANH|CHUYEN_NGANH|TOT_NGHIEP", "", true, false),
    COURSE("Học phần", "hoc_phan", "hoc_phan_id", "ma_hp ten_hp so_tin_chi so_tiet_lt=0 so_tiet_th=0 ty_le_qua_trinh=0.40 bo_mon_id mo_ta? is_active=1", ""),
    PREREQUISITE("Điều kiện học phần", "hoc_phan_dieu_kien", "hoc_phan_id hoc_phan_dk_id", "loai_dieu_kien=TIEN_QUYET|HOC_TRUOC|SONG_HANH", "", true, true),
    TERM("Học kỳ", "hoc_ky", "hoc_ky_id", "ma_hoc_ky nam_hoc so_thu_tu ngay_bat_dau ngay_ket_thuc han_huy_dang_ky tin_chi_toi_thieu=10 tin_chi_toi_da=25", "trang_thai"),
    WINDOW("Đợt đăng ký", "dot_dang_ky", "dot_id", "hoc_ky_id ten_dot khoa_ap_dung? bat_dau ket_thuc", ""),
    ROOM("Phòng học", "phong_hoc", "phong_id", "ma_phong toa_nha tang=1 suc_chua loai_phong=LY_THUYET|THUC_HANH|HOI_TRUONG is_active=1", ""),
    TEACHER("Giảng viên", "giang_vien", "giang_vien_id", "ma_gv ho_dem ten gioi_tinh=Nam|Nữ hoc_vi=ThS|CN|TS|PGS.TS|GS.TS email dien_thoai? bo_mon_id quan_ly_id? ngay_vao_lam trang_thai=DANG_CONG_TAC|NGHI_HUU|THOI_VIEC", ""),
    HOMEROOM("Lớp hành chính", "lop_hanh_chinh", "lop_id", "ma_lop ten_lop nganh_id nam_nhap_hoc co_van_id? si_so_toi_da=60", ""),
    STUDENT("Sinh viên", "sinh_vien", "sinh_vien_id", "ma_sv ho_dem ten ngay_sinh gioi_tinh=Nam|Nữ email dien_thoai? lop_id trang_thai=DANG_HOC|BAO_LUU|THOI_HOC|DA_TOT_NGHIEP", ""),
    PROFILE("Hồ sơ sinh viên", "ho_so_sinh_vien", "sinh_vien_id", "so_cccd ngay_cap_cccd? noi_sinh? que_quan? dia_chi_thuong_tru? dan_toc=Kinh ton_giao=Không ho_ten_phu_huynh? dien_thoai_phu_huynh?", "", true, false),
    SECTION("Lớp học phần", "lop_hoc_phan", "lop_hp_id", "ma_lop_hp hoc_phan_id hoc_ky_id nhom=1 giang_vien_id? si_so_toi_da=60 si_so_toi_thieu=15 trang_thai=MO_DANG_KY|DA_KHOA_DK|DANG_HOC", "si_so_hien_tai diem_cong_bo_luc"),
    SCHEDULE("Lịch học", "lich_hoc", "lop_hp_id buoi_so", "thu tiet_bat_dau so_tiet phong_id tuan_bat_dau=1 tuan_ket_thuc=15", "", true, true),
    ACCOUNT("Tài khoản & phân quyền", "tai_khoan", "tai_khoan_id", "ten_dang_nhap vai_tro=SINH_VIEN|GIANG_VIEN|PHONG_DAO_TAO|QUAN_TRI ten_hien_thi? sinh_vien_id? giang_vien_id? trang_thai=HOAT_DONG|KHOA", "lan_dang_nhap_cuoi"),
    STUDENT_DIRECTORY("Tra cứu ID sinh viên", "", "", "", ""),
    TEACHER_DIRECTORY("Tra cứu ID giảng viên", "", "", "", ""),
    HOLDS("Khóa đăng ký", "student_holds", "hold_id", "", "sinh_vien_id loai_khoa ly_do bat_dau ket_thuc nguoi_tao_id thoi_gian_go nguoi_go_id"),
    PUBLISHED("Điểm đã công bố", "", "", "", ""),
    LECTURER_CLASSES("Lớp tôi phụ trách", "", "", "", ""),
    AUDIT("Nhật ký hệ thống", "", "", "", ""),
    REPORT("Thống kê lớp học phần", "", "", "", ""),
    GPA("Thống kê GPA", "", "", "", "");

    public final String title, table;
    public final List<String> keys, readOnly;
    public final List<Field> fields;
    public final boolean manualKey, canDelete;

    StaffCatalog(String title,String table,String keys,String fields,String readOnly) {
        this(title,table,keys,fields,readOnly,false,false);
    }
    StaffCatalog(String title,String table,String keys,String fields,String readOnly,boolean manualKey,boolean canDelete) {
        this.title=title; this.table=table; this.keys=words(keys); this.readOnly=words(readOnly);
        this.fields=words(fields).stream().map(Field::parse).toList();
        this.manualKey=manualKey; this.canDelete=canDelete;
    }
    private static List<String> words(String text) { return text.isBlank()?List.of():List.of(text.split(" ")); }
    public boolean editable() { return !fields.isEmpty(); }
    public boolean allows(Role role) {
        return switch(this) {
            case ACCOUNT,AUDIT,STUDENT_DIRECTORY,TEACHER_DIRECTORY -> role==Role.QUAN_TRI;
            case REPORT,GPA -> role==Role.QUAN_TRI||role==Role.PHONG_DAO_TAO;
            case LECTURER_CLASSES -> role==Role.GIANG_VIEN;
            default -> role==Role.PHONG_DAO_TAO;
        };
    }
    public List<String> columns() {
        List<String> list=new ArrayList<>(keys);
        fields.forEach(f->list.add(f.name())); list.addAll(readOnly); return list;
    }
    public List<Field> editFields(boolean creating) {
        List<Field> list=new ArrayList<>();
        if(creating&&manualKey) keys.forEach(k->list.add(new Field(k,false,"",List.of())));
        for(Field field:fields) {
            if(!creating&&this==SECTION&&List.of("hoc_phan_id","hoc_ky_id").contains(field.name())) continue;
            list.add(field);
        }
        return list;
    }
    @Override public String toString(){return title;}
    public record Field(String name,boolean nullable,String initial,List<String> choices) {
        static Field parse(String spec) {
            String[] parts=spec.split("=",2);
            String field=parts[0]; boolean nullable=field.endsWith("?");
            if(nullable) field=field.substring(0,field.length()-1);
            String def=parts.length==2?parts[1]:"";
            List<String> choices=def.contains("|")?List.of(def.split("\\|")):field.equals("is_active")?List.of("1","0"):List.of();
            return new Field(field,nullable,choices.isEmpty()?def:choices.get(0),choices);
        }
    }
}
