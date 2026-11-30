# tests/test_surplus_service.py
import sqlite3
import pytest
from database.connection import SCHEMA_PATH
from services.surplus_service import (
    hitung_surplus,
    get_surplus_summary,
    get_pola_surplus,
    get_top_surplus_menus,
)
from services.recommendation_service import get_rekomendasi_produksi


@pytest.fixture
def conn():
    c = sqlite3.connect(":memory:")
    c.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH) as f:
        c.executescript(f.read())
    c.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) VALUES (1, 'M', 'm@x.com', 'h', 'merchant')"
    )
    c.execute("INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (1, 1, 'Nasi')")
    c.execute("INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (2, 1, 'Teh')")
    yield c
    c.close()


def _isi_daily_records(conn, food_item_id, n_hari, produksi, terjual):
    for i in range(n_hari):
        conn.execute(
            "INSERT INTO daily_records (food_item_id, tanggal, jumlah_produksi, jumlah_terjual) "
            "VALUES (?, date('now', ?), ?, ?)",
            (food_item_id, f"-{i} days", produksi, terjual),
        )
    conn.commit()


def test_surplus_normal():
    assert hitung_surplus(30, 25) == 5


def test_surplus_tidak_negatif():
    assert hitung_surplus(20, 25) == 0


def test_summary_none_jika_kosong(conn):
    assert get_surplus_summary(1, conn) is None


def test_summary_menghitung_benar(conn):
    _isi_daily_records(conn, 1, 3, produksi=30, terjual=25)
    hasil = get_surplus_summary(1, conn)
    assert hasil == {"total_surplus": 15, "rata_rata_surplus": 5.0, "jumlah_hari_tercatat": 3}


def test_rekomendasi_none_jika_kurang_7_hari(conn):
    _isi_daily_records(conn, 1, 6, produksi=30, terjual=25)
    assert get_rekomendasi_produksi(1, conn) is None


def test_rekomendasi_muncul_jika_cukup_data(conn):
    _isi_daily_records(conn, 1, 7, produksi=30, terjual=20)
    assert get_rekomendasi_produksi(1, conn) == 22  # 20 * 1.1


def test_top_surplus_menus_urut_menurun(conn):
    _isi_daily_records(conn, 1, 3, produksi=30, terjual=20)  # surplus 10/hari
    _isi_daily_records(conn, 2, 3, produksi=10, terjual=8)   # surplus 2/hari
    df = get_top_surplus_menus(conn=conn)
    assert list(df["nama_menu"]) == ["Nasi", "Teh"]


def test_tanggal_ganda_ditolak(conn):
    _isi_daily_records(conn, 1, 1, produksi=30, terjual=25)
    with pytest.raises(sqlite3.IntegrityError):
        _isi_daily_records(conn, 1, 1, produksi=10, terjual=5)


def test_pola_surplus_urut_per_tanggal(conn):
    for tanggal, terjual in [("2026-11-03", 28), ("2026-11-01", 20), ("2026-11-02", 25)]:
        conn.execute(
            "INSERT INTO daily_records (food_item_id, tanggal, jumlah_produksi, jumlah_terjual) "
            "VALUES (1, ?, 30, ?)",
            (tanggal, terjual),
        )
    df = get_pola_surplus(1, conn)
    assert list(df["tanggal"]) == ["2026-11-01", "2026-11-02", "2026-11-03"]
    assert list(df["surplus"]) == [10, 5, 2]
