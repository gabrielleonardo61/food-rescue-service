import sqlite3
from datetime import datetime, timedelta

import pytest

from database.connection import SCHEMA_PATH
from services import beranda_service
from services.lokasi_service import jarak_garis_lurus

TOKO, TOKO_TANPA_LOKASI, TOKO_DITOLAK, CUSTOMER = 1, 2, 3, 10
CUSTOMER_LOKASI = (-6.22, 106.8)


def _jam(jam: float) -> str:
    return (datetime.now() + timedelta(hours=jam)).isoformat(timespec="seconds")


@pytest.fixture
def db():
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    for uid, nama, role in [
        (TOKO, "Warung Sari", "merchant"),
        (TOKO_TANPA_LOKASI, "Roti Ani", "merchant"),
        (TOKO_DITOLAK, "Kue Ditolak", "merchant"),
        (CUSTOMER, "Budi", "customer"),
    ]:
        conn.execute(
            "INSERT INTO users (id, nama, email, password_hash, role) "
            "VALUES (?, ?, ?, 'h', ?)",
            (uid, nama, f"{uid}@x.id", role),
        )
    for uid, status in [
        (TOKO, "diterima"),
        (TOKO_TANPA_LOKASI, "diterima"),
        (TOKO_DITOLAK, "ditolak"),
    ]:
        conn.execute(
            "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, "
            "alasan, waktu) VALUES (?, 'merchant', '2026-Q4', '{}', ?, ?, "
            "'2026-10-01T09:00:00')",
            (uid, status, "[]" if status == "diterima" else '["x"]'),
        )
    conn.executemany(
        "INSERT INTO lokasi_user (user_id, lat, lng, waktu) VALUES (?, ?, 106.8, ?)",
        [(TOKO, -6.2, _jam(0)), (TOKO_DITOLAK, -6.2, _jam(0))],
    )
    conn.executemany(
        "INSERT INTO food_items (id, merchant_id, nama_menu, kategori, harga_normal, "
        "aktif) VALUES (?, ?, ?, ?, ?, ?)",
        [
            (1, TOKO, "Nasi Padang", "makanan berat", 20000, 1),
            (2, TOKO, "Es Teh", "minuman", 5000, 1),
            (3, TOKO_TANPA_LOKASI, "Roti Coklat", "roti", 10000, 1),
            (4, TOKO_DITOLAK, "Kue Lapis", "roti", 10000, 1),
            (5, TOKO, "Sate", "makanan berat", 0, 1),  # harga normal belum diisi
            (6, TOKO, "Menu Lama", "makanan berat", 20000, 0),  # nonaktif
        ],
    )
    conn.executemany(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan, status) VALUES (?, ?, ?, ?, ?, ?)",
        [
            (1, 1, 10000, 5, _jam(3), "aktif"),  # diskon 50%
            (2, 2, 4000, 3, _jam(1), "aktif"),  # diskon 20%
            (3, 3, 6700, 2, _jam(2), "aktif"),  # diskon 33% (33,0)
            (4, 4, 1000, 2, _jam(1), "aktif"),  # merchant ditolak
            (5, 5, 0, 4, _jam(4), "aktif"),  # tanpa diskon
            (6, 1, 10000, 0, _jam(2), "aktif"),  # stok habis
            (7, 1, 10000, 5, _jam(-1), "aktif"),  # lewat batas
            (8, 1, 10000, 5, _jam(2), "habis"),
            (9, 6, 10000, 5, _jam(2), "aktif"),  # menu nonaktif
        ],
    )
    yield conn
    conn.close()


def ids(daftar):
    return [x["listing_id"] for x in daftar]


def pesan(conn, listing_id, status):
    conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan) "
        "VALUES (?, ?, 1, ?, ?)",
        (listing_id, CUSTOMER, status, _jam(-24)),
    )


def test_hanya_listing_tersedia_dari_merchant_diterima(db):
    beranda = beranda_service.get_beranda(conn=db)
    assert ids(beranda["segera_berakhir"]) == [2, 3, 1, 5]


def test_diskon_terbesar_tanpa_listing_tanpa_diskon(db):
    beranda = beranda_service.get_beranda(conn=db)
    assert ids(beranda["diskon_terbesar"]) == [1, 3, 2]
    assert [x["diskon_persen"] for x in beranda["diskon_terbesar"]] == [50, 33, 20]


def test_diskon_dibulatkan_ke_bawah(db):
    db.execute("UPDATE listings SET harga_khusus = 6650 WHERE id = 3")  # 33,5%
    beranda = beranda_service.get_beranda(conn=db)
    assert beranda["diskon_terbesar"][1]["diskon_persen"] == 33


def test_terdekat_dari_lokasi_customer(db):
    db.execute(
        "INSERT INTO lokasi_user (user_id, lat, lng, waktu) "
        "VALUES (?, -6.219, 106.8, ?)",
        (TOKO_TANPA_LOKASI, _jam(0)),
    )
    beranda = beranda_service.get_beranda(CUSTOMER, *CUSTOMER_LOKASI, conn=db)

    assert ids(beranda["terdekat"]) == [3, 2, 1, 5]  # toko Roti Ani 111 m
    jarak = [x["jarak_meter"] for x in beranda["terdekat"]]
    assert jarak[0] == round(jarak_garis_lurus(CUSTOMER_LOKASI, (-6.219, 106.8)))
    assert jarak[1] == round(jarak_garis_lurus(CUSTOMER_LOKASI, (-6.2, 106.8)))


def test_toko_tanpa_lokasi_tidak_masuk_terdekat(db):
    beranda = beranda_service.get_beranda(CUSTOMER, *CUSTOMER_LOKASI, conn=db)
    assert ids(beranda["terdekat"]) == [2, 1, 5]
    roti = next(x for x in beranda["segera_berakhir"] if x["listing_id"] == 3)
    assert roti["jarak_meter"] is None


def test_tanpa_lokasi_customer_terdekat_kosong(db):
    beranda = beranda_service.get_beranda(CUSTOMER, conn=db)
    assert beranda["terdekat"] == []
    assert all(x["jarak_meter"] is None for x in beranda["segera_berakhir"])


def test_untukmu_dari_kategori_yang_paling_sering_dipesan(db):
    pesan(db, 3, "selesai")
    pesan(db, 3, "pending")  # roti 2 kali
    pesan(db, 2, "selesai")  # minuman 1 kali
    for _ in range(3):
        pesan(db, 1, "dibatalkan")  # pesanan batal tidak dihitung

    beranda = beranda_service.get_beranda(CUSTOMER, conn=db)
    assert ids(beranda["untukmu"]) == [3, 2]  # roti dulu; kue dari toko ditolak tidak


def test_untukmu_kosong_tanpa_riwayat_atau_tanpa_customer(db):
    assert beranda_service.get_beranda(CUSTOMER, conn=db)["untukmu"] == []
    assert beranda_service.get_beranda(conn=db)["untukmu"] == []


def test_isi_satu_listing_lengkap(db):
    beranda = beranda_service.get_beranda(CUSTOMER, *CUSTOMER_LOKASI, conn=db)
    nasi = next(x for x in beranda["segera_berakhir"] if x["listing_id"] == 1)
    assert nasi == {
        "listing_id": 1,
        "nama_menu": "Nasi Padang",
        "kategori": "makanan berat",
        "foto_url": None,
        "merchant_id": TOKO,
        "nama_merchant": "Warung Sari",
        "harga_normal": 20000,
        "harga_khusus": 10000,
        "diskon_persen": 50,
        "stok": 5,
        "batas_waktu_pengambilan": nasi["batas_waktu_pengambilan"],
        "jarak_meter": round(jarak_garis_lurus(CUSTOMER_LOKASI, (-6.2, 106.8))),
    }


def test_setiap_daftar_paling_banyak_10(db):
    db.executemany(
        "INSERT INTO listings (food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (1, 15000, 1, ?)",
        [(_jam(5),)] * 12,
    )
    pesan(db, 1, "selesai")
    beranda = beranda_service.get_beranda(CUSTOMER, *CUSTOMER_LOKASI, conn=db)
    assert {nama: len(daftar) for nama, daftar in beranda.items()} == {
        "diskon_terbesar": 10,
        "segera_berakhir": 10,
        "terdekat": 10,
        "untukmu": 10,
    }
