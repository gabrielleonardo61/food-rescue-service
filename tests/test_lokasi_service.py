import math
import sqlite3
from datetime import date, datetime, timedelta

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


def test_hitung_navigasi_meminta_rute_tercepat_dengan_petunjuk(monkeypatch):
    monkeypatch.setenv("GOOGLE_MAPS_API_KEY", "kunci-uji")
    dikirim = {}

    def post(url, json, headers, timeout):
        dikirim.update(body=json, headers=headers)
        langkah = [
            {
                "distanceMeters": 120,
                "polyline": {"encodedPolyline": "abc"},
                "navigationInstruction": {"instructions": "Ke arah utara"},
            },
            {
                "distanceMeters": 800,
                "polyline": {"encodedPolyline": "def"},
                "navigationInstruction": {"instructions": "Belok kiri ke Jl. Margonda"},
            },
            {"polyline": {"encodedPolyline": "ghi"}},  # Google bisa tanpa keduanya
        ]
        rute = {"distanceMeters": 920, "duration": "240s", "legs": [{"steps": langkah}]}
        return _Respons(200, {"routes": [rute]})

    monkeypatch.setattr(lokasi_service.requests, "post", post)
    hasil = lokasi_service.hitung_navigasi((-6.21, 106.8), (-6.25, 106.82))

    assert hasil == {
        "jarak_meter": 920,
        "durasi_detik": 240,
        "langkah": [
            {"instruksi": "Ke arah utara", "jarak_meter": 120, "polyline": "abc"},
            {
                "instruksi": "Belok kiri ke Jl. Margonda",
                "jarak_meter": 800,
                "polyline": "def",
            },
            {"instruksi": "", "jarak_meter": 0, "polyline": "ghi"},
        ],
    }
    body = dikirim["body"]
    assert body["travelMode"] == "TWO_WHEELER"
    assert body["routingPreference"] == "TRAFFIC_AWARE_OPTIMAL"  # ikut kemacetan
    assert body["languageCode"] == "id"
    asal = body["origin"]["location"]["latLng"]
    tujuan = body["destination"]["location"]["latLng"]
    assert asal == {"latitude": -6.21, "longitude": 106.8}
    assert tujuan == {"latitude": -6.25, "longitude": 106.82}
    assert "intermediates" not in body
    mask = dikirim["headers"]["X-Goog-FieldMask"]
    assert "routes.legs.steps.navigationInstruction.instructions" in mask
    assert dikirim["headers"]["X-Goog-Api-Key"] == "kunci-uji"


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
    with pytest.raises(ValueError, match="API key not valid") as gagal:
        lokasi_service.hitung_rute([(0, 0), (1, 1)])
    # Key ditolak tidak sembuh dengan dicoba lagi.
    assert not isinstance(gagal.value, lokasi_service.GoogleGagalSementara)


@pytest.mark.parametrize("status", [429, 500, 503])
def test_hitung_rute_google_bermasalah_boleh_dicoba_lagi(monkeypatch, status):
    monkeypatch.setenv("GOOGLE_MAPS_API_KEY", "kunci-uji")
    error = {"error": {"message": "Backend Error"}}
    monkeypatch.setattr(
        lokasi_service.requests, "post", lambda *a, **k: _Respons(status, error)
    )
    with pytest.raises(lokasi_service.GoogleGagalSementara, match="Backend Error"):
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


def test_posisi_berkala_hanya_untuk_driver_yang_online():
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    conn.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) "
        "VALUES (1, 'D', 'd@x.id', 'h', 'driver')"
    )
    with pytest.raises(ValueError, match="sedang offline"):  # belum menekan Online
        lokasi_service.perbarui_posisi(1, -6.2, 106.8, conn)
    assert lokasi_service.get_lokasi(1, conn) is None

    lokasi_service.simpan_lokasi(1, -6.2, 106.8, conn)  # tombol Online
    conn.execute("UPDATE lokasi_user SET waktu = '2000-01-01T00:00:00'")
    lokasi_service.perbarui_posisi(1, -6.3, 106.9, conn)

    lokasi = lokasi_service.get_lokasi(1, conn)
    assert (lokasi["lat"], lokasi["lng"]) == (-6.3, 106.9)
    assert lokasi["waktu"] > "2000-01-01T00:00:00"  # waktu ikut diperbarui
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


# --- pindah toko ---------------------------------------------------------------

TOKO = (-6.2, 106.8)


def ke_utara(meter: float, dari: tuple[float, float] = TOKO) -> float:
    """Lintang titik `meter` ke utara (bujur sama): jarak haversine-nya tepat."""
    return dari[0] + math.degrees(meter / 6_371_000)


@pytest.fixture
def db_toko():
    """Merchant 1 berlokasi di TOKO; merchant 4 belum punya titik.

    Listing 1 dan 2 milik merchant 1 (listing 2 sudah lewat batas), listing 3 milik
    merchant 4.
    """
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    conn.executemany(
        "INSERT INTO users (id, nama, email, password_hash, role, alamat) "
        "VALUES (?, ?, ?, 'h', ?, ?)",
        [
            (1, "Toko", "toko@x.id", "merchant", "Jl. Lama 1"),
            (2, "Budi", "budi@x.id", "customer", None),
            (3, "Dedi", "dedi@x.id", "driver", None),
            (4, "Toko Baru", "baru@x.id", "merchant", "Jl. Melati 4"),
        ],
    )
    conn.executemany(
        "INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (?, ?, 'X')",
        [(1, 1), (2, 4)],
    )
    conn.executemany(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (?, ?, 0, 5, ?)",
        [
            (1, 1, "2099-01-01T00:00:00"),
            (2, 1, "2000-01-01T00:00:00"),
            (3, 2, "2099-01-01T00:00:00"),
        ],
    )
    conn.commit()
    lokasi_service.simpan_lokasi(1, *TOKO, conn)
    yield conn
    conn.close()


def toko(conn, merchant_id=1):
    """(alamat, (lat, lng) atau None) merchant saat ini."""
    alamat = conn.execute(
        "SELECT alamat FROM users WHERE id = ?", (merchant_id,)
    ).fetchone()[0]
    lokasi = lokasi_service.get_lokasi(merchant_id, conn)
    return alamat, (lokasi["lat"], lokasi["lng"]) if lokasi else None


def pesan(conn, status, listing_id=1, metode="antar"):
    antar = metode == "antar"
    bawa_driver = ("ditugaskan", "diantar", "selesai", "gagal_terkirim")
    conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan, "
        "metode, alamat_antar, lat_antar, lng_antar, driver_id) "
        "VALUES (?, 2, 1, ?, '2026-01-01T00:00:00', ?, ?, ?, ?, ?)",
        (
            listing_id,
            status,
            metode,
            "Jl. Mawar 2" if antar else None,
            -6.25 if antar else None,
            106.82 if antar else None,
            3 if antar and status in bawa_driver else None,
        ),
    )
    conn.commit()


@pytest.mark.parametrize("meter, boleh", [(999, False), (1001, True)])
def test_pindah_toko_minimal_1_km_dari_titik_sekarang(db_toko, meter, boleh):
    lat = ke_utara(meter)
    if boleh:
        lokasi_service.pindah_toko(1, lat, TOKO[1], "  Jl. Baru 5 ", db_toko)
        assert toko(db_toko) == ("Jl. Baru 5", (lat, TOKO[1]))
    else:
        with pytest.raises(ValueError, match="minimal 1 km"):
            lokasi_service.pindah_toko(1, lat, TOKO[1], "Jl. Baru 5", db_toko)
        assert toko(db_toko) == ("Jl. Lama 1", TOKO)


def test_pindah_toko_tepat_1_km_diterima(db_toko, monkeypatch):
    # "lebih dari sama dengan 1 km": jarak dipalsukan supaya batasnya tepat
    monkeypatch.setattr(lokasi_service, "jarak_garis_lurus", lambda a, b: 999.999)
    with pytest.raises(ValueError, match="minimal 1 km"):
        lokasi_service.pindah_toko(1, -6.3, 106.9, "Jl. Baru", db_toko)
    monkeypatch.setattr(lokasi_service, "jarak_garis_lurus", lambda a, b: 1000.0)
    lokasi_service.pindah_toko(1, -6.3, 106.9, "Jl. Baru", db_toko)
    assert toko(db_toko) == ("Jl. Baru", (-6.3, 106.9))


def test_pindah_toko_dibandingkan_dengan_titik_sekarang_bukan_pendaftaran(db_toko):
    b = ke_utara(1500)  # A -> B: 1,5 km
    lokasi_service.pindah_toko(1, b, TOKO[1], "Jl. B", db_toko)
    db_toko.execute("UPDATE riwayat_lokasi_toko SET waktu = '2000-01-01T00:00:00'")
    db_toko.commit()  # 180 hari sudah lewat
    c = ke_utara(-1200, dari=(b, TOKO[1]))  # B -> C: 1,2 km, tetapi 0,3 km dari A
    lokasi_service.pindah_toko(1, c, TOKO[1], "Jl. C", db_toko)
    assert toko(db_toko) == ("Jl. C", (c, TOKO[1]))


@pytest.mark.parametrize("alamat", ["", "   ", None])
def test_pindah_toko_wajib_alamat(db_toko, alamat):
    with pytest.raises(ValueError, match="Alamat toko wajib diisi"):
        lokasi_service.pindah_toko(1, ke_utara(2000), TOKO[1], alamat, db_toko)
    assert toko(db_toko) == ("Jl. Lama 1", TOKO)


def test_merchant_tanpa_titik_boleh_langsung_mengatur(db_toko):
    lokasi_service.pindah_toko(4, -6.3, 106.9, "Jl. Melati 5", db_toko)
    assert toko(db_toko, 4) == ("Jl. Melati 5", (-6.3, 106.9))


@pytest.mark.parametrize(
    "status, listing_id",
    [
        ("pending", 1),
        ("dikonfirmasi", 1),
        ("menunggu_customer", 1),
        ("ditugaskan", 1),
        ("diantar", 1),
        ("diantar", 2),  # makanan sudah di driver: tetap berjalan walau lewat batas
    ],
)
def test_pesanan_antar_berjalan_menahan_pindah(db_toko, status, listing_id):
    pesan(db_toko, status, listing_id)
    with pytest.raises(ValueError, match="Selesaikan dulu pesanan antar"):
        lokasi_service.pindah_toko(1, ke_utara(2000), TOKO[1], "Jl. Baru", db_toko)
    assert toko(db_toko) == ("Jl. Lama 1", TOKO)


@pytest.mark.parametrize(
    "status, listing_id, metode",
    [
        ("selesai", 1, "antar"),
        ("dibatalkan", 1, "antar"),
        ("kedaluwarsa", 1, "antar"),
        ("gagal_terkirim", 1, "antar"),
        ("pending", 1, "ambil"),  # ambil sendiri tidak memakai lokasi toko
        ("pending", 3, "antar"),  # pesanan toko lain
        ("dikonfirmasi", 2, "antar"),  # listing lewat batas: sudah kedaluwarsa
    ],
)
def test_pesanan_lain_tidak_menahan_pindah(db_toko, status, listing_id, metode):
    pesan(db_toko, status, listing_id, metode)
    lat = ke_utara(2000)
    lokasi_service.pindah_toko(1, lat, TOKO[1], "Jl. Baru", db_toko)
    assert toko(db_toko) == ("Jl. Baru", (lat, TOKO[1]))


def test_pindah_toko_gagal_simpan_titik_membatalkan_alamat(db_toko):
    with pytest.raises(sqlite3.IntegrityError):  # bujur di luar rentang
        lokasi_service.pindah_toko(1, TOKO[0], 200, "Jl. Baru", db_toko)
    assert toko(db_toko) == ("Jl. Lama 1", TOKO)
    assert riwayat(db_toko) == []


# --- sekali per 180 hari ------------------------------------------------------


def tetapkan_hari_lalu(conn, hari, merchant_id=1):
    """Catat titik toko di riwayat seolah ditetapkan `hari` hari yang lalu."""
    waktu = (datetime.now() - timedelta(days=hari)).isoformat(timespec="seconds")
    conn.execute(
        "INSERT INTO riwayat_lokasi_toko (merchant_id, lat, lng, alamat, waktu) "
        "VALUES (?, ?, ?, 'Jl. Lama 1', ?)",
        (merchant_id, *TOKO, waktu),
    )
    conn.commit()


def riwayat(conn, merchant_id=1):
    return [
        tuple(r)
        for r in conn.execute(
            "SELECT lat, lng, alamat, date(waktu) FROM riwayat_lokasi_toko "
            "WHERE merchant_id = ? ORDER BY id",
            (merchant_id,),
        )
    ]


@pytest.mark.parametrize("hari_lalu, boleh", [(179, False), (180, True)])
def test_toko_boleh_pindah_sekali_per_180_hari(db_toko, hari_lalu, boleh):
    tetapkan_hari_lalu(db_toko, hari_lalu)
    lat = ke_utara(2000)
    if boleh:
        assert lokasi_service.bisa_pindah_mulai(1, db_toko) is None
        lokasi_service.pindah_toko(1, lat, TOKO[1], "Jl. Baru", db_toko)
        assert toko(db_toko) == ("Jl. Baru", (lat, TOKO[1]))
    else:
        besok = (date.today() + timedelta(days=1)).isoformat()
        assert lokasi_service.bisa_pindah_mulai(1, db_toko) == besok
        with pytest.raises(ValueError, match=f"bisa dipindah lagi mulai {besok}"):
            lokasi_service.pindah_toko(1, lat, TOKO[1], "Jl. Baru", db_toko)
        assert toko(db_toko) == ("Jl. Lama 1", TOKO)


def test_pindah_dicatat_dan_hitungan_mulai_dari_pindah_terakhir(db_toko):
    tetapkan_hari_lalu(db_toko, 400)  # titik saat pendaftaran
    lat = ke_utara(2000)
    lokasi_service.pindah_toko(1, lat, TOKO[1], " Jl. Baru ", db_toko)

    hari_ini = date.today().isoformat()
    assert riwayat(db_toko)[1:] == [(lat, TOKO[1], "Jl. Baru", hari_ini)]
    mulai = (date.today() + timedelta(days=180)).isoformat()
    assert lokasi_service.bisa_pindah_mulai(1, db_toko) == mulai
    with pytest.raises(ValueError, match=f"mulai {mulai}"):
        lokasi_service.pindah_toko(1, ke_utara(4000), TOKO[1], "Jl. Lain", db_toko)
    assert toko(db_toko) == ("Jl. Baru", (lat, TOKO[1]))


def test_titik_pendaftaran_awal_hitungan_180_hari(db_toko):
    lokasi_service.tetapkan_toko(4, -6.3, 106.9, " Jl. Melati 5 ", db_toko)

    assert toko(db_toko, 4) == ("Jl. Melati 5", (-6.3, 106.9))
    assert riwayat(db_toko, 4) == [
        (-6.3, 106.9, "Jl. Melati 5", date.today().isoformat())
    ]
    with pytest.raises(ValueError, match="bisa dipindah lagi mulai"):
        lokasi_service.pindah_toko(4, -6.4, 106.9, "Jl. Lain", db_toko)
