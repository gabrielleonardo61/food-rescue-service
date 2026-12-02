import sqlite3

import pytest

from database.connection import SCHEMA_PATH
from services import lokasi_service


class _Respons:
    def __init__(self, status_code, data):
        self.status_code = status_code
        self._data = data

    def json(self):
        return self._data


def test_hitung_rute_mengirim_titik_singgah_dan_membaca_hasil(monkeypatch):
    monkeypatch.setenv("GOOGLE_MAPS_API_KEY", "kunci-uji")
    dikirim = {}

    def leg(meter, detik, polyline):
        return {
            "distanceMeters": meter,
            "duration": f"{detik}s",
            "polyline": {"encodedPolyline": polyline},
        }

    def post(url, json, headers, timeout):
        dikirim.update(body=json, headers=headers)
        rute = {"distanceMeters": 4600, "duration": "1020s"}
        rute["legs"] = [leg(1200, 300, "abc"), leg(3400, 720, "def")]
        return _Respons(200, {"routes": [rute]})

    monkeypatch.setattr(lokasi_service.requests, "post", post)
    hasil = lokasi_service.hitung_rute(
        [(-6.21, 106.8), (-6.20, 106.8), (-6.25, 106.82)]
    )

    assert hasil == {
        "jarak_meter": 4600,
        "durasi_detik": 1020,
        "legs": [
            {"jarak_meter": 1200, "durasi_detik": 300, "polyline": "abc"},
            {"jarak_meter": 3400, "durasi_detik": 720, "polyline": "def"},
        ],
    }
    assert dikirim["headers"]["X-Goog-Api-Key"] == "kunci-uji"
    assert dikirim["body"]["travelMode"] == "TWO_WHEELER"
    singgah = dikirim["body"]["intermediates"][0]["location"]["latLng"]
    assert singgah == {"latitude": -6.20, "longitude": 106.8}


def test_hitung_rute_tanpa_kunci(monkeypatch):
    monkeypatch.delenv("GOOGLE_MAPS_API_KEY", raising=False)
    with pytest.raises(RuntimeError):
        lokasi_service.hitung_rute([(0, 0), (1, 1)])


def test_hitung_rute_menampilkan_pesan_error_google(monkeypatch):
    monkeypatch.setenv("GOOGLE_MAPS_API_KEY", "kunci-uji")
    error = {"error": {"message": "API key not valid"}}
    monkeypatch.setattr(
        lokasi_service.requests, "post", lambda *a, **k: _Respons(403, error)
    )
    with pytest.raises(ValueError, match="API key not valid"):
        lokasi_service.hitung_rute([(0, 0), (1, 1)])


def test_simpan_lokasi_memperbarui_posisi_terakhir():
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    conn.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) "
        "VALUES (1, 'D', 'd@x.id', 'h', 'driver')"
    )
    lokasi_service.simpan_lokasi(1, -6.2, 106.8, conn)
    lokasi_service.simpan_lokasi(1, -6.3, 106.9, conn)

    lokasi = lokasi_service.get_lokasi(1, conn)
    assert (lokasi["lat"], lokasi["lng"]) == (-6.3, 106.9)
    conn.close()


@pytest.fixture
def db_antar():
    conn = sqlite3.connect(":memory:")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    conn.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) "
        "VALUES (1, 'C', 'c@x.id', 'h', 'customer')"
    )
    conn.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (1, 1, 'X')"
    )
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (1, 1, 0, 5, '2099-01-01')"
    )
    conn.execute(
        "INSERT INTO orders (id, listing_id, customer_id, jumlah, waktu_pesan, metode, "
        "alamat_antar, lat_antar, lng_antar) "
        "VALUES (1, 1, 1, 1, '2026-01-01', 'antar', 'Jl. Mawar 2', -6.2, 106.8)"
    )
    conn.execute(
        "INSERT INTO orders (id, listing_id, customer_id, jumlah, waktu_pesan) "
        "VALUES (2, 1, 1, 1, '2026-01-01')"
    )
    yield conn
    conn.close()


@pytest.mark.parametrize(
    "lat, lng, di_titik",
    [
        (-6.2, 106.8, True),
        (-6.2008, 106.8, True),  # sekitar 89 m ke selatan
        (-6.2, 106.8008, True),  # sekitar 88 m ke timur
        (-6.2010, 106.8, False),  # sekitar 111 m
        (-6.21, 106.8, False),  # sekitar 1,1 km
    ],
)
def test_di_titik_antar_toleransi_100_meter(db_antar, lat, lng, di_titik):
    assert lokasi_service.di_titik_antar(1, lat, lng, db_antar) is di_titik


def test_jarak_garis_lurus_sesuai_haversine():
    # 0,001 derajat lintang = 111,2 m di mana pun di bumi
    assert lokasi_service.jarak_garis_lurus(
        (-6.2, 106.8), (-6.201, 106.8)
    ) == pytest.approx(111.2, abs=0.1)


def test_di_titik_antar_hanya_untuk_pesanan_antar(db_antar):
    for order_id in (2, 99):  # pesanan ambil sendiri, pesanan tidak ada
        with pytest.raises(ValueError, match="Pesanan antar tidak ditemukan"):
            lokasi_service.di_titik_antar(order_id, -6.2, 106.8, db_antar)
