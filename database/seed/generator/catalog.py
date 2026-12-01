# -*- coding: utf-8 -*-
"""Danh mục dữ liệu tiếng Việt cố định dùng chung cho mọi bộ seed."""

KHOA = [  # ma, ten, ngay_thanh_lap, dien_thoai, email
    ("KHCB", "Khoa Khoa học cơ bản", "2002-09-01", "02437650001", "khcb@dkhp.edu.vn"),
    ("CNTT", "Khoa Công nghệ thông tin", "2005-09-01", "02437650002", "cntt@dkhp.edu.vn"),
    ("KT", "Khoa Kinh tế", "2004-09-01", "02437650003", "kinhte@dkhp.edu.vn"),
    ("NN", "Khoa Ngoại ngữ", "2006-09-01", "02437650004", "ngoaingu@dkhp.edu.vn"),
    ("DDT", "Khoa Điện – Điện tử", "2003-09-01", "02437650005", "dien@dkhp.edu.vn"),
]

BO_MON = [  # ma, ten, khoa, he_so_so_giang_vien
    ("TOAN", "Bộ môn Toán", "KHCB", 1.3),
    ("LLCT", "Bộ môn Lý luận chính trị", "KHCB", 1.5),
    ("GDTC", "Bộ môn Giáo dục thể chất", "KHCB", 1.0),
    ("KHMT", "Bộ môn Khoa học máy tính", "CNTT", 1.2),
    ("CNPM", "Bộ môn Công nghệ phần mềm", "CNTT", 1.0),
    ("HTTT", "Bộ môn Hệ thống thông tin", "CNTT", 1.0),
    ("QTKD", "Bộ môn Quản trị kinh doanh", "KT", 1.0),
    ("KTTC", "Bộ môn Kế toán – Tài chính", "KT", 1.0),
    ("TA", "Bộ môn Tiếng Anh", "NN", 1.6),
    ("TT", "Bộ môn Tiếng Trung", "NN", 1.0),
    ("KTD", "Bộ môn Kỹ thuật điện", "DDT", 1.0),
    ("DTVT", "Bộ môn Điện tử – Viễn thông", "DDT", 1.0),
]

NGANH = [  # code_ngan, ma_nganh, ten, khoa, nhom, prefix_tot_nghiep, bo_mon_chinh
    ("CNTT", "7480201", "Công nghệ thông tin", "CNTT", "KYTHUAT", "IT", "KHMT"),
    ("KTPM", "7480103", "Kỹ thuật phần mềm", "CNTT", "KYTHUAT", "SE", "CNPM"),
    ("QTKD", "7340101", "Quản trị kinh doanh", "KT", "KINHTE", "QT", "QTKD"),
    ("KT", "7340301", "Kế toán", "KT", "KINHTE", "KT", "KTTC"),
    ("NNA", "7220201", "Ngôn ngữ Anh", "NN", "NGOAINGU", "EL", "TA"),
    ("NNTQ", "7220204", "Ngôn ngữ Trung Quốc", "NN", "NGOAINGU", "CN", "TT"),
    ("KTD", "7520201", "Kỹ thuật điện", "DDT", "KYTHUAT", "EP", "KTD"),
    ("DTVT", "7520207", "Kỹ thuật điện tử – viễn thông", "DDT", "KYTHUAT", "ET", "DTVT"),
]


def C(code, name, tc, hk, bm, lab=False, pre=(), elective=False, w=None, for_=None):
    return dict(code=code, name=name, tc=tc, hk=hk, bm=bm, lab=lab, pre=list(pre),
                elective=elective, w=w, for_=for_)


TQ, HT, SH = "TIEN_QUYET", "HOC_TRUOC", "SONG_HANH"
ALL = ["CNTT", "KTPM", "QTKD", "KT", "NNA", "NNTQ", "KTD", "DTVT"]
KYTHUAT = ["CNTT", "KTPM", "KTD", "DTVT"]
KINHTE = ["QTKD", "KT"]

# Khối đại cương: for_ = danh sách ngành học học phần đó
DAI_CUONG = [
    C("ML1001", "Triết học Mác – Lênin", 3, 1, "LLCT", w=0.3, for_=ALL),
    C("ML1002", "Kinh tế chính trị Mác – Lênin", 2, 2, "LLCT", w=0.3, pre=[("ML1001", HT)], for_=ALL),
    C("ML1003", "Chủ nghĩa xã hội khoa học", 2, 3, "LLCT", w=0.3, pre=[("ML1002", HT)], for_=ALL),
    C("ML1004", "Tư tưởng Hồ Chí Minh", 2, 4, "LLCT", w=0.3, for_=ALL),
    C("ML1005", "Lịch sử Đảng Cộng sản Việt Nam", 2, 5, "LLCT", w=0.3, for_=ALL),
    C("PL1001", "Pháp luật đại cương", 2, 1, "LLCT", w=0.3, for_=ALL),
    C("PE1001", "Giáo dục thể chất 1", 1, 1, "GDTC", lab=True, w=0.5, for_=ALL),
    C("PE1002", "Giáo dục thể chất 2", 1, 2, "GDTC", lab=True, w=0.5, pre=[("PE1001", HT)], for_=ALL),
    C("MA1001", "Giải tích 1", 3, 1, "TOAN", for_=KYTHUAT),
    C("MA1002", "Đại số tuyến tính", 3, 1, "TOAN", for_=KYTHUAT),
    C("MA1003", "Xác suất thống kê", 3, 2, "TOAN", for_=KYTHUAT + KINHTE),
    C("MA1004", "Toán rời rạc", 3, 2, "TOAN", for_=["CNTT", "KTPM"]),
    C("MA1005", "Toán cao cấp cho kinh tế", 3, 1, "TOAN", for_=KINHTE),
    C("IT1000", "Tin học đại cương", 3, 1, "HTTT", lab=True, for_=KINHTE + ["NNA", "NNTQ"]),
    C("EN1001", "Tiếng Anh 1", 3, 1, "TA", for_=[n for n in ALL if n != "NNA"]),
    C("EN1002", "Tiếng Anh 2", 3, 2, "TA", pre=[("EN1001", TQ)], for_=[n for n in ALL if n != "NNA"]),
    C("EN1003", "Tiếng Anh 3", 3, 3, "TA", pre=[("EN1002", TQ)], for_=[n for n in ALL if n != "NNA"]),
    C("CN1001", "Tiếng Trung cơ bản 1", 3, 3, "TT", for_=["NNA"]),
    C("CN1002", "Tiếng Trung cơ bản 2", 3, 4, "TT", pre=[("CN1001", TQ)], for_=["NNA"]),
]

# Khối cơ sở ngành theo khoa (dùng chung cho các ngành của khoa)
CO_SO = {
    "CNTT": [
        C("IT1001", "Nhập môn lập trình", 3, 1, "KHMT", lab=True),
        C("IT1002", "Kỹ thuật lập trình", 3, 2, "KHMT", lab=True, pre=[("IT1001", TQ)]),
        C("IT2003", "Kiến trúc máy tính", 3, 2, "KHMT"),
        C("IT2001", "Cấu trúc dữ liệu và giải thuật", 3, 3, "KHMT", lab=True, pre=[("IT1002", TQ)]),
        C("IT2002", "Lập trình hướng đối tượng", 3, 3, "CNPM", lab=True, pre=[("IT1002", HT)]),
        C("IT2004", "Cơ sở dữ liệu", 3, 3, "HTTT", lab=True),
        C("IT2005", "Hệ điều hành", 3, 4, "KHMT", pre=[("IT2003", HT)]),
        C("IT2006", "Mạng máy tính", 3, 4, "KHMT"),
        C("IT2007", "Phân tích và thiết kế hệ thống", 3, 4, "HTTT", pre=[("IT2004", TQ)]),
        C("IT2008", "Lập trình web", 3, 4, "CNPM", lab=True, pre=[("IT2002", HT), ("IT2004", SH)]),
        C("IT2009", "Trí tuệ nhân tạo", 3, 5, "KHMT", pre=[("IT2001", TQ)]),
        C("IT2010", "Công nghệ phần mềm", 3, 5, "CNPM", pre=[("IT2002", TQ)]),
    ],
    "KT": [
        C("BA1001", "Kinh tế vi mô", 3, 1, "QTKD"),
        C("BA1002", "Kinh tế vĩ mô", 3, 2, "QTKD", pre=[("BA1001", HT)]),
        C("BA2001", "Nguyên lý kế toán", 3, 2, "KTTC"),
        C("BA2002", "Quản trị học", 3, 2, "QTKD"),
        C("BA2003", "Marketing căn bản", 3, 3, "QTKD"),
        C("BA2004", "Tài chính – tiền tệ", 3, 3, "KTTC", pre=[("BA1002", HT)]),
        C("BA2005", "Luật kinh tế", 3, 3, "QTKD"),
        C("BA2006", "Thống kê kinh doanh", 3, 4, "KTTC", pre=[("MA1003", TQ)]),
        C("BA2007", "Tài chính doanh nghiệp", 3, 4, "KTTC", pre=[("BA2004", TQ)]),
        C("BA2008", "Hệ thống thông tin quản lý", 3, 4, "QTKD"),
        C("BA2009", "Kinh tế lượng", 3, 5, "KTTC", pre=[("BA2006", TQ)]),
        C("BA2010", "Thương mại điện tử", 3, 5, "QTKD"),
    ],
    "NN": [
        C("FL1001", "Dẫn luận ngôn ngữ học", 2, 1, "TA"),
        C("FL1002", "Cơ sở văn hóa Việt Nam", 2, 1, "TA"),
        C("FL2003", "Tiếng Việt thực hành", 2, 2, "TA"),
        C("FL2002", "Phương pháp nghiên cứu khoa học", 2, 3, "TA"),
        C("FL2001", "Ngôn ngữ học đối chiếu", 3, 4, "TA"),
        C("FL2004", "Giao tiếp liên văn hóa", 3, 5, "TA"),
    ],
    "DDT": [
        C("EE1001", "Vật lý đại cương", 3, 1, "KTD", lab=True),
        C("EE2009", "Lập trình C cho kỹ thuật", 3, 2, "DTVT", lab=True),
        C("EE2001", "Mạch điện 1", 3, 2, "KTD", pre=[("EE1001", HT)]),
        C("EE2002", "Mạch điện 2", 3, 3, "KTD", pre=[("EE2001", TQ)]),
        C("EE2003", "Điện tử tương tự", 3, 3, "DTVT", lab=True),
        C("EE2004", "Điện tử số", 3, 3, "DTVT", lab=True),
        C("EE2005", "Tín hiệu và hệ thống", 3, 4, "DTVT", pre=[("MA1001", TQ)]),
        C("EE2006", "Kỹ thuật vi xử lý", 3, 4, "DTVT", lab=True, pre=[("EE2004", TQ)]),
        C("EE2007", "Đo lường điện", 3, 4, "KTD", lab=True),
        C("EE2008", "Lý thuyết điều khiển tự động", 3, 5, "KTD", pre=[("EE2005", HT)]),
    ],
}

CHUYEN_NGANH = {
    "CNTT": [
        C("IT3101", "Hệ quản trị cơ sở dữ liệu", 3, 5, "HTTT", lab=True, pre=[("IT2004", TQ)]),
        C("IT3102", "An toàn thông tin", 3, 6, "KHMT", pre=[("IT2006", HT)]),
        C("IT3103", "Học máy", 3, 6, "KHMT", lab=True, pre=[("IT2009", TQ)]),
        C("IT3104", "Điện toán đám mây", 3, 6, "KHMT"),
        C("IT3106", "Phát triển ứng dụng di động", 3, 6, "CNPM", lab=True, elective=True),
        C("IT3105", "Khai phá dữ liệu", 3, 7, "HTTT", pre=[("IT3101", HT)]),
        C("IT3107", "Xử lý ngôn ngữ tự nhiên", 3, 7, "KHMT", elective=True, pre=[("IT3103", TQ)]),
        C("IT3108", "Thị giác máy tính", 3, 7, "KHMT", elective=True),
        C("IT3109", "Internet vạn vật (IoT)", 3, 7, "KHMT", elective=True),
        C("IT3110", "Đồ án chuyên ngành Công nghệ thông tin", 3, 7, "KHMT", w=0.5),
    ],
    "KTPM": [
        C("SE3201", "Kiểm thử phần mềm", 3, 5, "CNPM", lab=True, pre=[("IT2010", SH)]),
        C("SE3206", "Thiết kế giao diện người dùng", 3, 5, "CNPM", lab=True),
        C("SE3202", "Quản lý dự án phần mềm", 3, 6, "CNPM", pre=[("IT2010", HT)]),
        C("SE3203", "Kiến trúc phần mềm", 3, 6, "CNPM", pre=[("IT2010", TQ)]),
        C("SE3204", "Phát triển ứng dụng web nâng cao", 3, 6, "CNPM", lab=True, pre=[("IT2008", TQ)]),
        C("SE3210", "Mẫu thiết kế phần mềm", 3, 6, "CNPM", elective=True, pre=[("IT2002", TQ)]),
        C("SE3205", "DevOps và triển khai phần mềm", 3, 7, "CNPM", lab=True),
        C("SE3207", "Bảo trì phần mềm", 3, 7, "CNPM", elective=True),
        C("SE3208", "Phát triển trò chơi điện tử", 3, 7, "CNPM", elective=True),
        C("SE3209", "Đồ án Kỹ thuật phần mềm", 3, 7, "CNPM", w=0.5),
    ],
    "QTKD": [
        C("QT3101", "Quản trị nguồn nhân lực", 3, 5, "QTKD", pre=[("BA2002", TQ)]),
        C("QT3106", "Hành vi người tiêu dùng", 3, 5, "QTKD"),
        C("QT3102", "Quản trị chiến lược", 3, 6, "QTKD", pre=[("BA2002", TQ)]),
        C("QT3103", "Quản trị marketing", 3, 6, "QTKD", pre=[("BA2003", TQ)]),
        C("QT3104", "Quản trị chuỗi cung ứng", 3, 6, "QTKD"),
        C("QT3109", "Đàm phán kinh doanh", 3, 6, "QTKD", elective=True),
        C("QT3105", "Quản trị dự án", 3, 7, "QTKD"),
        C("QT3107", "Khởi nghiệp và đổi mới sáng tạo", 3, 7, "QTKD", elective=True),
        C("QT3108", "Quản trị bán hàng", 3, 7, "QTKD", elective=True),
        C("QT3110", "Đề án Quản trị kinh doanh", 3, 7, "QTKD", w=0.5),
    ],
    "KT": [
        C("KT3201", "Kế toán tài chính 1", 3, 4, "KTTC", pre=[("BA2001", TQ)]),
        C("KT3202", "Kế toán tài chính 2", 3, 5, "KTTC", pre=[("KT3201", TQ)]),
        C("KT3203", "Kế toán quản trị", 3, 5, "KTTC", pre=[("BA2001", TQ)]),
        C("KT3204", "Kiểm toán căn bản", 3, 6, "KTTC", pre=[("KT3201", HT)]),
        C("KT3205", "Kế toán thuế", 3, 6, "KTTC"),
        C("KT3206", "Phân tích báo cáo tài chính", 3, 6, "KTTC", pre=[("KT3202", TQ)]),
        C("KT3207", "Kế toán ngân hàng", 3, 7, "KTTC", elective=True),
        C("KT3208", "Kế toán máy", 3, 7, "KTTC", lab=True),
        C("KT3209", "Kế toán hành chính sự nghiệp", 3, 7, "KTTC", elective=True),
        C("KT3210", "Đề án Kế toán", 3, 7, "KTTC", w=0.5),
    ],
    "NNA": [
        C("EL2101", "Nghe – Nói tiếng Anh 1", 3, 1, "TA"),
        C("EL2102", "Đọc – Viết tiếng Anh 1", 3, 1, "TA"),
        C("EL2103", "Nghe – Nói tiếng Anh 2", 3, 2, "TA", pre=[("EL2101", TQ)]),
        C("EL2104", "Đọc – Viết tiếng Anh 2", 3, 2, "TA", pre=[("EL2102", TQ)]),
        C("EL2105", "Ngữ pháp tiếng Anh", 3, 2, "TA"),
        C("EL2106", "Ngữ âm – Âm vị học tiếng Anh", 3, 3, "TA"),
        C("EL3101", "Biên dịch tiếng Anh", 3, 4, "TA", pre=[("EL2104", HT)]),
        C("EL3108", "Văn hóa các nước nói tiếng Anh", 3, 4, "TA"),
        C("EL3102", "Phiên dịch tiếng Anh", 3, 5, "TA", pre=[("EL2103", TQ)]),
        C("EL3103", "Văn học Anh – Mỹ", 3, 5, "TA"),
        C("EL3104", "Tiếng Anh thương mại", 3, 6, "TA"),
        C("EL3105", "Tiếng Anh du lịch", 3, 6, "TA", elective=True),
        C("EL3106", "Biên – phiên dịch nâng cao", 3, 7, "TA", pre=[("EL3101", TQ)]),
        C("EL3107", "Phương pháp giảng dạy tiếng Anh", 3, 7, "TA", elective=True),
    ],
    "NNTQ": [
        C("CN2101", "Nghe – Nói tiếng Trung 1", 3, 1, "TT"),
        C("CN2102", "Đọc – Viết tiếng Trung 1", 3, 1, "TT"),
        C("CN2103", "Nghe – Nói tiếng Trung 2", 3, 2, "TT", pre=[("CN2101", TQ)]),
        C("CN2104", "Đọc – Viết tiếng Trung 2", 3, 2, "TT", pre=[("CN2102", TQ)]),
        C("CN2105", "Hán tự học", 3, 2, "TT"),
        C("CN2106", "Ngữ pháp tiếng Trung", 3, 3, "TT"),
        C("CN3101", "Biên dịch tiếng Trung", 3, 4, "TT", pre=[("CN2104", HT)]),
        C("CN3106", "Đất nước học Trung Quốc", 3, 4, "TT"),
        C("CN3102", "Phiên dịch tiếng Trung", 3, 5, "TT", pre=[("CN2103", TQ)]),
        C("CN3103", "Văn học Trung Quốc", 3, 5, "TT"),
        C("CN3104", "Tiếng Trung thương mại", 3, 6, "TT"),
        C("CN3105", "Tiếng Trung du lịch", 3, 6, "TT", elective=True),
        C("CN3108", "Biên – phiên dịch tiếng Trung nâng cao", 3, 7, "TT", pre=[("CN3101", TQ)]),
        C("CN3107", "Luyện thi HSK", 3, 7, "TT", elective=True),
    ],
    "KTD": [
        C("EP3101", "Máy điện", 3, 5, "KTD", lab=True, pre=[("EE2002", TQ)]),
        C("EP3102", "Cung cấp điện", 3, 5, "KTD"),
        C("EP3103", "Điện tử công suất", 3, 6, "KTD", pre=[("EE2003", TQ)]),
        C("EP3104", "Truyền động điện", 3, 6, "KTD", pre=[("EP3101", TQ)]),
        C("EP3105", "Hệ thống điện", 3, 6, "KTD"),
        C("EP3106", "Bảo vệ rơ-le", 3, 7, "KTD", pre=[("EP3105", HT)]),
        C("EP3107", "Năng lượng tái tạo", 3, 7, "KTD", elective=True),
        C("EP3108", "PLC và tự động hóa", 3, 7, "KTD", lab=True),
        C("EP3109", "Đồ án cung cấp điện", 3, 7, "KTD", w=0.5, pre=[("EP3102", TQ)]),
        C("EP3110", "Nhà máy điện và trạm biến áp", 3, 7, "KTD", elective=True),
    ],
    "DTVT": [
        C("ET3201", "Thông tin số", 3, 5, "DTVT", pre=[("EE2005", TQ)]),
        C("ET3203", "Xử lý tín hiệu số", 3, 5, "DTVT", lab=True, pre=[("EE2005", TQ)]),
        C("ET3202", "Kỹ thuật siêu cao tần", 3, 6, "DTVT"),
        C("ET3204", "Thông tin di động", 3, 6, "DTVT", pre=[("ET3201", HT)]),
        C("ET3205", "Mạng viễn thông", 3, 6, "DTVT"),
        C("ET3206", "Hệ thống nhúng", 3, 6, "DTVT", lab=True, pre=[("EE2006", TQ)]),
        C("ET3207", "Thiết kế vi mạch số", 3, 7, "DTVT", elective=True),
        C("ET3208", "Anten và truyền sóng", 3, 7, "DTVT"),
        C("ET3209", "Đồ án Điện tử – Viễn thông", 3, 7, "DTVT", w=0.5),
        C("ET3210", "Thông tin quang", 3, 7, "DTVT", elective=True),
    ],
}


def tot_nghiep(prefix, ten_nganh, bm):
    return [C(f"{prefix}4901", f"Thực tập tốt nghiệp ngành {ten_nganh}", 4, 8, bm, w=0.5),
            C(f"{prefix}4902", f"Khóa luận tốt nghiệp ngành {ten_nganh}", 7, 8, bm, w=0.3,
              pre=[(f"{prefix}4901", HT)])]


# ---------------- Tên người Việt ----------------
HO = [("Nguyễn", 31), ("Trần", 11), ("Lê", 9.5), ("Phạm", 7), ("Hoàng", 5), ("Huỳnh", 4), ("Phan", 4),
      ("Vũ", 4), ("Võ", 3), ("Đặng", 2), ("Bùi", 2), ("Đỗ", 2), ("Hồ", 1.5), ("Ngô", 1.5), ("Dương", 1),
      ("Đinh", 1), ("Lý", 0.5), ("Trịnh", 0.7), ("Mai", 0.6), ("Lương", 0.5), ("Tạ", 0.3), ("Cao", 0.4),
      ("Hà", 0.4), ("Đoàn", 0.6), ("Lâm", 0.4), ("Trương", 0.8), ("Tô", 0.3), ("Châu", 0.2)]
DEM_NAM = ["Văn", "Hữu", "Đức", "Minh", "Quang", "Thành", "Công", "Gia", "Hoàng", "Xuân", "Anh", "Tuấn",
           "Trọng", "Quốc", "Đình", "Nhật", "Bảo", "Thanh", "Mạnh", "Trung"]
DEM_NU = ["Thị", "Ngọc", "Thu", "Thanh", "Minh", "Phương", "Khánh", "Bảo", "Diệu", "Hồng", "Mai", "Thùy",
          "Hải", "Quỳnh", "Kim", "Thảo", "Lan", "Hoài"]
TEN_NAM = ["An", "Anh", "Bảo", "Bình", "Cường", "Dũng", "Duy", "Đạt", "Đức", "Hải", "Hiếu", "Hoàng", "Huy",
           "Hùng", "Khang", "Khánh", "Khoa", "Khôi", "Kiên", "Lâm", "Long", "Minh", "Nam", "Nghĩa", "Nhân",
           "Phát", "Phong", "Phúc", "Quân", "Quang", "Sơn", "Tài", "Thắng", "Thành", "Thịnh", "Trung",
           "Tuấn", "Tùng", "Việt", "Vinh", "Vũ", "Hưng", "Lộc", "Tâm", "Toàn"]
TEN_NU = ["An", "Anh", "Chi", "Diệp", "Dung", "Duyên", "Giang", "Hà", "Hạnh", "Hiền", "Hoa", "Hương",
          "Huyền", "Lan", "Linh", "Loan", "Mai", "My", "Nga", "Ngân", "Ngọc", "Nhi", "Nhung", "Oanh",
          "Phương", "Quỳnh", "Tâm", "Thảo", "Thư", "Trang", "Trinh", "Uyên", "Vân", "Vy", "Yến", "Hằng",
          "Thủy", "Liên", "Ánh"]

# 34 tỉnh/thành sau sắp xếp 2025, kèm mã tỉnh trên CCCD
TINH = [("Hà Nội", "001"), ("Huế", "046"), ("Lai Châu", "012"), ("Điện Biên", "011"), ("Sơn La", "014"),
        ("Lạng Sơn", "020"), ("Quảng Ninh", "022"), ("Thanh Hóa", "038"), ("Nghệ An", "040"),
        ("Hà Tĩnh", "042"), ("Cao Bằng", "004"), ("Tuyên Quang", "008"), ("Lào Cai", "010"),
        ("Thái Nguyên", "019"), ("Phú Thọ", "025"), ("Bắc Ninh", "027"), ("Hưng Yên", "033"),
        ("Hải Phòng", "031"), ("Ninh Bình", "037"), ("Quảng Trị", "045"), ("Đà Nẵng", "048"),
        ("Quảng Ngãi", "051"), ("Gia Lai", "064"), ("Khánh Hòa", "056"), ("Lâm Đồng", "068"),
        ("Đắk Lắk", "066"), ("TP. Hồ Chí Minh", "079"), ("Đồng Nai", "075"), ("Tây Ninh", "072"),
        ("Cần Thơ", "092"), ("Vĩnh Long", "086"), ("Đồng Tháp", "087"), ("Cà Mau", "096"), ("An Giang", "089")]
# Trọng số: miền Bắc gần trường hơn
TINH_W = [14, 2, 1, 1, 1.5, 1.5, 2.5, 4, 4, 2.5, 1, 1.5, 1.5, 2.5, 3, 3.5, 3, 3, 3, 1.5, 1.5, 1.5,
          1, 1, 1, 1, 2, 1, 0.7, 0.7, 0.7, 0.7, 0.5, 0.7]
DUONG = ["Lê Lợi", "Trần Hưng Đạo", "Nguyễn Trãi", "Hai Bà Trưng", "Lý Thường Kiệt", "Quang Trung",
         "Nguyễn Huệ", "Phan Chu Trinh", "Hùng Vương", "Lê Duẩn", "Võ Thị Sáu", "Điện Biên Phủ",
         "Nguyễn Du", "Bà Triệu", "Lê Thánh Tông", "Phan Đình Phùng", "Trường Chinh", "Nguyễn Văn Cừ"]
PHUONG = ["An Phú", "Hòa Bình", "Tân Thịnh", "Đông Hải", "Minh Khai", "Thanh Xuân", "Phú Lợi", "Hưng Long",
          "Bình Minh", "Tân Phong", "Quyết Thắng", "Trung Tâm", "Hồng Hà", "Phước Long", "Thành Công"]
DAN_TOC = [("Kinh", 86), ("Tày", 2.5), ("Thái", 2), ("Mường", 2), ("Khmer", 1.5), ("Hoa", 1.5),
           ("Nùng", 1.5), ("H'Mông", 1), ("Dao", 1), ("Ê Đê", 0.5), ("Chăm", 0.5)]
TON_GIAO = [("Không", 80), ("Phật giáo", 10), ("Công giáo", 6), ("Tin Lành", 2), ("Cao Đài", 1),
            ("Hòa Hảo", 1)]
LY_DO_HUY = ["Trùng lịch học", "Đổi sang nhóm lớp khác", "Vượt số tín chỉ tối đa",
             "Chưa đủ điều kiện học phần tiên quyết", "Lý do cá nhân – xin rút học phần",
             "Lớp học phần bị hủy do không đủ sĩ số", "Đăng ký nhầm học phần"]
