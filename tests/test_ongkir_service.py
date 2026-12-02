import sqlite3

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

    assert hasil == {"jarak_meter": 6200, "ongkir": 15500}
    assert titik == [[(-6.2, 106.8), (-6.25, 106.82)]]


@pytest.mark.parametrize(
    "error",
    [
        RuntimeError("GOOGLE_MAPS_API_KEY belum diatur"),
        ValueError("Gagal menghitung rute: tidak ada jalan"),
        requests.ConnectionError("jaringan putus"),
    ],
)
def test_perkiraan_ongkir_gagal_minta_coba_lagi(db, monkeypatch, error):
    def gagal(titik):
        raise error

    monkeypatch.setattr(lokasi_service, "hitung_rute", gagal)
    with pytest.raises(ValueError, match="coba lagi"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)


def test_titik_sama_google_ditanya_sekali_dan_gagal_dicoba_lagi(db, monkeypatch):
    panggilan = []

    def rute(titik):
        panggilan.append(titik)
        if len(panggilan) == 1:
            raise requests.ConnectionError("jaringan putus")
        return {"jarak_meter": 6200, "durasi_detik": 900}

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    with pytest.raises(ValueError, match="coba lagi"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)
    lihat = ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)  # customer melihat
    pesan = ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)  # lalu memesan

    assert lihat == pesan == {"jarak_meter": 6200, "ongkir": 15500}
    assert len(panggilan) == 2  # gagal sekali, lalu satu rute untuk keduanya


def test_perkiraan_ongkir_toko_tanpa_lokasi_atau_listing_tidak_ada(db, monkeypatch):
    monkeypatch.setattr(lokasi_service, "hitung_rute", pytest.fail)
    with pytest.raises(ValueError, match="Listing tidak ditemukan"):
        ongkir_service.perkiraan_ongkir(99, -6.25, 106.82, db)
    db.execute("DELETE FROM lokasi_user")
    with pytest.raises(ValueError, match="belum mengatur lokasi"):
        ongkir_service.perkiraan_ongkir(1, -6.25, 106.82, db)
