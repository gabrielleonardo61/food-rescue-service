import json
import sqlite3
from datetime import date, datetime, timedelta

import pytest

from database.connection import SCHEMA_PATH
from services import dampak_service

MERCHANT, CUSTOMER, CUSTOMER_LAIN, DRIVER = 1, 2, 3, 4
NASI, KERUPUK = 1, 2  # Nasi 400 g per porsi; Kerupuk tanpa berat
SEKARANG = datetime(2027, 3, 10, 15, 0)  # hari pertama tren: 9 Februari 2027


@pytest.fixture
def db(monkeypatch):
    monkeypatch.setattr(dampak_service, "_sekarang", lambda: SEKARANG)
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    for uid, nama, role in [
        (MERCHANT, "Warung Sari", "merchant"),
        (CUSTOMER, "Budi", "customer"),
        (CUSTOMER_LAIN, "Nadia", "customer"),
        (DRIVER, "Rina", "driver"),
    ]:
        conn.execute(
            "INSERT INTO users (id, nama, email, password_hash, role) "
            "VALUES (?, ?, ?, 'h', ?)",
            (uid, nama, f"{uid}@x.id", role),
        )
    conn.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu, berat_gram) "
        "VALUES (1, 1, 'Nasi Padang', 400), (2, 1, 'Kerupuk', NULL)"
    )
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (1, 1, 10000, 50, '2099-01-01'), "
        "(2, 2, 2000, 50, '2099-01-01')"
    )
    yield conn
    conn.close()


def pesanan(conn, waktu, jumlah=1, menu=NASI, status="selesai", customer=CUSTOMER):
    """Pesanan antar dengan waktu_selesai = waktu; tanpa driver bila statusnya
    belum punya driver."""
    tanpa_driver = status in ("pending", "dikonfirmasi", "menunggu_customer")
    conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan, "
        "waktu_selesai, metode, alamat_antar, lat_antar, lng_antar, driver_id) "
        "VALUES (?, ?, ?, ?, ?, ?, 'antar', 'Jl. Mawar 2', -6.2, 106.8, ?)",
        (
            menu,
            customer,
            jumlah,
            status,
            waktu or "2027-01-01T08:00:00",
            waktu,
            None if tanpa_driver else DRIVER,
        ),
    )


def pesanan_ambil_selesai(conn, waktu, jumlah=1, menu=NASI):
    conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan, "
        "waktu_selesai) VALUES (?, ?, ?, 'selesai', ?, ?)",
        (menu, CUSTOMER, jumlah, waktu, waktu),
    )


def hari(dampak, tanggal):
    return next(h for h in dampak["tren"] if h["tanggal"] == tanggal)


def test_customer_baru_semua_nol_dengan_30_hari_berurutan(db):
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert dampak["total_porsi"] == 0 and dampak["total_gram"] == 0
    assert dampak["ada_tanpa_berat"] is False
    assert [h["tanggal"] for h in dampak["tren"]] == [
        (date(2027, 3, 10) - timedelta(days=i)).isoformat() for i in range(29, -1, -1)
    ]
    assert {(h["porsi"], h["gram"]) for h in dampak["tren"]} == {(0, 0)}


def test_ambil_dan_antar_selesai_di_hari_sama_dijumlahkan(db):
    pesanan_ambil_selesai(db, "2027-03-10T09:00:00", jumlah=2)
    pesanan(db, "2027-03-10T23:59:59")  # antar, akhir hari ini
    pesanan(db, "2027-03-09T12:00:00", jumlah=3)
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert dampak["total_porsi"] == 6
    assert dampak["total_gram"] == 2400  # 6 porsi x 400 g
    assert dampak["tren"][-1] == {"tanggal": "2027-03-10", "porsi": 3, "gram": 1200}
    assert dampak["tren"][-2] == {"tanggal": "2027-03-09", "porsi": 3, "gram": 1200}
    assert sum(h["porsi"] for h in dampak["tren"]) == 6


def test_menu_tanpa_berat_masuk_porsi_tidak_masuk_gram(db):
    pesanan_ambil_selesai(db, "2027-03-10T09:00:00", jumlah=2, menu=KERUPUK)
    pesanan(db, "2027-03-10T10:00:00", jumlah=1)
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert dampak["ada_tanpa_berat"] is True
    assert (dampak["total_porsi"], dampak["total_gram"]) == (3, 400)
    assert hari(dampak, "2027-03-10") == {
        "tanggal": "2027-03-10",
        "porsi": 3,
        "gram": 400,
    }


@pytest.mark.parametrize(
    "status",
    [
        "pending",
        "dikonfirmasi",
        "menunggu_customer",
        "ditugaskan",
        "diantar",
        "dibatalkan",
        "kedaluwarsa",
        "gagal_terkirim",
    ],
)
def test_status_selain_selesai_tidak_dihitung(db, status):
    pesanan(db, "2027-03-10T09:00:00", jumlah=2, menu=KERUPUK, status=status)
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert (dampak["total_porsi"], dampak["total_gram"]) == (0, 0)
    assert dampak["ada_tanpa_berat"] is False
    assert hari(dampak, "2027-03-10")["porsi"] == 0


def test_hanya_pesanan_customer_sendiri(db):
    pesanan(db, "2027-03-10T09:00:00", jumlah=4, customer=CUSTOMER_LAIN)
    pesanan(db, "2027-03-10T09:00:00", menu=KERUPUK, customer=CUSTOMER_LAIN)
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert (dampak["total_porsi"], dampak["total_gram"]) == (0, 0)
    assert dampak["ada_tanpa_berat"] is False
    assert dampak_service.get_dampak_customer(CUSTOMER_LAIN, db)["total_porsi"] == 5


def test_batas_30_hari_hanya_untuk_tren_bukan_total(db):
    pesanan(db, "2027-02-09T00:00:00", jumlah=2)  # hari pertama tren
    pesanan(db, "2027-02-08T23:59:59", jumlah=5)  # 30 hari lalu: hanya total
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert dampak["tren"][0] == {"tanggal": "2027-02-09", "porsi": 2, "gram": 800}
    assert sum(h["porsi"] for h in dampak["tren"]) == 2
    assert dampak["total_porsi"] == 7 and dampak["total_gram"] == 2800


def test_selesai_tanpa_waktu_hanya_masuk_total(db):
    pesanan(db, None, jumlah=2)
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert dampak["total_porsi"] == 2
    assert sum(h["porsi"] for h in dampak["tren"]) == 0


def test_tanpa_poin_di_dampak(db):
    pesanan(db, "2027-03-10T09:00:00")
    dampak = dampak_service.get_dampak_customer(CUSTOMER, db)
    assert "poin" not in json.dumps(dampak).lower()
