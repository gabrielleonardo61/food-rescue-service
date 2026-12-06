import sqlite3
from types import SimpleNamespace

import pytest
import requests

from database.connection import SCHEMA_PATH
from services import lokasi_service, ongkir_service


@pytest.mark.parametrize(
    "jarak_meter, ongkir",
    [
        (0, 8000),
        (4000, 8000),  # 4 km pertama tarif dasar
        (4001, 10500),  # km pecahan dibulatkan ke atas
        (6200, 15500),  # 7 km
        (20_000, 48000),
    ],
)
def test_hitung_ongkir(jarak_meter, ongkir):
    assert ongkir_service.hitung_ongkir(jarak_meter) == ongkir


@pytest.mark.parametrize(
    "ongkir, bagian_driver",
    [
        (8000, 7200),
        (15500, 14000),  # 13.950 dibulatkan ke Rp100 terdekat
        (10500, 9500),  # 9.450: setengah dibulatkan ke atas
        (14500, 13100),  # 13.050
        (0, 0),
    ],
)
def test_pendapatan_driver_90_persen(ongkir, bagian_driver):
    assert ongkir_service.pendapatan_driver(ongkir) == bagian_driver


@pytest.fixture
def db():
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    conn.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) "
        "VALUES (1, 'Warung', 'm@x.id', 'h', 'merchant')"
    )
    conn.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (1, 1, 'X')"
    )
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (1, 1, 0, 5, '2099-01-01')"
    )
    conn.execute(
        "INSERT INTO lokasi_user (user_id, lat, lng, waktu) "
        "VALUES (1, -6.2, 106.8, '2026-01-01')"
    )
    conn.execute(
        "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, "
        "alasan, waktu) VALUES (1, 'merchant', '2026-Q1', '{}', 'diterima', '[]', "
        "'2026-01-01')"
    )
    yield conn
    conn.close()


def test_perkiraan_ongkir_dari_toko_ke_lokasi_antar(db, monkeypatch):
    titik = []
    monkeypatch.setattr(
        lokasi_service,
        "hitung_rute",
        lambda t: titik.append(t) or {"jarak_meter": 6200, "durasi_detik": 900},
    )
    hasil = ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)

    assert hasil == {"jarak_meter": 6200, "ongkir": 15500, "toko": (-6.2, 106.8)}
    assert titik == [[(-6.2, 106.8), (-6.25, 106.82)]]


@pytest.fixture
def jam(monkeypatch):
    """Jam palsu untuk percobaan ulang Google: tidur memajukan jam tanpa menunggu."""
    keadaan = SimpleNamespace(sekarang=0.0, tidur=[])

    def tidur(detik):
        keadaan.tidur.append(detik)
        keadaan.sekarang += detik

    palsu = SimpleNamespace(monotonic=lambda: keadaan.sekarang, sleep=tidur)
    monkeypatch.setattr(ongkir_service, "time", palsu)
    return keadaan


@pytest.mark.parametrize(
    "error, jumlah_panggilan",
    [
        # Tidak akan sembuh dengan dicoba lagi: langsung gagal.
        (RuntimeError("GOOGLE_MAPS_API_KEY belum diatur"), 1),
        (ValueError("Gagal menghitung rute: tidak ada jalan"), 1),
        # Gangguan sementara: dicoba sampai 3 kali.
        (requests.ConnectionError("jaringan putus"), 3),
        (lokasi_service.GoogleGagalSementara("Gagal menghitung rute: 503"), 3),
    ],
)
def test_perkiraan_ongkir_gagal_minta_coba_lagi(
    db, monkeypatch, jam, error, jumlah_panggilan
):
    panggilan = []

    def gagal(titik):
        panggilan.append(titik)
        raise error

    monkeypatch.setattr(lokasi_service, "hitung_rute", gagal)
    with pytest.raises(ongkir_service.OngkirGagal, match="Ongkir belum bisa dihitung"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)
    assert len(panggilan) == jumlah_panggilan
    assert jam.tidur == [1] * (jumlah_panggilan - 1)


def test_gangguan_sementara_sembuh_saat_dicoba_ulang(db, monkeypatch, jam):
    panggilan = []

    def rute(titik):
        panggilan.append(titik)
        if len(panggilan) < 3:
            raise lokasi_service.GoogleGagalSementara("Gagal menghitung rute: 503")
        return {"jarak_meter": 6200, "durasi_detik": 900}

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    assert ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)["ongkir"] == 15500
    assert len(panggilan) == 3


# Aplikasi menunggu paling lama 15 detik: percobaan berikutnya hanya jika yang
# sebelumnya cepat gagal (paling lama 2 + jeda 1 + satu panggilan 10 = 13 detik).
@pytest.mark.parametrize("lama, jumlah_panggilan", [(0.1, 3), (0.6, 2), (2.5, 1)])
def test_percobaan_ulang_muat_dalam_batas_tunggu_aplikasi(
    db, monkeypatch, jam, lama, jumlah_panggilan
):
    panggilan = []

    def lambat(titik):
        panggilan.append(titik)
        jam.sekarang += lama
        raise requests.Timeout("Google lambat")

    monkeypatch.setattr(lokasi_service, "hitung_rute", lambat)
    with pytest.raises(ongkir_service.OngkirGagal):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)
    assert len(panggilan) == jumlah_panggilan


def test_titik_sama_google_ditanya_sekali_dan_gagal_dicoba_lagi(db, monkeypatch, jam):
    panggilan = []

    def rute(titik):
        panggilan.append(titik)
        if len(panggilan) <= 3:  # semua percobaan permintaan pertama gagal
            raise requests.ConnectionError("jaringan putus")
        return {"jarak_meter": 6200, "durasi_detik": 900}

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    with pytest.raises(ValueError, match="Ongkir belum bisa dihitung"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)
    lihat = ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)  # customer melihat
    pesan = ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)  # lalu memesan

    assert (
        lihat == pesan == {"jarak_meter": 6200, "ongkir": 15500, "toko": (-6.2, 106.8)}
    )
    assert len(panggilan) == 4  # gagal 3 kali, lalu satu rute untuk keduanya


def test_perkiraan_ongkir_toko_tanpa_lokasi_atau_listing_tidak_ada(db, monkeypatch):
    monkeypatch.setattr(lokasi_service, "hitung_rute", pytest.fail)
    with pytest.raises(ValueError, match="Listing tidak ditemukan"):
        ongkir_service.perkiraan_ongkir(99, -6.25, 106.82, db)
    db.execute("DELETE FROM lokasi_user")
    with pytest.raises(ValueError, match="belum mengatur lokasi"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)


@pytest.mark.parametrize(
    "ubah",
    [
        "UPDATE listings SET stok = 0",  # status masih aktif
        "UPDATE listings SET status = 'kedaluwarsa'",  # stok masih ada
        "UPDATE listings SET batas_waktu_pengambilan = '2000-01-01'",
        "UPDATE food_items SET aktif = 0",
        "UPDATE pendaftaran SET status = 'ditolak', alasan = '[\"KTP buram\"]'",
    ],
)
def test_listing_tidak_bisa_dipesan_tidak_ditanyakan_ke_google(db, monkeypatch, ubah):
    monkeypatch.setattr(lokasi_service, "hitung_rute", pytest.fail)
    db.execute(ubah)
    with pytest.raises(ValueError, match="sudah tidak tersedia"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)


def test_lihat_ongkir_paling_banyak_10_kali_per_jam():
    for _ in range(10):
        ongkir_service.catat_lihat_ongkir(7)
    with pytest.raises(ValueError, match="Bisa cek lagi dalam 60 menit"):
        ongkir_service.catat_lihat_ongkir(7)
    ongkir_service.catat_lihat_ongkir(8)  # customer lain punya jatah sendiri

    # Permintaan pertama sudah lewat satu jam: jatahnya kembali tepat satu, karena
    # permintaan yang ditolak tadi tidak ikut dihitung.
    ongkir_service._lihat_ongkir[7][0] -= 3601
    ongkir_service.catat_lihat_ongkir(7)
    with pytest.raises(ValueError, match="Terlalu sering"):
        ongkir_service.catat_lihat_ongkir(7)


def test_jatah_lihat_ongkir_kembali_jika_ongkir_gagal():
    tanda = [ongkir_service.catat_lihat_ongkir(7) for _ in range(10)]
    ongkir_service.batal_lihat_ongkir(7, tanda[3])
    ongkir_service.catat_lihat_ongkir(7)  # jatah yang kembali bisa dipakai lagi
    with pytest.raises(ValueError, match="Terlalu sering"):
        ongkir_service.catat_lihat_ongkir(7)
    ongkir_service.batal_lihat_ongkir(8, 123.0)  # tanda yang sudah terhapus: diabaikan
