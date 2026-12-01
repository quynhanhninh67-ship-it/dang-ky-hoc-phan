# -*- coding: utf-8 -*-
"""
Sinh dữ liệu mẫu tiếng Việt có dấu cho CSDL đăng ký học phần (dang_ky_hoc_phan).

    python gen_seed.py demo   -> database/seed/02_seed_demo.sql
    python gen_seed.py 10k    -> database/seed/03_seed_10k.sql   (>= 10.000 lượt đăng ký)
    python gen_seed.py 100k   -> database/seed/04_seed_100k.sql  (>= 100.000 lượt đăng ký)
    python gen_seed.py all

Dữ liệu tất định (cố định random seed) nên chạy lại ra đúng file cũ.
Mô phỏng: 4 khóa (K2023–K2026) học theo chương trình đào tạo qua 8 học kỳ
20231 → 20262; trượt môn thì học lại; có hủy đăng ký, bảo lưu, thôi học, khóa đăng ký
(student_holds), nhật ký (audit_logs); xếp lịch tránh trùng phòng/giảng viên/sinh viên;
học kỳ 20261 đang học, 20262 đang mở đăng ký theo đợt của từng khóa
(mốc "hiện tại" = 2026-11-30).
"""
import math
import os
import random
import sys
from collections import defaultdict
from datetime import date, datetime, timedelta

import catalog as K
from schema import TABLES

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SEED_DIR = os.path.join(ROOT, "database", "seed")
NOW = datetime(2026, 11, 30, 12, 0, 0)
BCRYPT_123456 = "$2b$10$SCVMvcpiqdEtdl9CJ3rLre2i57upoT6mXRVjWtSOPN1RDVGAzJksm"  # mật khẩu: 123456

CONFIGS = {
    "demo": dict(file="02_seed_demo.sql", seed=2026, nganh=["CNTT", "KTPM", "QTKD"], cohorts=[2024, 2025],
                 lop_per=1, sv_per_lop=6, gv_base=2, rooms=(10, 4, 1), min_dk=0,
                 title="BỘ DEMO DIỄN TẬP"),
    "10k": dict(file="03_seed_10k.sql", seed=10000, nganh=K.ALL, cohorts=[2023, 2024, 2025, 2026],
                lop_per=1, sv_per_lop=14, gv_base=4, rooms=(18, 6, 1), min_dk=10000,
                title="BỘ CHUẨN (>= 10.000 lượt đăng ký)"),
    "100k": dict(file="04_seed_100k.sql", seed=100000, nganh=K.ALL, cohorts=[2023, 2024, 2025, 2026],
                 lop_per=3, sv_per_lop=44, gv_base=10, rooms=(50, 14, 2), min_dk=100000,
                 title="BỘ HIỆU NĂNG (>= 100.000 lượt đăng ký)"),
}

NAM_HOC = [  # ma, bat_dau
    ("2023-2024", date(2023, 8, 21)),
    ("2024-2025", date(2024, 8, 19)),
    ("2025-2026", date(2025, 8, 18)),
    ("2026-2027", date(2026, 8, 17)),
]
SEMS = ["20231", "20232", "20241", "20242", "20251", "20252", "20261", "20262"]
CUR_STUDY, CUR_REG = "20261", "20262"
SLOTS = [(thu, ca) for thu in range(2, 8) for ca in range(4)]  # 6 ngày x 4 ca
CA_TIET = [1, 4, 7, 10]


# ----------------------------------------------------------------- tiện ích
def q(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return f"{v:.2f}"
    if isinstance(v, datetime):
        return "'" + v.strftime("%Y-%m-%d %H:%M:%S") + "'"
    if isinstance(v, date):
        return "'" + v.isoformat() + "'"
    return "'" + str(v).replace("\\", "\\\\").replace("'", "''") + "'"


class Rows:
    def __init__(self):
        self.data = defaultdict(list)
        self.cols = {}

    def add(self, table, **kw):
        if table not in self.cols:
            self.cols[table] = list(kw.keys())
        self.data[table].append(tuple(kw[c] for c in self.cols[table]))

    def count(self, t):
        return len(self.data[t])


def wpick(rng, items):
    tot = sum(w for _, w in items)
    r = rng.random() * tot
    for v, w in items:
        r -= w
        if r <= 0:
            return v
    return items[-1][0]


def rand_dt(rng, a, b):
    s = int((b - a).total_seconds())
    return a + timedelta(seconds=rng.randint(0, max(s, 0)))


def work_dt(rng, a, b):
    """Thời điểm ngẫu nhiên trong giờ hành chính (8h–17h) giữa a và b."""
    d = rand_dt(rng, a, b)
    d = d.replace(hour=rng.randint(8, 16), minute=rng.randint(0, 59), second=rng.randint(0, 59))
    return min(max(d, a), b)


def clamp(x, lo=0.0, hi=10.0):
    return max(lo, min(hi, x))


def tong_ket(qt, thi, w):
    return round(float(qt) * w + float(thi) * (1 - w) + 1e-9, 1)


# ----------------------------------------------------------------- sinh dữ liệu
class Gen:
    def __init__(self, mode):
        self.mode = mode
        self.cfg = CONFIGS[mode]
        self.rng = random.Random(self.cfg["seed"])
        self.R = Rows()
        self.used_phone, self.used_cccd = set(), set()
        self.audit = []

    def phone(self):
        while True:
            p = self.rng.choice(["03", "05", "07", "08", "09"]) + "".join(self.rng.choice("0123456789") for _ in range(8))
            if p not in self.used_phone:
                self.used_phone.add(p)
                return p

    def ten_nguoi(self, gioi):
        rng = self.rng
        ho = wpick(rng, K.HO)
        dem = rng.choice(K.DEM_NAM if gioi == "Nam" else K.DEM_NU)
        ten = rng.choice(K.TEN_NAM if gioi == "Nam" else K.TEN_NU)
        while ten == dem:
            ten = rng.choice(K.TEN_NAM if gioi == "Nam" else K.TEN_NU)
        if rng.random() < 0.15:  # tên 4 chữ
            dem2 = rng.choice(K.DEM_NAM if gioi == "Nam" else K.DEM_NU)
            if dem2 not in (dem, ten) and dem2 not in ("Văn", "Thị"):
                dem = dem + " " + dem2
        return ho + " " + dem, ten

    @staticmethod
    def idx(y, sem):
        return (int(sem[:4]) - y) * 2 + int(sem[4])

    # -------------------------------------------------- danh mục tổ chức
    def to_chuc(self):
        R, rng = self.R, self.rng
        self.khoa_id = {}
        for i, (ma, ten, ntl, dt, em) in enumerate(K.KHOA, 1):
            self.khoa_id[ma] = i
            R.add("khoa", khoa_id=i, ma_khoa=ma, ten_khoa=ten, ngay_thanh_lap=date.fromisoformat(ntl),
                  dien_thoai=dt, email=em, is_active=True, ngay_tao=datetime(2023, 7, 1, 8, 0, 0))
        self.bm_id, self.bm_khoa = {}, {}
        for i, (ma, ten, kh, _) in enumerate(K.BO_MON, 1):
            self.bm_id[ma], self.bm_khoa[ma] = i, kh
            R.add("bo_mon", bo_mon_id=i, ma_bo_mon=ma, ten_bo_mon=ten, khoa_id=self.khoa_id[kh], is_active=True,
                  ngay_tao=datetime(2023, 7, 1, 8, 0, 0))
        self.nganh = {}
        for i, (code, ma, ten, kh, nhom, pre, bm) in enumerate(K.NGANH, 1):
            self.nganh[code] = dict(id=i, ma=ma, ten=ten, khoa=kh, prefix=pre, bm=bm)

        # Giảng viên: phân cấp Trưởng khoa -> Trưởng bộ môn -> Giảng viên
        self.gv = []
        self.gv_by_bm = defaultdict(list)
        truong_khoa = {}
        gid = 0
        for ma, ten, kh, heso in K.BO_MON:
            n = max(2, round(self.cfg["gv_base"] * heso))
            truong_bm = None
            for j in range(n):
                gid += 1
                gioi = "Nữ" if rng.random() < 0.45 else "Nam"
                ho_dem, ten_gv = self.ten_nguoi(gioi)
                if j == 0 and kh not in truong_khoa:
                    quan_ly, truong_khoa[kh] = None, gid
                    hoc_vi = rng.choice(["PGS.TS", "TS"])
                elif j == 0:
                    quan_ly = truong_khoa[kh]
                    hoc_vi = rng.choice(["PGS.TS", "TS", "TS"])
                else:
                    quan_ly = truong_bm
                    hoc_vi = wpick(rng, [("ThS", 55), ("TS", 35), ("PGS.TS", 7), ("CN", 3)])
                if j == 0:
                    truong_bm = gid
                tt = "DANG_CONG_TAC"
                if j > 1 and rng.random() < 0.04:
                    tt = rng.choice(["NGHI_HUU", "THOI_VIEC"])
                R.add("giang_vien", giang_vien_id=gid, ma_gv=f"GV{gid:04d}", ho_dem=ho_dem, ten=ten_gv,
                      gioi_tinh=gioi, hoc_vi=hoc_vi, email=f"gv{gid:04d}@dkhp.edu.vn",
                      dien_thoai=self.phone(), bo_mon_id=self.bm_id[ma], quan_ly_id=quan_ly,
                      ngay_vao_lam=date(rng.randint(2000, 2022), rng.choice([2, 9]), 1), trang_thai=tt)
                rec = dict(id=gid, bm=ma, khoa=kh, active=(tt == "DANG_CONG_TAC"))
                self.gv.append(rec)
                if rec["active"]:
                    self.gv_by_bm[ma].append(gid)
        self.gv_khoa = defaultdict(list)
        for g in self.gv:
            if g["active"]:
                self.gv_khoa[g["khoa"]].append(g["id"])

        # Phòng học
        nlt, nth, nht = self.cfg["rooms"]
        self.rooms = []
        pid = 0
        for i in range(nlt):
            pid += 1
            toa = ["A1", "A2", "B1", "B2"][i % 4]
            tang = 1 + (i // 4) % 6
            ma = f"{toa}-{tang}{(i // 24) + 1:02d}"
            cap = [60, 80, 100, 120][i % 4] if i % 5 else 60
            self.rooms.append(dict(id=pid, ma=ma, toa=toa, tang=tang, cap=cap, loai="LY_THUYET"))
        for i in range(nth):
            pid += 1
            self.rooms.append(dict(id=pid, ma=f"C1-{1 + i // 6}{i % 6 + 1:02d}", toa="C1", tang=1 + i // 6,
                                   cap=[50, 60][i % 2], loai="THUC_HANH"))
        for i in range(nht):
            pid += 1
            self.rooms.append(dict(id=pid, ma=f"HT-{i + 1:02d}", toa="HT", tang=1, cap=250, loai="HOI_TRUONG"))
        for r in self.rooms:
            R.add("phong_hoc", phong_id=r["id"], ma_phong=r["ma"], toa_nha=r["toa"], tang=r["tang"],
                  suc_chua=r["cap"], loai_phong=r["loai"], is_active=True)
        # 1 phòng đang sửa chữa: is_active = FALSE (BR17) — không dùng để xếp lịch
        R.add("phong_hoc", phong_id=pid + 1, ma_phong="B2-SC01", toa_nha="B2", tang=1, suc_chua=60,
              loai_phong="LY_THUYET", is_active=False)

    # -------------------------------------------------- học phần & CTĐT
    def hoc_phan(self):
        R = self.R
        courses = []
        for c in K.DAI_CUONG:
            courses.append(dict(c, khoi="DAI_CUONG", nganh=c["for_"]))
        for khoa, lst in K.CO_SO.items():
            ng = [code for code, n in self.nganh.items() if n["khoa"] == khoa]
            for c in lst:
                courses.append(dict(c, khoi="CO_SO_NGANH", nganh=ng))
        for code, lst in K.CHUYEN_NGANH.items():
            for c in lst:
                courses.append(dict(c, khoi="CHUYEN_NGANH", nganh=[code]))
        for code, n in self.nganh.items():
            for c in K.tot_nghiep(n["prefix"], n["ten"], n["bm"]):
                courses.append(dict(c, khoi="TOT_NGHIEP", nganh=[code]))
        khoi_vn = {"DAI_CUONG": "đại cương", "CO_SO_NGANH": "cơ sở ngành", "CHUYEN_NGANH": "chuyên ngành",
                   "TOT_NGHIEP": "tốt nghiệp"}
        self.hp = {}
        for i, c in enumerate(courses, 1):
            c["id"] = i
            c["w"] = c["w"] if c["w"] is not None else (0.5 if c["lab"] else 0.4)
            self.hp[c["code"]] = c
            if c["khoi"] == "TOT_NGHIEP":
                lt, th = c["tc"] * 5, c["tc"] * 20
            elif c["lab"]:
                lt, th = c["tc"] * 10, c["tc"] * 10
            else:
                lt, th = c["tc"] * 15, 0
            R.add("hoc_phan", hoc_phan_id=i, ma_hp=c["code"], ten_hp=c["name"], so_tin_chi=c["tc"],
                  so_tiet_lt=lt, so_tiet_th=th, ty_le_qua_trinh=c["w"], bo_mon_id=self.bm_id[c["bm"]],
                  mo_ta=f"Học phần {c['name']} ({c['tc']} tín chỉ) thuộc khối kiến thức {khoi_vn[c['khoi']]}.",
                  is_active=True)
        for c in courses:
            for pre, loai in c["pre"]:
                R.add("hoc_phan_dieu_kien", hoc_phan_id=c["id"], hoc_phan_dk_id=self.hp[pre]["id"],
                      loai_dieu_kien=loai)
        self.ctdt = defaultdict(lambda: defaultdict(list))   # nganh -> hk -> [code]
        tong_tc = defaultdict(int)
        for c in courses:
            for ng in c["nganh"]:
                self.ctdt[ng][c["hk"]].append(c["code"])
                tong_tc[ng] += c["tc"]
        for code, n in self.nganh.items():
            R.add("nganh", nganh_id=n["id"], ma_nganh=n["ma"], ten_nganh=n["ten"],
                  khoa_id=self.khoa_id[n["khoa"]], trinh_do="DAI_HOC", tong_tin_chi_ctdt=max(90, tong_tc[code]),
                  is_active=True)
        for c in courses:
            for ng in c["nganh"]:
                R.add("chuong_trinh_dao_tao", nganh_id=self.nganh[ng]["id"], hoc_phan_id=c["id"],
                      hoc_ky_goi_y=c["hk"], loai_hp="TU_CHON" if c["elective"] else "BAT_BUOC",
                      khoi_kien_thuc=c["khoi"])

    # -------------------------------------------------- học kỳ (gộp năm học), đợt đăng ký theo khóa
    def thoi_gian(self):
        R = self.R
        self.hk = {}
        hid = did = 0
        self.dot = {}
        for ma, bd in NAM_HOC:
            y = int(ma[:4])
            for stt in (1, 2):
                hid += 1
                bd_hk = bd if stt == 1 else date(y + 1, 1, 18 if y + 1 == 2027 else 15 + (y % 3))
                kt_hk = bd_hk + timedelta(days=139)
                code = f"{y}{stt}"
                d2b = datetime.combine(bd_hk, datetime.min.time()) + timedelta(hours=8)
                d2e = d2b + timedelta(days=13, hours=15, minutes=59, seconds=59)
                tt = "DA_CHOT" if code < CUR_STUDY else ("DANG_HOC" if code == CUR_STUDY else "MO_DANG_KY")
                self.hk[code] = dict(id=hid, bd=bd_hk, kt=kt_hk, y=y, stt=stt, han_huy=d2e)
                R.add("hoc_ky", hoc_ky_id=hid, ma_hoc_ky=code, nam_hoc=ma, so_thu_tu=stt,
                      ngay_bat_dau=bd_hk, ngay_ket_thuc=kt_hk, han_huy_dang_ky=d2e,
                      tin_chi_toi_thieu=10, tin_chi_toi_da=25, trang_thai=tt)
                # Đợt 1: riêng từng khóa (BR03), khóa cũ mở trước 1 ngày; Đợt 2: chung, 2 tuần đầu học kỳ
                base = datetime.combine(bd_hk - timedelta(days=54), datetime.min.time()) + timedelta(hours=8)
                d1e = base + timedelta(days=15, hours=15, minutes=59, seconds=59)
                if code == CUR_REG:
                    base, d1e = datetime(2026, 11, 25, 8, 0, 0), datetime(2026, 12, 10, 23, 59, 59)
                cohorts = [c for c in sorted(self.cfg["cohorts"]) if 1 <= self.idx(c, code) <= 8]
                for k, coh in enumerate(cohorts):
                    did += 1
                    b = base + timedelta(days=k)
                    R.add("dot_dang_ky", dot_id=did, hoc_ky_id=hid, ten_dot=f"Đợt 1 – K{coh}", khoa_ap_dung=coh,
                          bat_dau=b, ket_thuc=d1e)
                    self.dot[(code, coh)] = dict(id=did, b=b, e=d1e)
                did += 1
                R.add("dot_dang_ky", dot_id=did, hoc_ky_id=hid, ten_dot="Đợt 2 – điều chỉnh, bổ sung (mọi khóa)",
                      khoa_ap_dung=None, bat_dau=d2b, ket_thuc=d2e)
                self.dot[(code, "D2")] = dict(id=did, b=d2b, e=d2e)

    # -------------------------------------------------- lớp hành chính & sinh viên
    def sinh_vien(self):
        R, rng, cfg = self.R, self.rng, self.cfg
        self.sv = []
        lop_id = sid = 0
        for ng in cfg["nganh"]:
            n = self.nganh[ng]
            for y in cfg["cohorts"]:
                for li in range(cfg["lop_per"]):
                    lop_id += 1
                    letter = "ABCDEFG"[li]
                    co_van = rng.choice(self.gv_khoa[n["khoa"]])
                    R.add("lop_hanh_chinh", lop_id=lop_id, ma_lop=f"{ng}-K{y % 100}{letter}",
                          ten_lop=f"{n['ten']} K{y % 100}{letter}", nganh_id=n["id"], nam_nhap_hoc=y,
                          co_van_id=co_van, si_so_toi_da=max(60, cfg["sv_per_lop"] + 6))
                    for k in range(cfg["sv_per_lop"]):
                        sid += 1
                        gioi = "Nữ" if rng.random() < (0.7 if n["khoa"] in ("NN", "KT") else 0.3) else "Nam"
                        ho_dem, ten = self.ten_nguoi(gioi)
                        ma_sv = f"{y % 100:02d}{n['id']:02d}{lop_id % 100:02d}{k + 1:04d}"
                        r = rng.random()
                        drop_sem, status = None, "DANG_HOC"
                        if r < 0.02:
                            status = "THOI_HOC"
                            cand = [s for s in SEMS if self.idx(y, s) >= 2]
                            drop_sem = rng.choice(cand) if cand else None
                        elif r < 0.04 and y <= 2025:
                            status, drop_sem = "BAO_LUU", CUR_STUDY
                        self.sv.append(dict(id=sid, ma=ma_sv, ng=ng, y=y, lop=lop_id, gioi=gioi,
                                            ho_dem=ho_dem, ten=ten, status=status, drop=drop_sem,
                                            ability=rng.gauss(0, 1), passed=set(), studied=set(), failed=[]))
        if self.mode == "demo":   # nhân vật kịch bản diễn tập
            a = next(s for s in self.sv if s["ng"] == "CNTT" and s["y"] == 2024)
            a.update(ho_dem="Nguyễn Văn", ten="An", gioi="Nam", status="DANG_HOC", drop=None, ability=0.8)
            b = next(s for s in self.sv if s["ng"] == "KTPM" and s["y"] == 2024)
            b.update(ho_dem="Trần Thị", ten="Bình", gioi="Nữ", status="DANG_HOC", drop=None, ability=-0.2,
                     force_fail={"IT2008"})
            c = next(s for s in self.sv if s["ng"] == "QTKD" and s["y"] == 2025)
            c.update(ho_dem="Lê Hoàng", ten="Cường", gioi="Nam", status="DANG_HOC", drop=None, hold_demo=True)
            self.demo_people = (a, b, c)
        else:
            self.demo_people = ()
        for s in self.sv:
            y = s["y"]
            bd = date(y - 18, 1, 1) + timedelta(days=rng.randint(0, 364))
            if rng.random() < 0.05:
                bd = bd - timedelta(days=365)
            R.add("sinh_vien", sinh_vien_id=s["id"], ma_sv=s["ma"], ho_dem=s["ho_dem"], ten=s["ten"],
                  ngay_sinh=bd, gioi_tinh=s["gioi"], email=f"{s['ma']}@sv.dkhp.edu.vn",
                  dien_thoai=self.phone() if rng.random() < 0.97 else None, lop_id=s["lop"],
                  trang_thai=s["status"], ngay_tao=datetime(y, 8, 20, 9, 0, 0) + timedelta(minutes=s["id"] % 600))
            # Hồ sơ 1–1
            tinh, mat = K.TINH[rng.choices(range(len(K.TINH)), weights=K.TINH_W)[0]]
            noi_sinh = tinh if rng.random() < 0.8 else rng.choice(K.TINH)[0]
            gt_code = ("2" if s["gioi"] == "Nam" else "3") if bd.year >= 2000 else ("0" if s["gioi"] == "Nam" else "1")
            while True:
                cccd = f"{mat}{gt_code}{bd.year % 100:02d}{rng.randint(0, 999999):06d}"
                if cccd not in self.used_cccd:
                    self.used_cccd.add(cccd)
                    break
            ho = s["ho_dem"].split()[0]
            ph_dem, ph_ten = self.ten_nguoi("Nam")
            R.add("ho_so_sinh_vien", sinh_vien_id=s["id"], so_cccd=cccd,
                  ngay_cap_cccd=date(bd.year + 16 + rng.randint(0, 2), rng.randint(1, 12), rng.randint(1, 28)),
                  noi_sinh=noi_sinh, que_quan=tinh,
                  dia_chi_thuong_tru=f"Số {rng.randint(1, 250)} đường {rng.choice(K.DUONG)}, "
                                     f"{rng.choice(['phường', 'xã'])} {rng.choice(K.PHUONG)}, {tinh}",
                  dan_toc=wpick(rng, K.DAN_TOC), ton_giao=wpick(rng, K.TON_GIAO),
                  ho_ten_phu_huynh=f"{ho} {' '.join(ph_dem.split()[1:])} {ph_ten}",
                  dien_thoai_phu_huynh=self.phone(),
                  ngay_cap_nhat=datetime(y, 9, 5, 10, 0, 0) + timedelta(minutes=s["id"] % 1440))

    # -------------------------------------------------- tài khoản
    def tai_khoan(self):
        R, rng = self.R, self.rng
        tid = 0
        self.tk_gv, self.tk_sv = {}, {}
        staff = [("admin", "QUAN_TRI", "Đỗ Minh Quân"), ("phongdaotao", "PHONG_DAO_TAO", "Phạm Thu Hà"),
                 ("pdt.tung", "PHONG_DAO_TAO", "Lê Văn Tùng")]
        for ten, vt, hoten in staff:
            tid += 1
            R.add("tai_khoan", tai_khoan_id=tid, ten_dang_nhap=ten, mat_khau_hash=BCRYPT_123456, vai_tro=vt,
                  ten_hien_thi=hoten, sinh_vien_id=None, giang_vien_id=None, trang_thai="HOAT_DONG",
                  lan_dang_nhap_cuoi=NOW - timedelta(hours=tid * 3), ngay_tao=datetime(2023, 7, 1, 8, 0, 0))
        self.TK_ADMIN, self.TK_PDT = 1, [2, 3]
        for g in self.gv:
            tid += 1
            self.tk_gv[g["id"]] = tid
            R.add("tai_khoan", tai_khoan_id=tid, ten_dang_nhap=f"gv{g['id']:04d}",
                  mat_khau_hash=BCRYPT_123456, vai_tro="GIANG_VIEN", ten_hien_thi=None, sinh_vien_id=None,
                  giang_vien_id=g["id"], trang_thai="HOAT_DONG" if g["active"] else "KHOA",
                  lan_dang_nhap_cuoi=rand_dt(rng, datetime(2026, 9, 1), NOW) if g["active"] else None,
                  ngay_tao=datetime(2023, 7, 1, 8, 0, 0))
        for s in self.sv:
            tid += 1
            self.tk_sv[s["id"]] = tid
            R.add("tai_khoan", tai_khoan_id=tid, ten_dang_nhap=s["ma"], mat_khau_hash=BCRYPT_123456,
                  vai_tro="SINH_VIEN", ten_hien_thi=None, sinh_vien_id=s["id"], giang_vien_id=None,
                  trang_thai="KHOA" if s["status"] == "THOI_HOC" else "HOAT_DONG",
                  lan_dang_nhap_cuoi=rand_dt(rng, datetime(2026, 11, 1), NOW) if s["status"] == "DANG_HOC" else None,
                  ngay_tao=datetime(s["y"], 8, 20, 9, 0, 0))
        for tk in [self.TK_ADMIN] + self.TK_PDT:
            for _ in range(5):
                self.log(work_dt(rng, datetime(2026, 11, 20), NOW), tk, "DANG_NHAP")

    # -------------------------------------------------- nhật ký & khóa đăng ký
    def log(self, t, tk, hanh_dong, bang=None, khoa=None, cu=None, moi=None, ly_do=None):
        self.audit.append((t, tk, hanh_dong, bang, None if khoa is None else str(khoa), cu, moi, ly_do,
                           f"10.10.{self.rng.randint(1, 30)}.{self.rng.randint(2, 250)}"))

    def student_holds(self):
        """Khóa đăng ký (BR04): ~3% SV. Lệnh còn hiệu lực trước đợt đăng ký 20262 => SV không đăng ký được kỳ này."""
        R, rng = self.R, self.rng
        self.hold_sv = set()
        hid = 0
        loai_w = [("HOC_PHI", 50), ("HOC_VU", 30), ("HANH_CHINH", 15), ("KY_LUAT", 5)]
        ly_do = {"HOC_PHI": "Chưa hoàn thành học phí học kỳ {hk}",
                 "HOC_VU": "Cảnh báo học vụ mức 2 sau học kỳ {hk}",
                 "HANH_CHINH": "Chưa nộp bổ sung hồ sơ nhập học (bản sao CCCD, học bạ)",
                 "KY_LUAT": "Đình chỉ đăng ký 1 học kỳ theo quyết định kỷ luật"}
        cands = [s for s in self.sv if s["status"] == "DANG_HOC" and s["y"] <= 2025]
        chosen = [s for s in cands if rng.random() < 0.03]
        if self.mode == "demo":
            others = [s for s in cands if not s.get("hold_demo") and s not in self.demo_people]
            chosen = [s for s in self.sv if s.get("hold_demo")] + others[:1]
        for k, s in enumerate(chosen):
            hid += 1
            loai = "HOC_PHI" if s.get("hold_demo") else wpick(rng, loai_w)
            active = bool(s.get("hold_demo")) or (self.mode != "demo" and rng.random() < 0.45)
            tk_tao = rng.choice(self.TK_PDT)
            if active:
                bd = work_dt(rng, datetime(2026, 10, 15, 8), datetime(2026, 11, 20, 17))
                kt = None if rng.random() < 0.7 else datetime(2027, 1, 31, 23, 59, 59)
                go_t, go_tk = None, None
                self.hold_sv.add(s["id"])
                hk_txt = "20261"
            else:
                # đặt giữa kỳ, ngoài mọi cửa sổ đăng ký để dữ liệu nhất quán với BR04
                sem = rng.choice([x for x in SEMS[:6] if self.idx(s["y"], x) >= 1] or ["20252"])
                bd = datetime.combine(self.hk[sem]["bd"], datetime.min.time()) + timedelta(days=rng.randint(20, 60), hours=9)
                kt = None
                go_t, go_tk = bd + timedelta(days=rng.randint(3, 25), hours=rng.randint(0, 6)), rng.choice(self.TK_PDT)
                hk_txt = sem
            R.add("student_holds", hold_id=hid, sinh_vien_id=s["id"], loai_khoa=loai,
                  ly_do=ly_do[loai].format(hk=hk_txt), bat_dau=bd, ket_thuc=kt, nguoi_tao_id=tk_tao,
                  thoi_gian_go=go_t, nguoi_go_id=go_tk)
            self.log(bd, tk_tao, "KHOA_DANG_KY", "student_holds", hid, None,
                     f'{{"sinh_vien_id": {s["id"]}, "loai_khoa": "{loai}"}}', ly_do[loai].format(hk=hk_txt))
            if go_t:
                self.log(go_t, go_tk, "GO_KHOA_DANG_KY", "student_holds", hid, None, None, "Đã hoàn thành nghĩa vụ")

    # -------------------------------------------------- mô phỏng từng học kỳ
    def active_in(self, s, sem):
        if self.idx(s["y"], sem) < 1:
            return False
        if s["drop"] and SEMS.index(sem) >= SEMS.index(s["drop"]):
            return False
        return True

    def mo_phong(self):
        rng = self.rng
        self.lhp_id = 0
        self.dk_id = 0
        self.full_classes = []
        for sem in SEMS:
            # 1) nhu cầu theo CTĐT
            want = {}
            for s in self.sv:
                if not self.active_in(s, sem):
                    continue
                k = self.idx(s["y"], sem)
                if k > 8:
                    continue
                lst = []
                for code in self.ctdt[s["ng"]][k]:
                    if self.hp[code]["elective"]:
                        if rng.random() < 0.6:
                            lst.append(code)
                    else:
                        lst.append(code)
                want[s["id"]] = lst
            demand = defaultdict(int)
            for lst in want.values():
                for c in lst:
                    demand[c] += 1
            # học lại: học phần đã trượt, nếu kỳ này có mở
            for s in self.sv:
                if s["id"] not in want or not s["failed"]:
                    continue
                tc = sum(self.hp[c]["tc"] for c in want[s["id"]])
                retake = []
                for c in list(s["failed"]):
                    if c in demand and c not in want[s["id"]] and tc + self.hp[c]["tc"] <= 25 and len(retake) < 2:
                        retake.append(c)
                        tc += self.hp[c]["tc"]
                for c in retake:
                    s["failed"].remove(c)
                    want[s["id"]].append(c)
                    demand[c] += 1
            # kỳ đang mở đăng ký: mới ~72% SV đăng ký xong; SV đang bị khóa thì không đăng ký được
            if sem == CUR_REG:
                forced = {p["id"] for p in self.demo_people if not p.get("hold_demo")}
                for sid in list(want):
                    if sid in self.hold_sv:          # BR04
                        want[sid] = []
                    elif sid not in forced and rng.random() > 0.72:
                        want[sid] = []
            # 2) mở lớp + xếp lịch
            neighbors = defaultdict(set)
            for lst in want.values():
                for a in lst:
                    neighbors[a].update(lst)
            groups = self.mo_lop(sem, demand, neighbors)
            # 3) sinh viên chọn nhóm lớp
            self.dang_ky(sem, want, groups)

    def mo_lop(self, sem, demand, neighbors):
        R, rng = self.R, self.rng
        hk = self.hk[sem]
        slack = 1.30 if sem == CUR_REG else 1.08
        slot_courses = defaultdict(set)
        room_busy, gv_busy = set(), set()
        gv_load = defaultdict(int)
        groups = defaultdict(list)
        status = "KET_THUC" if sem < CUR_STUDY else ("DANG_HOC" if sem == CUR_STUDY else "MO_DANG_KY")
        for code in sorted(demand, key=lambda c: -demand[c]):
            c = self.hp[code]
            if c["khoi"] == "TOT_NGHIEP":
                caps = [30, 40]
            elif c["code"][:2] in ("EL", "CN", "FL") or c["lab"]:
                caps = [40, 45, 50]
            else:
                caps = [50, 60, 70, 80]
            need = math.ceil(demand[code] * slack)
            sizes = []
            while need > 0:
                cap = rng.choice(caps)
                sizes.append(cap)
                need -= cap
            if c["khoi"] == "TOT_NGHIEP":
                sessions = [(2, "LY_THUYET", 1, 15)]
            elif c["lab"]:
                sessions = [(3 if c["tc"] >= 3 else 2, "LY_THUYET", 1, 15), (3, "THUC_HANH", 4, 15)]
            else:
                sessions = [(3 if c["tc"] >= 3 else 2, "LY_THUYET", 1, 15)]
            for nhom, cap in enumerate(sizes, 1):
                gid, plan = self.xep_lich(code, c, cap, sessions, neighbors, slot_courses, room_busy, gv_busy, gv_load)
                self.lhp_id += 1
                gv_load[gid] += 1
                toi_thieu = 15 if demand[code] >= 15 else 5
                pub = None
                if sem < CUR_STUDY:   # UC17: giảng viên công bố điểm sau khi kết thúc kỳ
                    pub = datetime.combine(hk["kt"] + timedelta(days=rng.randint(10, 25)), datetime.min.time()) \
                        + timedelta(hours=rng.randint(9, 16), minutes=rng.randint(0, 59))
                R.add("lop_hoc_phan", lop_hp_id=self.lhp_id, ma_lop_hp=f"{code}-{sem}-{nhom:02d}",
                      hoc_phan_id=c["id"], hoc_ky_id=hk["id"], nhom=nhom, giang_vien_id=gid,
                      si_so_toi_da=cap, si_so_toi_thieu=min(toi_thieu, cap), si_so_hien_tai=0, trang_thai=status,
                      diem_cong_bo_luc=pub,
                      ngay_tao=datetime.combine(hk["bd"] - timedelta(days=70), datetime.min.time()) + timedelta(hours=8)
                      if sem != CUR_REG else datetime(2026, 11, 10, 8, 0, 0))
                for b, (slot, room, so_tiet, tbd, tkt) in enumerate(plan, 1):
                    R.add("lich_hoc", lop_hp_id=self.lhp_id, buoi_so=b, thu=slot[0], tiet_bat_dau=CA_TIET[slot[1]],
                          so_tiet=so_tiet, phong_id=room, tuan_bat_dau=tbd, tuan_ket_thuc=tkt)
                groups[code].append(dict(id=self.lhp_id, cap=cap, n=0, slots={p[0] for p in plan},
                                         row=R.count("lop_hoc_phan") - 1, pub=pub, gv_tk=self.tk_gv[gid],
                                         has_qt=rng.random() < 0.7,
                                         qt_time=work_dt(rng, datetime(2026, 10, 20, 8), datetime(2026, 11, 28, 17))))
        return groups

    def xep_lich(self, code, c, cap, sessions, neighbors, slot_courses, room_busy, gv_busy, gv_load):
        rng = self.rng
        cands = list(self.gv_by_bm[c["bm"]]) or list(self.gv_khoa[self.bm_khoa[c["bm"]]])
        cands.sort(key=lambda g: (gv_load[g], rng.random()))
        backup = [g for g in self.gv_khoa[self.bm_khoa[c["bm"]]] if g not in cands]
        backup.sort(key=lambda g: (gv_load[g], rng.random()))

        def penalty(slot):
            p = 10 * len(neighbors[code] & slot_courses[slot]) + (4 if slot[1] == 3 else 0)
            if code in slot_courses[slot]:
                p += 6
            return p + rng.random()

        def find_room(slot, loai, cap_need):
            rooms = [r for r in self.rooms if r["loai"] == loai and r["cap"] >= cap_need and (r["id"], slot) not in room_busy]
            if not rooms:
                rooms = [r for r in self.rooms if r["cap"] >= cap_need and (r["id"], slot) not in room_busy]
            if not rooms:
                return None
            return min(rooms, key=lambda r: (r["cap"], r["id"]))["id"]

        order = sorted(SLOTS, key=penalty)
        for gid in cands + backup:
            plan, used = [], set()
            ok = True
            for so_tiet, loai, tbd, tkt in sessions:
                found = False
                for slot in order:
                    if slot in used or (gid, slot) in gv_busy:
                        continue
                    room = find_room(slot, loai, cap)
                    if room is None:
                        continue
                    plan.append((slot, room, so_tiet, tbd, tkt))
                    used.add(slot)
                    found = True
                    break
                if not found:
                    ok = False
                    break
            if ok:
                for slot, room, *_ in plan:
                    room_busy.add((room, slot))
                    gv_busy.add((gid, slot))
                    slot_courses[slot].add(code)
                return gid, plan
        raise RuntimeError(f"Không xếp được lịch cho {code}")

    def dang_ky(self, sem, want, groups):
        R, rng = self.R, self.rng
        completed = sem < CUR_STUDY
        sv_by_id = {s["id"]: s for s in self.sv}
        d2 = self.dot[(sem, "D2")]
        for sid, lst in want.items():
            if not lst:
                continue
            s = sv_by_id[sid]
            d1 = self.dot[(sem, s["y"])]
            busy = set()
            lst = sorted(lst, key=lambda c: len(groups[c]))
            for code in lst:
                gs = [g for g in groups[code] if g["n"] < g["cap"]]
                if not gs:
                    continue
                free = [g for g in gs if not (g["slots"] & busy)]          # BR09: tránh trùng lịch
                g = min(free or gs, key=lambda g: (g["n"] / g["cap"], g["id"]))
                g["n"] += 1
                busy |= g["slots"]
                self.dk_id += 1
                # thời điểm đăng ký: đợt 1 của khóa mình (BR03) hoặc đợt 2 chung
                if sem == CUR_REG:
                    dot, t = d1, rand_dt(rng, d1["b"], datetime(2026, 11, 30, 11, 0, 0))
                elif rng.random() < 0.88:
                    dot, t = d1, rand_dt(rng, d1["b"], d1["e"])
                else:
                    dot, t = d2, rand_dt(rng, d2["b"], d2["e"] - timedelta(days=2))
                trang_thai, huy, ly_do = "DA_DANG_KY", None, None
                p_huy = 0.03 if sem != CUR_REG else 0.02
                is_forced = s.get("force_fail") and code in s["force_fail"]
                if rng.random() < p_huy and not is_forced and s not in self.demo_people:
                    trang_thai = "DA_HUY"   # BR11: hủy trước hạn hủy, khi lớp chưa có điểm
                    end = min(self.hk[sem]["han_huy"], NOW)
                    huy = rand_dt(rng, t + timedelta(minutes=5), max(end, t + timedelta(minutes=6)))
                    ly_do = rng.choice(K.LY_DO_HUY)
                    g["n"] -= 1
                idem = None
                if sem == CUR_REG:
                    idem = "%08x-%04x-4%03x-%04x-%012x" % (rng.getrandbits(32), rng.getrandbits(16), rng.getrandbits(12),
                                                           0x8000 | rng.getrandbits(14), rng.getrandbits(48))
                R.add("dang_ky", dang_ky_id=self.dk_id, sinh_vien_id=sid, lop_hp_id=g["id"], dot_id=dot["id"],
                      thoi_gian_dang_ky=t, trang_thai=trang_thai, thoi_gian_huy=huy, ly_do_huy=ly_do,
                      idempotency_key=idem)
                tk = self.tk_sv[sid]
                if sem == CUR_REG:
                    self.log(t, tk, "DANG_KY", "dang_ky", self.dk_id, None,
                             f'{{"lop_hp_id": {g["id"]}, "idempotency_key": "{idem}"}}')
                if trang_thai == "DA_HUY":
                    self.log(huy, tk, "HUY_DANG_KY", "dang_ky", self.dk_id, '{"trang_thai": "DA_DANG_KY"}',
                             '{"trang_thai": "DA_HUY"}', ly_do)
                    continue
                self.ket_qua(s, sem, code, completed, g)
        # Kỳ đang mở: vài lớp đã đầy -> khóa đăng ký lớp
        if sem == CUR_REG:
            all_g = [g for gs in groups.values() for g in gs if g["n"] >= (5 if self.mode == "demo" else 15)]
            if self.mode == "demo":
                pick = sorted(all_g, key=lambda g: -g["n"])[:1]
            else:
                pick = rng.sample(all_g, min(max(1, len(all_g) // 40), len(all_g)))
            cols = R.cols["lop_hoc_phan"]
            for g in pick:
                toi_thieu = R.data["lop_hoc_phan"][g["row"]][cols.index("si_so_toi_thieu")]
                self.patch(g["row"], si_so_toi_da=g["n"], trang_thai="DA_KHOA_DK", si_so_toi_thieu=min(toi_thieu, g["n"]))
                self.full_classes.append(g["id"])
        # Bộ đếm sĩ số (BR08) + nhật ký công bố điểm
        for gs in groups.values():
            for g in gs:
                self.patch(g["row"], si_so_hien_tai=g["n"])
                if g["pub"]:
                    self.log(g["pub"], g["gv_tk"], "CONG_BO_DIEM", "lop_hoc_phan", g["id"], None,
                             f'{{"diem_cong_bo_luc": "{g["pub"]:%Y-%m-%d %H:%M:%S}"}}')
        if sem < CUR_STUDY:
            self.log(datetime.combine(self.hk[sem]["kt"] + timedelta(days=35), datetime.min.time()) + timedelta(hours=9),
                     self.TK_ADMIN, "CHOT_HOC_KY", "hoc_ky", self.hk[sem]["id"], '{"trang_thai": "DANG_HOC"}',
                     '{"trang_thai": "DA_CHOT"}')

    def patch(self, row_idx, **kw):
        R = self.R
        row = list(R.data["lop_hoc_phan"][row_idx])
        cols = R.cols["lop_hoc_phan"]
        for k, v in kw.items():
            row[cols.index(k)] = v
        R.data["lop_hoc_phan"][row_idx] = tuple(row)

    def ket_qua(self, s, sem, code, completed, g):
        R, rng = self.R, self.rng
        c = self.hp[code]
        if sem == CUR_REG:
            return
        base = 6.7 + 1.15 * s["ability"] + rng.gauss(0, 1.25)
        qt = round(clamp(base + rng.gauss(0.6, 0.7)) * 4) / 4
        if not completed:  # học kỳ đang học: ~70% lớp đã có điểm quá trình, chưa công bố
            if g["has_qt"]:
                R.add("ket_qua_hoc_tap", dang_ky_id=self.dk_id, diem_qua_trinh=qt, diem_thi=None, lan_thi=1,
                      nguoi_nhap_id=g["gv_tk"], ngay_nhap_diem=g["qt_time"] + timedelta(minutes=rng.randint(0, 90)),
                      ghi_chu="Chưa thi kết thúc học phần")
            return
        thi = round(clamp(base + rng.gauss(-0.3, 1.3)) * 2) / 2
        ghi_chu, lan = None, 1
        if rng.random() < 0.008:
            thi, ghi_chu = 0.0, "Vắng thi không phép"
        if s.get("force_fail") and code in s["force_fail"]:
            qt, thi, ghi_chu = 3.5, 2.0, None
        tk = tong_ket(qt, thi, c["w"])
        if 3.0 <= tk < 4.0 and rng.random() < 0.35 and ghi_chu is None and not s.get("force_fail"):
            thi = min(10.0, thi + 2.0)   # đạt sau khi thi lại
            lan, ghi_chu = 2, "Đạt sau thi lại"
            tk = tong_ket(qt, thi, c["w"])
        nguoi, ngay = g["gv_tk"], g["pub"] - timedelta(hours=rng.randint(2, 72))
        if rng.random() < 0.003 and thi >= 1.0 and not s.get("force_fail"):
            # BR14: sửa điểm sau công bố — qua phòng đào tạo, có lý do, ghi audit_logs
            nguoi = rng.choice(self.TK_PDT)
            ngay = g["pub"] + timedelta(days=rng.randint(3, 15), hours=rng.randint(1, 6))
            cu = thi - 1.0
            ly = rng.choice(["Phúc khảo bài thi", "Giảng viên nhập nhầm điểm", "Cộng sót điểm câu hỏi phụ"])
            self.log(ngay, nguoi, "SUA_DIEM_SAU_CONG_BO", "ket_qua_hoc_tap", self.dk_id,
                     f'{{"diem_thi": {cu:.2f}}}', f'{{"diem_thi": {thi:.2f}}}', ly)
            ghi_chu = ly
        R.add("ket_qua_hoc_tap", dang_ky_id=self.dk_id, diem_qua_trinh=qt, diem_thi=thi, lan_thi=lan,
              nguoi_nhap_id=nguoi, ngay_nhap_diem=ngay, ghi_chu=ghi_chu)
        s["studied"].add(code)
        if tk >= 4.0:
            s["passed"].add(code)
        else:
            s["failed"].append(code)

    # -------------------------------------------------- xuất SQL
    def run(self):
        self.to_chuc()
        self.hoc_phan()
        self.thoi_gian()
        self.sinh_vien()
        self.tai_khoan()
        self.student_holds()
        self.mo_phong()
        self.audit.sort(key=lambda a: (a[0], a[2]))
        for i, (t, tk, hd, bang, khoa, cu, moi, ly, ip) in enumerate(self.audit, 1):
            self.R.add("audit_logs", audit_id=i, thoi_gian=t, tai_khoan_id=tk, hanh_dong=hd, bang_tac_dong=bang,
                       khoa_ban_ghi=khoa, du_lieu_cu=cu, du_lieu_moi=moi, ly_do=ly, dia_chi_ip=ip)
        return self.R

    def write(self):
        R = self.run()
        cfg = self.cfg
        n_dk = R.count("dang_ky")
        assert n_dk >= cfg["min_dk"], f"Chỉ có {n_dk} lượt đăng ký < {cfg['min_dk']}"
        path = os.path.join(SEED_DIR, cfg["file"])
        order = [t.name for t in TABLES]
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(self.header(n_dk))
            for t in order:
                rows = R.data.get(t, [])
                if not rows:
                    continue
                cols = R.cols[t]
                f.write(f"\n-- {t}: {len(rows):,} dòng\n".replace(",", "."))
                for i in range(0, len(rows), 1000):
                    chunk = rows[i:i + 1000]
                    f.write(f"INSERT INTO {t} ({', '.join(cols)}) VALUES\n")
                    f.write(",\n".join("(" + ",".join(q(v) for v in r) + ")" for r in chunk))
                    f.write(";\n")
            f.write(self.footer())
        print(f"{cfg['file']}: {n_dk:,} lượt đăng ký, {len(self.sv):,} SV, "
              f"{R.count('lop_hoc_phan'):,} lớp HP, {R.count('ket_qua_hoc_tap'):,} kết quả, "
              f"{R.count('audit_logs'):,} nhật ký, {os.path.getsize(path) / 1e6:.1f} MB")
        return path

    def header(self, n_dk):
        cfg = self.cfg
        lines = [
            "-- =============================================================================",
            f"-- {cfg['file']} — {cfg['title']}",
            "-- CSDL: Hệ thống Đăng ký Học phần (dang_ky_hoc_phan, đề tài DT04) — dữ liệu tiếng Việt có dấu, utf8mb4",
            "-- Chạy SAU 01_create_tables_mysql.sql:",
            f"--   mysql -u root -p --default-character-set=utf8mb4 dang_ky_hoc_phan < database/seed/{cfg['file']}",
            "-- File được sinh bởi database/seed/generator/gen_seed.py (random seed cố định).",
            "-- Mỗi bộ seed tự xóa dữ liệu cũ của 20 bảng rồi nạp lại => các bộ độc lập nhau.",
            f"-- Số lượt đăng ký (bảng dang_ky): {n_dk:,}".replace(",", "."),
            "-- Mốc thời gian giả lập: 30/11/2026 — HK 20261 đang học, HK 20262 đang mở đăng ký.",
            "-- Mật khẩu mọi tài khoản: 123456 (đã băm bcrypt).",
        ]
        if self.mode == "demo":
            a, b, c = self.demo_people
            lines += [
                "-- KỊCH BẢN DIỄN TẬP:",
                f"--   (1) SV {a['ma']} – {a['ho_dem']} {a['ten']} (CNTT-K24A): xem thời khóa biểu HK 20261 (Q02).",
                f"--   (2) SV {b['ma']} – {b['ho_dem']} {b['ten']} (KTPM-K24A): trượt IT2008 Lập trình web ở HK 20252",
                "--       nhưng vẫn đăng ký SE3204 (tiên quyết IT2008) ở HK 20262 => Q06 phát hiện vi phạm.",
                "--   (3) HK 20262 có lớp học phần đã đầy chỗ (DA_KHOA_DK) => Q01 hiển thị 'Đã đầy'.",
                f"--   (4) SV {c['ma']} – {c['ho_dem']} {c['ten']} (QTKD-K25A): đang bị khóa đăng ký (student_holds,",
                "--       loại HOC_PHI) nên chưa có lượt đăng ký nào ở HK 20262 (BR04).",
                "--   (5) Có lượt đăng ký bị hủy kèm lý do trước hạn hủy (BR11); HK 20262 có idempotency_key (BR16).",
                "--   (6) Q20: xếp hạng GPA trong từng lớp hành chính (chỉ tính điểm đã công bố).",
                "--   (7) audit_logs: đăng ký/hủy, công bố điểm, sửa điểm sau công bố có lý do (BR14), khóa/gỡ khóa.",
            ]
        lines += ["-- =============================================================================", "",
                  "SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;",
                  "USE dang_ky_hoc_phan;",
                  "SET @old_uc = @@unique_checks; SET unique_checks = 0;",
                  "-- Chế độ nạp hàng loạt: trigger (database/programmability/triggers.sql) bỏ qua kiểm tra,",
                  "-- audit và bộ đếm sĩ số vì dữ liệu nạp vào đã nhất quán sẵn. Tắt lại ở cuối file.",
                  "SET @ctx_nap_du_lieu = 1;",
                  "",
                  "-- Xóa dữ liệu cũ (thứ tự ngược phụ thuộc)",
                  "SET FOREIGN_KEY_CHECKS = 0;"]
        lines += [f"TRUNCATE TABLE {t.name};" for t in reversed(TABLES)]
        lines += ["SET FOREIGN_KEY_CHECKS = 1;", "", "START TRANSACTION;", ""]
        return "\n".join(lines) + "\n"

    def footer(self):
        parts = [f"SELECT '{t.name}' AS bang, COUNT(*) AS so_dong FROM {t.name}" for t in TABLES]
        return ("\nCOMMIT;\nSET unique_checks = @old_uc;\nSET @ctx_nap_du_lieu = NULL;\n\n-- Kiểm tra số dòng từng bảng\n" +
                "\nUNION ALL ".join(parts) + ";\n")


def main():
    modes = sys.argv[1:] or ["all"]
    if modes == ["all"]:
        modes = ["demo", "10k", "100k"]
    for m in modes:
        Gen(m).write()


if __name__ == "__main__":
    main()
