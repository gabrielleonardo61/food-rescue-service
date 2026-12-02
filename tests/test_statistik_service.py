import json
import sqlite3
from datetime import datetime

import pytest

from database.connection import SCHEMA_PATH
from services import statistik_service

MERCHANT, CUSTOMER, DRIVER, DRIVER_LAIN = 1, 2, 3, 4
SEKARANG = datetime(2027, 3, 10, 15, 0)  # Rabu; minggu mulai Senin 8 Maret


@pytest.fixture
def db(monkeypatch):
    monkeypatch.setattr(statistik_service, "_sekarang", lambda: SEKARANG)
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    for uid, nama, role in [
        (MERCHANT, "Warung Sari", "merchant"),
        (CUSTOMER, "Budi", "customer"),
        (DRIVER, "Rina", "driver"),
        (DRIVER_LAIN, "Joko", "driver"),
    ]:
        conn.execute(
            "INSERT INTO users (id, nama, email, password_hash, role) "
            "VALUES (?, ?, ?, 'h', ?)",
            (uid, nama, f"{uid}@x.id", role),
        )
    conn.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu, berat_gram) "
        "VALUES (1, 1, 'Nasi Padang', 400)"
    )
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (1, 1, 10000, 50, '2099-01-01')"
    )
    yield conn
    conn.close()


def antar(conn, status, waktu, ongkir, jarak, jumlah=1, driver=DRIVER):
    """Pesanan antar milik driver; waktu = waktu_selesai (selesai/gagal terkirim)
    atau waktu_ditugaskan (dibatalkan)."""
    selesai = waktu if status != "dibatalkan" else None
    order = conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan, "
        "metode, alamat_antar, lat_antar, lng_antar, ongkir, driver_id, "
        "waktu_ditugaskan, waktu_selesai) "
        "VALUES (1, ?, ?, ?, ?, 'antar', 'Jl. Mawar 2', -6.2, 106.8, ?, ?, ?, ?)",
        (CUSTOMER, jumlah, status, waktu, ongkir, driver, waktu, selesai),
    ).lastrowid
    conn.execute(
        "INSERT INTO tawaran (order_id, driver_id, status, waktu, jarak_meter, "
        "durasi_detik, rute) VALUES (?, ?, 'diterima', ?, ?, 600, ?)",
        (order, driver, waktu, jarak, json.dumps([])),
    )
    return order


@pytest.fixture
def riwayat(db):
    return {
        "a": antar(db, "selesai", "2027-03-10T09:00:00", 15500, 4600, jumlah=2),
        "b": antar(db, "selesai", "2027-03-08T08:00:00", 8000, 3000),  # Senin
        "c": antar(db, "selesai", "2027-03-07T20:00:00", 10500, 5000),  # Minggu lalu
        "e": antar(db, "selesai", "2027-02-28T12:00:00", 8000, 2000),  # bulan lalu
        "f": antar(db, "gagal_terkirim", "2027-03-10T10:00:00", 8000, 4000),
        "g": antar(db, "dibatalkan", "2027-03-09T12:00:00", 8000, 3500),
        "lain": antar(
            db, "selesai", "2027-03-10T11:00:00", 8000, 9000, driver=DRIVER_LAIN
        ),
    }


def test_pendapatan_per_hari_minggu_bulan(db, riwayat):
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert statistik["pendapatan"] == {
        "hari_ini": 14000,  # a: 90% dari Rp15.500
        "minggu_ini": 21200,  # a + b (Rp7.200)
        "bulan_ini": 30700,  # a + b + c (Rp9.500)
    }


def test_jumlah_km_dan_dampak_hanya_dari_pesanan_selesai(db, riwayat):
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert statistik["jumlah_pengantaran"] == 4  # a, b, c, e
    assert statistik["total_km"] == 14.6  # 4,6 + 3 + 5 + 2
    assert statistik["dampak_kg"] == 2.0  # (2 + 1 + 1 + 1) porsi x 400 g


def test_riwayat_terbaru_dulu_dengan_pendapatan_per_pesanan(db, riwayat):
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert [
        (x["order_id"], x["status"], x["pendapatan"]) for x in statistik["riwayat"]
    ] == [
        (riwayat["f"], "gagal_terkirim", 0),
        (riwayat["a"], "selesai", 14000),
        (riwayat["g"], "dibatalkan", 0),
        (riwayat["b"], "selesai", 7200),
        (riwayat["c"], "selesai", 9500),
        (riwayat["e"], "selesai", 7200),
    ]
    assert statistik["riwayat"][1] == {
        "order_id": riwayat["a"],
        "status": "selesai",
        "waktu": "2027-03-10T09:00:00",
        "nama_menu": "Nasi Padang",
        "jumlah": 2,
        "nama_merchant": "Warung Sari",
        "alamat_antar": "Jl. Mawar 2",
        "jarak_meter": 4600,
        "pendapatan": 14000,
    }


def test_tanpa_poin_di_statistik(db, riwayat):
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert "poin" not in json.dumps(statistik).lower()


def test_driver_baru_statistik_kosong(db):
    assert statistik_service.get_statistik_driver(DRIVER, db) == {
        "pendapatan": {"hari_ini": 0, "minggu_ini": 0, "bulan_ini": 0},
        "jumlah_pengantaran": 0,
        "total_km": 0.0,
        "dampak_kg": 0.0,
        "riwayat": [],
    }


def test_riwayat_paling_banyak_20(db):
    for hari in range(1, 26):
        antar(db, "selesai", f"2027-02-{hari:02d}T12:00:00", 8000, 1000)
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert len(statistik["riwayat"]) == 20
    assert statistik["jumlah_pengantaran"] == 25
    assert statistik["riwayat"][0]["waktu"] == "2027-02-25T12:00:00"


def test_awal_minggu_dan_bulan_tepat_tengah_malam(db, monkeypatch):
    monkeypatch.setattr(
        statistik_service, "_sekarang", lambda: datetime(2027, 3, 1, 0, 30)
    )  # Senin, awal bulan
    antar(db, "selesai", "2027-03-01T00:00:00", 8000, 1000)  # tepat tengah malam
    antar(db, "selesai", "2027-02-28T23:59:59", 8000, 1000)
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert statistik["pendapatan"] == {
        "hari_ini": 7200,
        "minggu_ini": 7200,
        "bulan_ini": 7200,
    }


def test_pesanan_selesai_tanpa_waktu_tidak_membuat_error(db):
    order = antar(db, "selesai", "2027-03-10T09:00:00", 8000, 1000)
    db.execute(
        "UPDATE orders SET waktu_selesai = NULL, waktu_ditugaskan = NULL WHERE id = ?",
        (order,),
    )
    statistik = statistik_service.get_statistik_driver(DRIVER, db)
    assert statistik["pendapatan"]["hari_ini"] == 0
    assert statistik["jumlah_pengantaran"] == 1
