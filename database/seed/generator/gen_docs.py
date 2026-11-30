# -*- coding: utf-8 -*-
"""
Sinh tài liệu thiết kế từ schema.py:
  docs/hoang-anh/erd-20-bang.pdf      (trang 1: ERD khái niệm – Chen; trang 2: ERD logic – crow's foot)
  docs/hoang-anh/erd-khai-niem.png, erd-logic.png (+ mã nguồn .dot)
  docs/hoang-anh/tu-dien-du-lieu.xlsx (từ điển dữ liệu phủ 100% cột + ràng buộc + quan hệ + phụ thuộc hàm)
Yêu cầu: Graphviz (lệnh `dot`, `neato`), openpyxl, pypdf.
"""
import html
import os
import re
import subprocess
import tempfile

from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter
from pypdf import PdfWriter

from schema import TABLES

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
DOCS = os.path.join(ROOT, "docs", "hoang-anh")
FONT = "DejaVu Sans"
os.makedirs(DOCS, exist_ok=True)


# ------------------------------------------------------------------ tiện ích lược đồ
def fk_cols(t):
    return {c for fk in t.fks for c in fk.cols}


def is_one_to_one(t, fk):
    if sorted(fk.cols) == sorted(t.pk):
        return True
    return any(sorted(cols) == sorted(fk.cols) for _, cols in t.uniques)


def key_flags(t, c):
    f = []
    if c.name in t.pk:
        f.append("PK")
    if c.name in fk_cols(t):
        f.append("FK")
    for _, cols in t.uniques:
        if c.name in cols:
            f.append("UK" if len(cols) == 1 else "UKc")
            break
    return f


# ------------------------------------------------------------------ ERD logic
def erd_logic_dot():
    out = [f'digraph ERD_logic {{ graph [rankdir=LR, splines=true, nodesep=0.35, ranksep=1.1, '
           f'fontname="{FONT}", label="ERD LOGIC — Hệ thống Đăng ký Học phần DT04 (20 bảng, MySQL, 3NF)\\n'
           f'Ký hiệu: PK khóa chính · FK khóa ngoại · UK duy nhất 1 cột · UKc thành phần UNIQUE nhiều cột · * NOT NULL · '
           f'đầu nối crow\'s foot: |  một, O  không bắt buộc, chân gà  nhiều", labelloc=t, fontsize=26];',
           f'node [shape=plaintext, fontname="{FONT}", fontsize=11]; edge [fontname="{FONT}", fontsize=9, color="#555555"];']
    colors = {"Thực thể mạnh": "#DCE8F7", "Thực thể yếu": "#FBE3C9",
              "Thực thể phụ thuộc tồn tại (1–1)": "#E3F1DF"}
    for i, t in enumerate(TABLES, 1):
        head = colors.get(t.kind, "#F3DDF0")
        rows = [f'<TR><TD BGCOLOR="{head}" COLSPAN="3"><B>{i:02d}. {t.name}</B><BR/>'
                f'<FONT POINT-SIZE="9">{html.escape(t.title)} — {html.escape(t.kind)}</FONT></TD></TR>']
        for c in t.cols:
            flags = " ".join(key_flags(t, c))
            name = f"<U>{c.name}</U>" if c.name in t.pk else c.name
            if t.kind == "Thực thể yếu" and c.name == "buoi_so":
                name = f"<I><U>{c.name}</U></I>"
            rows.append(f'<TR><TD ALIGN="LEFT" PORT="{c.name}">{name}{"" if c.null else " *"}</TD>'
                        f'<TD ALIGN="LEFT"><FONT COLOR="#555555">{html.escape(c.type)}</FONT></TD>' +
                        (f'<TD ALIGN="LEFT"><FONT COLOR="#B03030">{flags}</FONT></TD></TR>' if flags else '<TD> </TD></TR>'))
        border = 'BORDER="2"' if t.kind == "Thực thể yếu" else 'BORDER="1"'
        out.append(f'{t.name} [label=<<TABLE {border} CELLBORDER="1" CELLSPACING="0" CELLPADDING="3">'
                   + "".join(rows) + "</TABLE>>];")
    for t in TABLES:
        for fk in t.fks:
            one = is_one_to_one(t, fk)
            nullable = any(t.col(c).null for c in fk.cols)
            parent_end = "teeodot" if nullable else "teetee"
            child_end = "teeodot" if one else "crowodot"
            lbl = f"{fk.cols[0]}" + (" (1–1)" if one else "")
            if fk.ref_table == t.name:
                lbl += " (tự tham chiếu)"
            out.append(f'{fk.ref_table}:{fk.ref_cols[0]} -> {t.name}:{fk.cols[0]} '
                       f'[dir=both, arrowtail={parent_end}, arrowhead={child_end}, label="{lbl}"];')
    out.append("}")
    return "\n".join(out)


# ------------------------------------------------------------------ ERD khái niệm (Chen)
ENT = {  # tên thực thể: (thuộc tính khóa, [thuộc tính tiêu biểu], loại)
    "Khoa": ("Mã khoa", ["Tên khoa"], "E"),
    "Bộ môn": ("Mã bộ môn", ["Tên bộ môn"], "E"),
    "Ngành": ("Mã ngành", ["Tên ngành", "Tổng TC"], "E"),
    "Giảng viên": ("Mã GV", ["Họ tên", "Học vị"], "E"),
    "Lớp hành chính": ("Mã lớp", ["Năm nhập học"], "E"),
    "Sinh viên": ("Mã SV", ["Họ tên", "Ngày sinh", "Email"], "E"),
    "Hồ sơ SV": ("Số CCCD", ["Quê quán", "Dân tộc"], "E"),
    "Tài khoản": ("Tên đăng nhập", ["Vai trò", "Mật khẩu (băm)"], "E"),
    "Học phần": ("Mã HP", ["Tên HP", "Số tín chỉ", "Trọng số QT"], "E"),
    "Học kỳ": ("Mã học kỳ", ["Năm học", "Hạn hủy ĐK", "TC tối đa", "Trạng thái"], "E"),
    "Phòng học": ("Mã phòng", ["Sức chứa"], "E"),
    "Lớp học phần": ("Mã lớp HP", ["Sức chứa", "Sĩ số hiện tại", "Công bố điểm lúc"], "E"),
    "Lịch học": ("Buổi số", ["Thứ", "Tiết", "Tuần"], "W"),
    "Đợt đăng ký": ("Tên đợt", ["Khóa áp dụng", "Bắt đầu", "Kết thúc"], "E"),
    "Đăng ký": (None, ["Thời gian ĐK", "Trạng thái", "Idempotency key"], "A"),
    "Kết quả học tập": (None, ["Điểm QT", "Điểm thi", "Lần thi"], "E"),
    "Khóa ĐK (student_holds)": ("Mã lệnh khóa", ["Loại khóa", "Lý do", "Thời điểm gỡ"], "E"),
    "Nhật ký (audit_logs)": ("Mã nhật ký", ["Thời gian", "Hành động", "Dữ liệu cũ/mới", "Lý do"], "E"),
}
REL = [  # (id, nhãn, A, card A, B, card B, thuộc tính, xác định?)
    ("r1", "gồm", "Khoa", "1", "Bộ môn", "N", [], False),
    ("r2", "quản lý", "Khoa", "1", "Ngành", "N", [], False),
    ("r3", "biên chế", "Bộ môn", "1", "Giảng viên", "N", [], False),
    ("r4", "quản lý trực tiếp", "Giảng viên", "1\\n(cấp trên)", "Giảng viên", "N\\n(cấp dưới)", [], False),
    ("r5", "có", "Ngành", "1", "Lớp hành chính", "N", [], False),
    ("r6", "cố vấn", "Giảng viên", "1", "Lớp hành chính", "N", [], False),
    ("r7", "thuộc", "Lớp hành chính", "1", "Sinh viên", "N", [], False),
    ("r8", "có", "Sinh viên", "1", "Hồ sơ SV", "1", [], False),
    ("r9", "đăng nhập SV", "Sinh viên", "1", "Tài khoản", "0..1", [], False),
    ("r10", "đăng nhập GV", "Giảng viên", "1", "Tài khoản", "0..1", [], False),
    ("r11", "phụ trách", "Bộ môn", "1", "Học phần", "N", [], False),
    ("r12", "là điều kiện của", "Học phần", "M\\n(điều kiện)", "Học phần", "N\\n(cần ĐK)", ["Loại điều kiện"], False),
    ("r13", "chương trình đào tạo", "Ngành", "M", "Học phần", "N", ["HK gợi ý", "Bắt buộc/Tự chọn", "Khối KT"], False),
    ("r15", "được mở", "Học phần", "1", "Lớp học phần", "N", [], False),
    ("r16", "mở trong", "Học kỳ", "1", "Lớp học phần", "N", [], False),
    ("r17", "giảng dạy", "Giảng viên", "0..1", "Lớp học phần", "N", [], False),
    ("r18", "có buổi", "Lớp học phần", "1", "Lịch học", "N", [], True),
    ("r19", "diễn ra tại", "Phòng học", "1", "Lịch học", "N", [], False),
    ("r20", "mở đăng ký", "Học kỳ", "1", "Đợt đăng ký", "N", [], False),
    ("r21", "thực hiện", "Sinh viên", "1", "Đăng ký", "N", [], False),
    ("r22", "vào lớp", "Lớp học phần", "1", "Đăng ký", "N", [], False),
    ("r23", "ghi nhận trong", "Đợt đăng ký", "1", "Đăng ký", "N", [], False),
    ("r24", "có điểm", "Đăng ký", "1", "Kết quả học tập", "0..1", [], False),
    ("r25", "bị khóa", "Sinh viên", "1", "Khóa ĐK (student_holds)", "N", [], False),
    ("r26", "tạo / gỡ", "Tài khoản", "1", "Khóa ĐK (student_holds)", "N", [], False),
    ("r27", "ghi", "Tài khoản", "0..1", "Nhật ký (audit_logs)", "N", [], False),
    ("r28", "nhập điểm", "Tài khoản", "0..1", "Kết quả học tập", "N", [], False),
]


def erd_concept_dot():
    nid = {n: f"e{i}" for i, n in enumerate(ENT)}
    out = [f'graph ERD_concept {{ graph [layout=neato, overlap=prism, overlap_scaling=2.2, sep="+14", splines=true, '
           f'fontname="{FONT}", label="ERD KHÁI NIỆM (ký hiệu Chen) — Hệ thống Đăng ký Học phần DT04\\n'
           f'Hình chữ nhật: thực thể · chữ nhật viền đôi: thực thể yếu · hình thoi: mối liên kết '
           f'(viền đôi = liên kết xác định) · chữ nhật nền tím ◇: thực thể kết hợp (N–N có thuộc tính) · '
           f'elip gạch chân: thuộc tính khóa (in nghiêng = khóa bộ phận của thực thể yếu)", labelloc=t, fontsize=22];',
           f'node [fontname="{FONT}", fontsize=12]; edge [fontname="{FONT}", fontsize=11, len=1.6];']
    for n, (key, attrs, kind) in ENT.items():
        if kind == "W":
            out.append(f'{nid[n]} [label="{n}", shape=box, peripheries=2, style="filled,bold", fillcolor="#FBE3C9"];')
        elif kind == "A":
            out.append(f'{nid[n]} [label=<<TABLE BORDER="0"><TR><TD><B>◇ {n} ◇</B></TD></TR>'
                       f'<TR><TD><FONT POINT-SIZE="9">(thực thể kết hợp SV ⟷ Lớp HP)</FONT></TD></TR></TABLE>>, '
                       f'shape=box, style="filled,bold", fillcolor="#F3DDF0"];')
        else:
            out.append(f'{nid[n]} [label="{n}", shape=box, style="filled,bold", fillcolor="#DCE8F7"];')
        j = 0
        if key:
            j += 1
            u = '<U>' + key + '</U>' if kind != "W" else '<I><U>' + key + '</U></I> (khóa bộ phận)'
            out.append(f'{nid[n]}_a{j} [label=<{u}>, shape=ellipse, fontsize=10];')
            out.append(f'{nid[n]} -- {nid[n]}_a{j} [len=0.9];')
        for a in attrs:
            j += 1
            out.append(f'{nid[n]}_a{j} [label="{a}", shape=ellipse, fontsize=10];')
            out.append(f'{nid[n]} -- {nid[n]}_a{j} [len=0.9];')
    for rid, lbl, a, ca, b, cb, attrs, ident in REL:
        per = 2 if ident else 1
        out.append(f'{rid} [label="{lbl}", shape=diamond, peripheries={per}, style=filled, fillcolor="#FFF4C2", fontsize=10];')
        out.append(f'{nid[a]} -- {rid} [label="{ca}"];')
        out.append(f'{rid} -- {nid[b]} [label="{cb}"{", penwidth=2.5" if ident else ""}];')
        for k, at in enumerate(attrs):
            out.append(f'{rid}_a{k} [label="{at}", shape=ellipse, fontsize=9];')
            out.append(f'{rid} -- {rid}_a{k} [len=0.8];')
    out.append("}")
    return "\n".join(out)


def render(dot_src, base, engine="dot"):
    with tempfile.NamedTemporaryFile("w", suffix=".dot", delete=False, encoding="utf-8") as f:
        f.write(dot_src)
        p = f.name
    with open(base + ".dot", "w", encoding="utf-8") as f:
        f.write(dot_src)
    subprocess.run([engine, "-Tpdf", p, "-o", base + ".pdf"], check=True)
    subprocess.run([engine, "-Tpng", "-Gdpi=110", p, "-o", base + ".png"], check=True)
    os.unlink(p)


# ------------------------------------------------------------------ Excel
THIN = Side(style="thin", color="BFBFBF")
BOX = Border(left=THIN, right=THIN, top=THIN, bottom=THIN)
HEAD_FILL = PatternFill("solid", fgColor="1F4E78")
HEAD_FONT = Font(name="Arial", bold=True, color="FFFFFF", size=10)
BODY = Font(name="Arial", size=10)
WRAP = Alignment(wrap_text=True, vertical="top")


def write_sheet(ws, headers, rows, widths):
    ws.append(headers)
    for c in ws[1]:
        c.fill, c.font, c.border = HEAD_FILL, HEAD_FONT, BOX
        c.alignment = Alignment(wrap_text=True, vertical="center", horizontal="center")
    for r in rows:
        ws.append(r)
    for row in ws.iter_rows(min_row=2):
        for c in row:
            c.font, c.border, c.alignment = BODY, BOX, WRAP
    for i, w in enumerate(widths, 1):
        ws.column_dimensions[get_column_letter(i)].width = w
    ws.freeze_panes = "A2"
    ws.auto_filter.ref = ws.dimensions
    ws.row_dimensions[1].height = 32


def checks_for(t, col):
    out = []
    for n, expr, why in t.checks:
        if re.search(r"\b" + re.escape(col) + r"\b", expr):
            out.append(f"{n}: {expr}")
    return "\n".join(out)


def fk_for(t, col):
    for fk in t.fks:
        if col in fk.cols:
            i = fk.cols.index(col)
            return f"{fk.ref_table}({fk.ref_cols[i]}) ON DELETE {fk.on_delete} ON UPDATE {fk.on_update}"
    return ""


FD_ROWS = [
    # bảng, phụ thuộc hàm, loại, ghi chú
    ("sinh_vien", "sinh_vien_id → ma_sv, ho_dem, ten, ngay_sinh, gioi_tinh, email, dien_thoai, lop_id, trang_thai, ngay_tao", "Khóa chính → mọi thuộc tính", ""),
    ("sinh_vien", "ma_sv → sinh_vien_id ;  email → sinh_vien_id", "Khóa dự tuyển", "Vế trái là siêu khóa ⇒ không vi phạm 3NF"),
    ("sinh_vien", "lop_id → nganh_id → khoa_id ;  lop_id → nam_nhap_hoc", "Phụ thuộc bắc cầu ĐÃ LOẠI", "nganh_id, khoa_id, nam_nhap_hoc KHÔNG đặt trong sinh_vien mà ở lop_hanh_chinh / nganh"),
    ("lop_hoc_phan", "lop_hp_id → ma_lop_hp, hoc_phan_id, hoc_ky_id, nhom, giang_vien_id, si_so_toi_da, si_so_toi_thieu, si_so_hien_tai, trang_thai, diem_cong_bo_luc, ngay_tao", "Khóa chính → mọi thuộc tính", ""),
    ("lop_hoc_phan", "{hoc_phan_id, hoc_ky_id, nhom} → lop_hp_id ;  ma_lop_hp → lop_hp_id", "Khóa dự tuyển", "UNIQUE(hoc_phan_id, hoc_ky_id, nhom) — BR02"),
    ("lop_hoc_phan", "hoc_phan_id → ten_hp, so_tin_chi ;  hoc_ky_id → tin_chi_toi_da, han_huy_dang_ky", "Phụ thuộc bắc cầu ĐÃ LOẠI", "Các cột này nằm ở hoc_phan / hoc_ky"),
    ("lop_hoc_phan", "lop_hp_id → si_so_hien_tai", "Phụ thuộc vào khóa (hợp lệ 3NF)", "Bộ đếm theo BR08; trùng lặp giữa các bảng được kiểm soát bằng giao dịch và đối soát (Q01)"),
    ("dang_ky", "dang_ky_id → sinh_vien_id, lop_hp_id, dot_id, thoi_gian_dang_ky, trang_thai, thoi_gian_huy, ly_do_huy, idempotency_key", "Khóa chính → mọi thuộc tính", ""),
    ("dang_ky", "{sinh_vien_id, lop_hp_id} → dang_ky_id ;  idempotency_key → dang_ky_id (khi khác NULL)", "Khóa dự tuyển", "UNIQUE(sinh_vien_id, lop_hp_id), UNIQUE(idempotency_key) — BR16"),
    ("dang_ky", "lop_hp_id → hoc_ky_id, hoc_phan_id → so_tin_chi", "Phụ thuộc bắc cầu ĐÃ LOẠI", "Không lưu học kỳ / học phần / tín chỉ trong dang_ky"),
    ("ket_qua_hoc_tap", "dang_ky_id → diem_qua_trinh, diem_thi, lan_thi, nguoi_nhap_id, ngay_nhap_diem, ghi_chu", "Khóa chính → mọi thuộc tính", "Quan hệ 1–1 với dang_ky"),
    ("ket_qua_hoc_tap", "{diem_qua_trinh, diem_thi, ty_le_qua_trinh} → diem_tong_ket → diem_chu, diem_he_4", "Phụ thuộc bắc cầu ĐÃ LOẠI", "Điểm tổng kết / điểm chữ / GPA tính khi truy vấn (Q06, Q20)"),
    ("ket_qua_hoc_tap", "dang_ky_id → lop_hp_id → diem_cong_bo_luc", "Phụ thuộc bắc cầu ĐÃ LOẠI", "Trạng thái công bố đặt ở lop_hoc_phan (công bố theo lớp — UC17)"),
    ("hoc_ky", "hoc_ky_id → ma_hoc_ky, nam_hoc, so_thu_tu, ngay_bat_dau, ngay_ket_thuc, han_huy_dang_ky, tin_chi_toi_thieu, tin_chi_toi_da, trang_thai", "Khóa chính → mọi thuộc tính", ""),
    ("hoc_ky", "ma_hoc_ky → hoc_ky_id ;  {nam_hoc, so_thu_tu} → hoc_ky_id", "Khóa dự tuyển", "ma_hoc_ky ↔ (nam_hoc, so_thu_tu) là quan hệ giữa hai khóa — hợp lệ 3NF/BCNF"),
    ("lich_hoc", "{lop_hp_id, buoi_so} → thu, tiet_bat_dau, so_tiet, phong_id, tuan_bat_dau, tuan_ket_thuc", "Khóa chính (thực thể yếu) → mọi thuộc tính", "Không có thuộc tính nào chỉ phụ thuộc lop_hp_id ⇒ đạt 2NF"),
    ("lich_hoc", "phong_id → ma_phong, toa_nha, suc_chua", "Phụ thuộc bắc cầu ĐÃ LOẠI", "Thông tin phòng tách sang phong_hoc"),
    ("student_holds", "hold_id → sinh_vien_id, loai_khoa, ly_do, bat_dau, ket_thuc, nguoi_tao_id, thoi_gian_go, nguoi_go_id", "Khóa chính → mọi thuộc tính", "Trạng thái 'đang hiệu lực' suy ra từ thoi_gian_go/ket_thuc, không lưu cột riêng"),
]


def build_xlsx(path):
    wb = Workbook()
    # 1. Tổng quan
    ws = wb.active
    ws.title = "Tong quan"
    rows = []
    for i, t in enumerate(TABLES, 1):
        rows.append([i, t.name, t.title, t.kind, None, ", ".join(t.pk),
                     len(t.fks), len(t.uniques), len(t.checks), t.desc])
    write_sheet(ws, ["STT", "Bảng", "Tên tiếng Việt", "Loại", "Số cột", "Khóa chính", "Số FK", "Số UNIQUE",
                     "Số CHECK", "Mô tả"], rows, [6, 22, 26, 26, 9, 26, 8, 10, 10, 70])
    for r in range(2, len(TABLES) + 2):
        ws.cell(row=r, column=5, value=f"=COUNTIF('Tu dien du lieu'!$B:$B,B{r})")
    n = len(TABLES) + 2
    ws.cell(row=n, column=2, value="TỔNG").font = Font(name="Arial", bold=True)
    for col in (5, 7, 8, 9):
        L = get_column_letter(col)
        c = ws.cell(row=n, column=col, value=f"=SUM({L}2:{L}{n - 1})")
        c.font = Font(name="Arial", bold=True)
    ws.cell(row=n + 2, column=2, value="Tỷ lệ cột có mô tả trong từ điển:").font = Font(name="Arial", italic=True)
    c = ws.cell(row=n + 2, column=5, value=f"=COUNTA('Tu dien du lieu'!K2:K1000)/E{n}")
    c.number_format = "0.0%"
    c.font = Font(name="Arial", bold=True)
    ws.cell(row=n + 3, column=2, value="Nguồn: database/seed/generator/schema.py (sinh tự động bằng gen_docs.py).").font = Font(name="Arial", italic=True, color="666666")

    # 2. Từ điển dữ liệu
    ws = wb.create_sheet("Tu dien du lieu")
    rows, stt = [], 0
    for t in TABLES:
        for c in t.cols:
            stt += 1
            rows.append([stt, t.name, c.name, c.type, " ".join(key_flags(t, c)),
                         "NULL" if c.null else "NOT NULL",
                         (c.default or "") + (f" ON UPDATE {c.on_update}" if c.on_update else ""),
                         "AUTO_INCREMENT" if c.ai else "", fk_for(t, c.name), checks_for(t, c.name),
                         c.desc, c.example])
    write_sheet(ws, ["STT", "Bảng", "Cột", "Kiểu dữ liệu", "Khóa", "NULL?", "Mặc định", "Tự tăng",
                     "Tham chiếu (FK)", "Ràng buộc CHECK liên quan", "Ý nghĩa", "Ví dụ"],
                rows, [6, 20, 22, 18, 9, 10, 22, 15, 38, 48, 50, 26])

    # 3. Ràng buộc
    ws = wb.create_sheet("Rang buoc")
    rows = []
    for t in TABLES:
        rows.append([t.name, f"pk_{t.name}", "PRIMARY KEY", ", ".join(t.pk), "", "Định danh duy nhất mỗi dòng"])
        for n_, cols in t.uniques:
            rows.append([t.name, n_, "UNIQUE", ", ".join(cols), "", "Không trùng giá trị (khóa dự tuyển)"])
        for fk in t.fks:
            rows.append([t.name, f"fk_{t.name}_{fk.cols[0]}", "FOREIGN KEY", ", ".join(fk.cols),
                         f"{fk.ref_table}({', '.join(fk.ref_cols)}) ON DELETE {fk.on_delete} ON UPDATE {fk.on_update}",
                         "Toàn vẹn tham chiếu"])
        for n_, expr, why in t.checks:
            rows.append([t.name, n_, "CHECK", expr, "", why])
        for n_, cols in t.indexes:
            rows.append([t.name, n_, "INDEX", ", ".join(cols), "", "Tăng tốc truy vấn"])
        for c in t.cols:
            if c.default is not None:
                rows.append([t.name, "-", "DEFAULT", c.name, c.default, "Giá trị mặc định"])
    write_sheet(ws, ["Bảng", "Tên ràng buộc", "Loại", "Cột / Biểu thức", "Tham chiếu / Giá trị", "Mục đích"],
                rows, [22, 28, 14, 70, 46, 36])

    # 4. Quan hệ
    ws = wb.create_sheet("Quan he")
    rows = []
    for t in TABLES:
        for fk in t.fks:
            one = is_one_to_one(t, fk)
            nullable = any(t.col(c).null for c in fk.cols)
            if fk.ref_table == t.name:
                kind = "1–N tự tham chiếu (phân cấp)"
            elif one:
                kind = "1–1"
            else:
                kind = "1–N"
            if t.kind.startswith("Bảng liên kết"):
                kind += " (thành phần của N–N)"
            if t.kind == "Thực thể yếu" and fk.ref_table == "lop_hoc_phan":
                kind += " — liên kết xác định thực thể yếu"
            rows.append([fk.ref_table, t.name, ", ".join(fk.cols), kind,
                         "Không bắt buộc (0..1)" if nullable else "Bắt buộc (1)", fk.on_delete])
    rows += [["sinh_vien", "lop_hoc_phan", "qua dang_ky", "N–N", "—", "—"],
             ["nganh", "hoc_phan", "qua chuong_trinh_dao_tao", "N–N", "—", "—"],
             ["hoc_phan", "hoc_phan", "qua hoc_phan_dieu_kien", "N–N tự tham chiếu", "—", "—"]]
    write_sheet(ws, ["Bảng cha (1)", "Bảng con", "Cột FK", "Loại quan hệ", "Phía cha", "ON DELETE"],
                rows, [22, 24, 30, 46, 22, 12])

    # 5. Phụ thuộc hàm
    ws = wb.create_sheet("Phu thuoc ham")
    write_sheet(ws, ["Bảng", "Phụ thuộc hàm", "Phân loại", "Ghi chú / cách xử lý"],
                [list(r) for r in FD_ROWS], [20, 80, 34, 60])
    wb.save(path)


def main():
    render(erd_logic_dot(), os.path.join(DOCS, "erd-logic"), "dot")
    render(erd_concept_dot(), os.path.join(DOCS, "erd-khai-niem"), "neato")
    w = PdfWriter()
    for b in ("erd-khai-niem", "erd-logic"):
        w.append(os.path.join(DOCS, b + ".pdf"))
    w.write(os.path.join(DOCS, "erd-20-bang.pdf"))
    for b in ("erd-khai-niem", "erd-logic"):
        os.remove(os.path.join(DOCS, b + ".pdf"))
    build_xlsx(os.path.join(DOCS, "tu-dien-du-lieu.xlsx"))
    print("Đã sinh tài liệu vào", DOCS)


if __name__ == "__main__":
    main()
