import json
import sqlite3
from datetime import date, datetime

import pytest

from database.connection import SCHEMA_PATH
from services import pendaftaran_service as ps

MERCHANT, DRIVER, CUSTOMER = 1, 2, 3
TANGGAL = date(2027, 1, 5)  # di dalam periode Q1
FORM_DRIVER = {
    "tanggal_lahir": "1995-04-12",
    "no_hp": "081234567802",
    "no_sim": "1234-5678-9012",
    "sim_berlaku_sampai": "2029-01-01",
    "plat_nomor": "B 1234 KJA",
    "stnk_berlaku_sampai": "2028-06-30",
    "tahun_motor": 2022,
    "setuju_sk": True,
}
FORM_MERCHANT = {
    "nama_usaha": "Warung Bu Sari",
    "jenis_usaha": "makanan",
    "alamat": "Jl. Kenanga No. 12, Gambir",
    "lat": -6.1754,
    "lng": 106.8272,
    "jam_buka": "08:00",
    "jam_tutup": "21:00",
    "nib": "1234567890123",
    "pernyataan_keamanan_pangan": True,
    "no_hp": "081234567801",
    "setuju_sk": True,
}


@pytest.fixture
def db():
    conn = sqlite3.connect(":memory:")
    conn.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    for uid, role in [
        (MERCHANT, "merchant"),
        (DRIVER, "driver"),
        (CUSTOMER, "customer"),
    ]:
        conn.execute(
            "INSERT INTO users (id, nama, email, password_hash, role) "
            "VALUES (?, 'X', ?, 'h', ?)",
            (uid, f"{uid}@x.id", role),
        )
    yield conn
    conn.close()


@pytest.fixture
def pada(monkeypatch):
    """Atur 'sekarang' untuk pendaftaran_service: pada('2027-01-05')."""

    def atur(tanggal: str):
        waktu = datetime.fromisoformat(f"{tanggal}T10:00:00")
        monkeypatch.setattr(ps, "_sekarang", lambda: waktu)

    return atur


# ---------- periode (B1, B6) ----------


@pytest.mark.parametrize(
    "tanggal, buka, kuartal, tutup, berikutnya",
    [
        ("2027-01-01", True, "2027-Q1", "2027-01-14", "2027-04-01"),
        ("2027-01-14", True, "2027-Q1", "2027-01-14", "2027-04-01"),
        ("2027-01-15", False, "2027-Q1", "2027-01-14", "2027-04-01"),
        ("2027-03-31", False, "2027-Q1", "2027-01-14", "2027-04-01"),
        ("2027-04-01", True, "2027-Q2", "2027-04-14", "2027-07-01"),
        ("2027-07-14", True, "2027-Q3", "2027-07-14", "2027-10-01"),
        ("2027-10-15", False, "2027-Q4", "2027-10-14", "2028-01-01"),
        ("2026-12-31", False, "2026-Q4", "2026-10-14", "2027-01-01"),
        ("2028-02-29", False, "2028-Q1", "2028-01-14", "2028-04-01"),
    ],
)
def test_periode_pendaftaran_14_hari_awal_kuartal(
    tanggal, buka, kuartal, tutup, berikutnya
):
    assert ps.periode_pendaftaran(date.fromisoformat(tanggal)) == {
        "buka": buka,
        "kuartal": kuartal,
        "tutup": date.fromisoformat(tutup),
        "buka_berikutnya": date.fromisoformat(berikutnya),
    }


def test_periode_default_hari_ini(pada):
    pada("2027-04-03")
    assert ps.periode_pendaftaran()["kuartal"] == "2027-Q2"


# ---------- penilaian driver (B2, B7) ----------


def test_form_driver_lengkap_lolos():
    assert ps.nilai_driver(FORM_DRIVER, TANGGAL) == []


@pytest.mark.parametrize(
    "kunci, nilai, alasan",
    [
        ("tanggal_lahir", "2010-01-06", "Usia minimal 17 tahun"),  # besok 17 tahun
        ("tanggal_lahir", "2010-01-05", None),  # tepat 17 tahun hari ini
        ("tanggal_lahir", "05-01-1995", "Tanggal lahir tidak valid"),
        ("tanggal_lahir", None, "Tanggal lahir tidak valid"),
        ("no_hp", "081234567", "Nomor HP tidak valid"),  # 9 digit
        ("no_hp", "0712345678", "Nomor HP tidak valid"),  # bukan nomor seluler
        ("no_hp", 81234567802, "Nomor HP tidak valid"),  # bukan teks
        ("no_hp", "+6281234567890", None),
        ("no_hp", "0812-3456-7890", None),
        ("no_hp", "0812345678", None),  # 10 digit
        ("no_hp", "08123456789012", "Nomor HP tidak valid"),  # 14 digit
        ("no_sim", "12345678901", "Nomor SIM C tidak valid"),  # 11 digit
        ("no_sim", "", "Nomor SIM C tidak valid"),
        ("no_sim", "1234 5678 9012 3456", None),  # 16 digit
        ("sim_berlaku_sampai", "2027-01-04", "SIM C sudah tidak berlaku"),
        ("sim_berlaku_sampai", "2027-01-05", None),  # masih berlaku hari ini
        ("sim_berlaku_sampai", "kapan-kapan", "SIM C sudah tidak berlaku"),
        ("plat_nomor", "b 1234 kja", None),
        ("plat_nomor", "B1234KJA", None),
        ("plat_nomor", "AB 12", None),
        ("plat_nomor", "  B  1234   KJA ", None),
        ("plat_nomor", "1234 B", "Plat nomor tidak valid"),
        ("plat_nomor", "BCD 1 A", "Plat nomor tidak valid"),
        ("plat_nomor", "B 12345 A", "Plat nomor tidak valid"),
        ("plat_nomor", None, "Plat nomor tidak valid"),
        ("stnk_berlaku_sampai", "2026-12-31", "STNK sudah tidak berlaku"),
        ("tahun_motor", 2012, None),  # tepat 15 tahun
        ("tahun_motor", 2011, "Usia motor lebih dari 15 tahun"),
        ("tahun_motor", 2028, "Tahun motor tidak valid"),
        ("tahun_motor", "2020", "Tahun motor tidak valid"),
        ("tahun_motor", True, "Tahun motor tidak valid"),
        ("setuju_sk", False, "Syarat dan ketentuan driver belum disetujui"),
        ("setuju_sk", "true", "Syarat dan ketentuan driver belum disetujui"),
    ],
)
def test_nilai_driver_per_parameter(kunci, nilai, alasan):
    hasil = ps.nilai_driver({**FORM_DRIVER, kunci: nilai}, TANGGAL)
    assert hasil == ([] if alasan is None else [alasan])


def test_form_driver_kosong_semua_alasan_sekaligus():
    assert ps.nilai_driver({}, TANGGAL) == [
        "Tanggal lahir tidak valid",
        "Nomor HP tidak valid",
        "Nomor SIM C tidak valid",
        "SIM C sudah tidak berlaku",
        "Plat nomor tidak valid",
        "STNK sudah tidak berlaku",
        "Tahun motor tidak valid",
        "Syarat dan ketentuan driver belum disetujui",
    ]


# ---------- penilaian merchant (B3, B7) ----------


def test_form_merchant_lengkap_lolos():
    assert ps.nilai_merchant(FORM_MERCHANT) == []


@pytest.mark.parametrize(
    "kunci, nilai, alasan",
    [
        ("nama_usaha", "   ", "Nama usaha wajib diisi"),
        ("jenis_usaha", "pakaian", "Jenis usaha harus makanan dan/atau minuman"),
        ("jenis_usaha", "minuman", None),
        ("jenis_usaha", "makanan dan minuman", None),
        ("alamat", "", "Alamat toko wajib diisi"),
        ("lat", None, "Lokasi toko di peta wajib diisi"),
        ("lat", 91, "Lokasi toko di peta wajib diisi"),
        ("lat", True, "Lokasi toko di peta wajib diisi"),
        ("lng", "106.8", "Lokasi toko di peta wajib diisi"),
        ("lng", -181, "Lokasi toko di peta wajib diisi"),
        ("jam_buka", "8:00", "Jam operasional tidak valid"),
        ("jam_tutup", "24:00", "Jam operasional tidak valid"),
        ("jam_tutup", "08:00", "Jam operasional tidak valid"),  # sama dengan buka
        ("jam_buka", "18:00", None),  # 18:00-21:00
        ("nib", "", None),  # NIB opsional
        ("nib", None, None),
        ("nib", "1234-5678-90123", None),
        ("nib", "123456789012", "NIB harus 13 digit"),
        ("nib", 1234567890123, "NIB harus 13 digit"),  # bukan teks
        (
            "pernyataan_keamanan_pangan",
            False,
            "Pernyataan keamanan pangan belum disetujui",
        ),
        ("no_hp", "12345", "Nomor HP tidak valid"),
        ("setuju_sk", None, "Syarat dan ketentuan merchant belum disetujui"),
        ("setuju_sk", "true", "Syarat dan ketentuan merchant belum disetujui"),
        (
            "pernyataan_keamanan_pangan",
            "ya",  # harus centang (true), bukan teks
            "Pernyataan keamanan pangan belum disetujui",
        ),
    ],
)
def test_nilai_merchant_per_parameter(kunci, nilai, alasan):
    hasil = ps.nilai_merchant({**FORM_MERCHANT, kunci: nilai})
    assert hasil == ([] if alasan is None else [alasan])


def test_merchant_buka_melewati_tengah_malam_sah():
    form = {**FORM_MERCHANT, "jam_buka": "18:00", "jam_tutup": "02:00"}
    assert ps.nilai_merchant(form) == []


def test_form_merchant_kosong_semua_alasan_sekaligus():
    assert len(ps.nilai_merchant({})) == 8  # semua kecuali NIB yang opsional


# ---------- pengajuan dan status akun (B4, B5, B6) ----------


def jumlah_pendaftaran(conn):
    return conn.execute("SELECT COUNT(*) FROM pendaftaran").fetchone()[0]


def test_driver_ditolak_baru_bisa_mengajukan_lagi_kuartal_berikutnya(db, pada):
    assert ps.status_akun(DRIVER, db) == "belum_mendaftar"

    pada("2027-01-05")
    sim_mati = {**FORM_DRIVER, "sim_berlaku_sampai": "2026-12-01"}
    assert ps.ajukan_pendaftaran(DRIVER, sim_mati, db) == {
        "status": "ditolak",
        "alasan": ["SIM C sudah tidak berlaku"],
        "kuartal": "2027-Q1",
    }
    assert ps.status_akun(DRIVER, db) == "ditolak"

    pada("2027-01-10")  # masih periode Q1
    with pytest.raises(ValueError, match="2027-04-01"):
        ps.ajukan_pendaftaran(DRIVER, FORM_DRIVER, db)
    assert jumlah_pendaftaran(db) == 1

    pada("2027-04-01")
    assert ps.ajukan_pendaftaran(DRIVER, FORM_DRIVER, db)["status"] == "diterima"
    assert ps.status_akun(DRIVER, db) == "aktif"

    pada("2027-07-01")
    with pytest.raises(ValueError, match="sudah diterima"):
        ps.ajukan_pendaftaran(DRIVER, FORM_DRIVER, db)


@pytest.mark.parametrize("tanggal", ["2027-01-15", "2027-03-31"])
def test_pengajuan_di_luar_periode_ditolak_tanpa_menyimpan(db, pada, tanggal):
    pada(tanggal)
    with pytest.raises(ValueError, match="dibuka 2027-04-01"):
        ps.ajukan_pendaftaran(MERCHANT, FORM_MERCHANT, db)
    assert jumlah_pendaftaran(db) == 0


def test_merchant_diterima_dan_isi_form_tersimpan(db, pada):
    pada("2027-01-14")
    hasil = ps.ajukan_pendaftaran(MERCHANT, FORM_MERCHANT, db)

    assert hasil == {"status": "diterima", "alasan": [], "kuartal": "2027-Q1"}
    row = db.execute(
        "SELECT role_diajukan, data, waktu FROM pendaftaran WHERE user_id = ?",
        (MERCHANT,),
    ).fetchone()
    assert (row[0], json.loads(row[1]), row[2]) == (
        "merchant",
        FORM_MERCHANT,
        "2027-01-14T10:00:00",
    )
    assert ps.status_akun(MERCHANT, db) == "aktif"


def test_form_dinilai_sesuai_role_akun(db, pada):
    pada("2027-01-05")
    hasil = ps.ajukan_pendaftaran(DRIVER, FORM_MERCHANT, db)  # form salah jenis
    assert hasil["status"] == "ditolak"
    assert "Plat nomor tidak valid" in hasil["alasan"]


@pytest.mark.parametrize("user_id", [CUSTOMER, 99])
def test_customer_atau_akun_tidak_ada_tidak_bisa_mendaftar(db, pada, user_id):
    pada("2027-01-05")
    with pytest.raises(ValueError, match="merchant atau driver"):
        ps.ajukan_pendaftaran(user_id, FORM_DRIVER, db)
    assert jumlah_pendaftaran(db) == 0


def test_status_akun_customer_selalu_aktif_dan_akun_tidak_ada(db):
    assert ps.status_akun(CUSTOMER, db) == "aktif"
    with pytest.raises(ValueError, match="tidak ditemukan"):
        ps.status_akun(99, db)
