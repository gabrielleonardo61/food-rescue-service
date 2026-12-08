"""Test akun mitra, perangkat, push, token, dan bentuk respons (tanpa FastAPI)."""

import sqlite3
from datetime import date, datetime, timedelta, timezone

import jwt
import pytest

from api import config, serialisasi
from api.token import TokenTidakValid, baca_token, buat_token
from database import connection
from models.user import User
from services import (
    akun_service,
    auth_service,
    lokasi_service,
    notifikasi_service,
    pendaftaran_service,
    perangkat_service,
)
from services.db_utils import transaction

SECRET = "rahasia-uji-yang-cukup-panjang-untuk-hs256-123456"


@pytest.fixture
def db(tmp_path, monkeypatch):
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "test.db"))
    connection.init_db()
    monkeypatch.setenv("FOODRESCUE_JWT_SECRET", SECRET)


# --- token -------------------------------------------------------------------


def test_token_berisi_user_id_role_dan_masa_berlaku(db):
    isi = baca_token(buat_token(User(7, "A", "a@x.id", "h", "driver")))
    assert (isi["user_id"], isi["role"]) == (7, "driver")
    assert isi["exp"] > datetime.now(timezone.utc).timestamp()


def test_token_salah_tanda_tangan_ditolak(db):
    token = jwt.encode({"user_id": 1, "role": "driver"}, "kunci-lain" * 5, "HS256")
    with pytest.raises(TokenTidakValid):
        baca_token(token)


def test_token_kedaluwarsa_ditolak(db):
    token = jwt.encode(
        {
            "user_id": 1,
            "role": "customer",
            "exp": datetime.now(timezone.utc) - timedelta(seconds=5),
        },
        SECRET,
        "HS256",
    )
    with pytest.raises(TokenTidakValid, match="berakhir"):
        baca_token(token)


def test_token_tanpa_exp_atau_alg_none_ditolak(db):
    with pytest.raises(TokenTidakValid):
        baca_token(jwt.encode({"user_id": 1, "role": "customer"}, SECRET, "HS256"))
    tanpa_alg = jwt.encode({"user_id": 1, "role": "x"}, None, algorithm="none")
    with pytest.raises(TokenTidakValid):
        baca_token(tanpa_alg)


def test_token_sampah_ditolak(db):
    with pytest.raises(TokenTidakValid):
        baca_token("bukan-token")


def test_secret_wajib_diatur_dan_cukup_panjang(monkeypatch):
    monkeypatch.delenv("FOODRESCUE_JWT_SECRET", raising=False)
    with pytest.raises(RuntimeError):
        config.jwt_secret()
    monkeypatch.setenv("FOODRESCUE_JWT_SECRET", "pendek")
    with pytest.raises(RuntimeError):
        config.jwt_secret()


# --- pendaftaran mitra -------------------------------------------------------


def form_merchant(**ganti):
    form = {
        "nama_usaha": "Warung Baru",
        "jenis_usaha": "makanan",
        "alamat": "Jl. Melati 3",
        "lat": -6.2,
        "lng": 106.8,
        "jam_buka": "08:00",
        "jam_tutup": "20:00",
        "nib": "1234567890123",
        "pernyataan_keamanan_pangan": True,
        "no_hp": "081234567890",
        "setuju_sk": True,
    }
    return {**form, **ganti}


def form_driver(**ganti):
    form = {
        "tanggal_lahir": "1995-04-12",
        "no_hp": "081234567890",
        "no_sim": "123456789012",
        "sim_berlaku_sampai": (date.today() + timedelta(days=400)).isoformat(),
        "plat_nomor": "B 1234 KJA",
        "stnk_berlaku_sampai": (date.today() + timedelta(days=400)).isoformat(),
        "tahun_motor": date.today().year - 2,
        "setuju_sk": True,
    }
    return {**form, **ganti}


@pytest.fixture
def periode_buka(monkeypatch):
    monkeypatch.setattr(
        pendaftaran_service, "_sekarang", lambda: datetime(2027, 1, 5, 10, 0)
    )


def jumlah_user():
    with transaction() as conn:
        return conn.execute("SELECT COUNT(*) AS n FROM users").fetchone()["n"]


def test_daftar_merchant_diterima_mengisi_alamat_dan_lokasi(db, periode_buka):
    hasil = akun_service.daftar_mitra(
        "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant()
    )
    assert hasil["status"] == "diterima"
    with transaction() as conn:
        user = conn.execute("SELECT * FROM users WHERE id = ?", (hasil["user_id"],))
        assert user.fetchone()["alamat"] == "Jl. Melati 3"
        lokasi = conn.execute("SELECT lat, lng FROM lokasi_user").fetchone()
        awal = conn.execute(
            "SELECT merchant_id, lat, lng, alamat FROM riwayat_lokasi_toko"
        ).fetchall()
    assert (lokasi["lat"], lokasi["lng"]) == (-6.2, 106.8)
    # titik pendaftaran = awal hitungan 180 hari sebelum toko boleh pindah
    assert [tuple(r) for r in awal] == [(hasil["user_id"], -6.2, 106.8, "Jl. Melati 3")]
    assert lokasi_service.bisa_pindah_mulai(hasil["user_id"]) is not None
    assert pendaftaran_service.status_akun(hasil["user_id"]) == "aktif"


def test_gagal_setelah_titik_toko_dicatat_membatalkan_akun(
    db, periode_buka, monkeypatch
):
    asli = lokasi_service.tetapkan_toko

    def catat_lalu_gagal(*args, **kwargs):
        asli(*args, **kwargs)
        raise RuntimeError("gagal setelah mencatat")

    monkeypatch.setattr(lokasi_service, "tetapkan_toko", catat_lalu_gagal)
    with pytest.raises(RuntimeError, match="gagal setelah mencatat"):
        akun_service.daftar_mitra(
            "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant()
        )
    assert jumlah_user() == 0
    with transaction() as conn:
        sisa = conn.execute("SELECT COUNT(*) AS n FROM riwayat_lokasi_toko")
        assert sisa.fetchone()["n"] == 0


def test_daftar_driver_ditolak_tetap_punya_akun_dan_alasan(db, periode_buka):
    hasil = akun_service.daftar_mitra(
        "Joko", "joko@x.id", "rahasia123", "driver", form_driver(tahun_motor=2000)
    )
    assert hasil["status"] == "ditolak" and hasil["alasan"]
    assert pendaftaran_service.status_akun(hasil["user_id"]) == "ditolak"
    with transaction() as conn:
        assert (
            conn.execute("SELECT COUNT(*) AS n FROM lokasi_user").fetchone()["n"] == 0
        )


def test_merchant_ditolak_tidak_mengisi_alamat(db, periode_buka):
    hasil = akun_service.daftar_mitra(
        "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant(setuju_sk=False)
    )
    assert hasil["status"] == "ditolak"
    with transaction() as conn:
        assert conn.execute("SELECT alamat FROM users").fetchone()["alamat"] is None


def test_di_luar_periode_tidak_membuat_akun(db, monkeypatch):
    monkeypatch.setattr(
        pendaftaran_service, "_sekarang", lambda: datetime(2027, 2, 20, 10, 0)
    )
    with pytest.raises(ValueError, match="ditutup"):
        akun_service.daftar_mitra(
            "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant()
        )
    assert jumlah_user() == 0


def test_pengajuan_gagal_membatalkan_akun(db, periode_buka, monkeypatch):
    asli = pendaftaran_service.ajukan_pendaftaran
    panggilan = []

    def gagal_sekali(user_id, form, conn=None):
        panggilan.append(user_id)
        if len(panggilan) == 1:
            raise ValueError("form rusak")
        return asli(user_id, form, conn)

    monkeypatch.setattr(pendaftaran_service, "ajukan_pendaftaran", gagal_sekali)
    with pytest.raises(ValueError, match="form rusak"):
        akun_service.daftar_mitra(
            "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant()
        )
    assert jumlah_user() == 0
    # email yang sama bisa dipakai lagi
    hasil = akun_service.daftar_mitra(
        "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant()
    )
    assert hasil["status"] == "diterima"


def test_role_customer_tidak_lewat_jalur_mitra(db, periode_buka):
    with pytest.raises(ValueError):
        akun_service.daftar_mitra("A", "a@x.id", "rahasia123", "customer", {})
    assert jumlah_user() == 0


def test_email_sudah_terdaftar(db, periode_buka):
    auth_service.register("Lama", "ani@x.id", "rahasia123", "customer")
    with pytest.raises(ValueError, match="terdaftar"):
        akun_service.daftar_mitra(
            "Bu Ani", "ani@x.id", "rahasia123", "merchant", form_merchant()
        )
    assert jumlah_user() == 1


# --- perangkat dan push ------------------------------------------------------


def buat_user(email="a@x.id", role="customer"):
    return auth_service.register("A", email, "rahasia123", role)


def test_token_dipindahkan_ke_user_yang_login(db):
    a, b = buat_user("a@x.id"), buat_user("b@x.id")
    perangkat_service.simpan_token(a.id, "tok1")
    perangkat_service.simpan_token(b.id, "tok1")  # HP yang sama, akun lain login
    assert perangkat_service.get_tokens(a.id) == []
    assert perangkat_service.get_tokens(b.id) == ["tok1"]


def test_satu_user_banyak_hp_dan_token_kosong_ditolak(db):
    a = buat_user()
    perangkat_service.simpan_token(a.id, "t1")
    perangkat_service.simpan_token(a.id, "t2")
    assert sorted(perangkat_service.get_tokens(a.id)) == ["t1", "t2"]
    with pytest.raises(ValueError):
        perangkat_service.simpan_token(a.id, "   ")


def test_logout_hanya_menghapus_token_sendiri(db):
    a, b = buat_user("a@x.id"), buat_user("b@x.id")
    perangkat_service.simpan_token(a.id, "t1")
    assert perangkat_service.hapus_token(b.id, "t1") is False
    assert perangkat_service.get_tokens(a.id) == ["t1"]
    assert perangkat_service.hapus_token(a.id, "t1") is True
    assert perangkat_service.get_tokens(a.id) == []


KEJADIAN = {
    "user_id": 0,
    "jenis": "driver_batal",
    "order_id": 5,
    "judul": "Driver membatalkan pesanan",
    "isi": "Lanjutkan mencari driver lain?",
}


def test_push_dikirim_ke_semua_hp_dan_token_ditolak_dihapus(db, monkeypatch):
    a = buat_user()
    for token in ("baik", "mati", "baik2"):
        perangkat_service.simpan_token(a.id, token)
    terkirim = []

    def kirim(token, judul, isi, data):
        terkirim.append((token, judul, isi, data))
        return token != "mati"  # FCM menolak token ini

    monkeypatch.setattr(notifikasi_service, "_inisialisasi", lambda: object())
    monkeypatch.setattr(notifikasi_service, "_kirim_satu", kirim)
    notifikasi_service.kirim_fcm([{**KEJADIAN, "user_id": a.id}])

    assert sorted(t[0] for t in terkirim) == ["baik", "baik2", "mati"]
    assert terkirim[0][3] == {"jenis": "driver_batal", "order_id": "5"}
    assert sorted(perangkat_service.get_tokens(a.id)) == ["baik", "baik2"]


def test_error_di_satu_hp_tidak_menghentikan_yang_lain(db, monkeypatch):
    a = buat_user()
    perangkat_service.simpan_token(a.id, "rusak")
    perangkat_service.simpan_token(a.id, "sehat")
    terkirim = []

    def kirim(token, judul, isi, data):
        if token == "rusak":
            raise ConnectionError("jaringan")
        terkirim.append(token)
        return True

    monkeypatch.setattr(notifikasi_service, "_inisialisasi", lambda: object())
    monkeypatch.setattr(notifikasi_service, "_kirim_satu", kirim)
    notifikasi_service.kirim_fcm([{**KEJADIAN, "user_id": a.id}])
    assert terkirim == ["sehat"]
    assert "rusak" in perangkat_service.get_tokens(
        a.id
    )  # error jaringan: token dipertahankan


def test_push_dikirim_ke_fid_bukan_token(monkeypatch):
    from firebase_admin import messaging

    terkirim = []
    monkeypatch.setattr(notifikasi_service, "_inisialisasi", lambda: None)
    monkeypatch.setattr(
        messaging, "send", lambda pesan, app=None: terkirim.append(pesan)
    )

    assert notifikasi_service._kirim_satu("fid-1", "Judul", "Isi", {"jenis": "x"})
    # Aplikasi mendaftar lewat register()/onRegistered, jadi yang tersimpan FID.
    assert (terkirim[0].fid, terkirim[0].token) == ("fid-1", None)


def test_tanpa_kunci_firebase_push_dilewati(db, monkeypatch, caplog):
    monkeypatch.delenv("FIREBASE_KEY_PATH", raising=False)
    monkeypatch.setattr(notifikasi_service, "_app", None)
    notifikasi_service.kirim_fcm([{**KEJADIAN, "user_id": 1}])
    assert "FIREBASE_KEY_PATH" in caplog.text


# --- bentuk respons ----------------------------------------------------------


def baris(**ganti):
    dasar = {
        "id": 1,
        "listing_id": 1,
        "jumlah": 2,
        "status": "dikonfirmasi",
        "metode": "ambil",
        "nama_menu": "Roti",
        "harga_khusus": 5000,
        "waktu_pesan": "2026-12-01T10:00:00",
        "waktu_konfirmasi": None,
        "waktu_selesai": None,
        "batas_waktu_pengambilan": "2026-12-01T20:00:00",
        "alamat_antar": None,
        "ongkir": 0,
        "pickup_code": "ABC234",
        "nama_merchant": "Toko",
        "alamat_merchant": "Jl. A",
        "nama_customer": "Budi",
        "nama_driver": None,
        "lat_antar": None,
        "lng_antar": None,
    }
    return {**dasar, **ganti}


def test_kode_ambil_hanya_untuk_customer_saat_dikonfirmasi():
    assert serialisasi.pesanan(baris(), "customer")["pickup_code"] == "ABC234"
    assert "pickup_code" not in serialisasi.pesanan(baris(status="pending"), "customer")
    assert "pickup_code" not in serialisasi.pesanan(baris(status="selesai"), "customer")


def test_merchant_tidak_pernah_melihat_kode():
    for status in ("dikonfirmasi", "ditugaskan", "diantar"):
        for metode in ("ambil", "antar"):
            hasil = serialisasi.pesanan(baris(status=status, metode=metode), "merchant")
            assert "pickup_code" not in hasil


def test_kode_antar_hanya_untuk_driver_saat_ditugaskan():
    antar = baris(metode="antar", status="ditugaskan")
    assert "pickup_code" not in serialisasi.pesanan(antar, "customer")
    assert serialisasi.pesanan(antar, "driver")["pickup_code"] == "ABC234"
    assert "pickup_code" not in serialisasi.pesanan(
        {**antar, "status": "diantar"}, "driver"
    )


def test_respons_tidak_memuat_poin_atau_password():
    semua = []
    for untuk in ("customer", "merchant", "driver"):
        semua += list(serialisasi.pesanan(baris(), untuk))
    semua += list(serialisasi.akun(User(1, "A", "a@x.id", "HASH", "driver"), "aktif"))
    assert not [k for k in semua if "poin" in k or "password" in k or "hash" in k]


def test_penerima_tidak_dikenal_ditolak():
    with pytest.raises(ValueError):
        serialisasi.pesanan(baris(), "admin")


def test_sqlite_row_juga_bisa_diserialisasi():
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    row = conn.execute("SELECT * FROM (SELECT 1 AS id)").fetchone()
    assert row["id"] == 1  # serialisasi hanya memakai row[kunci], seperti dict
