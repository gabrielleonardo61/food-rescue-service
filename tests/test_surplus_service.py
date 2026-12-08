# tests/test_surplus_service.py
import sqlite3

import pytest

from database.connection import SCHEMA_PATH
from services.recommendation_service import get_rekomendasi_produksi
from services.surplus_service import (
    get_pola_surplus,
    get_surplus_summary,
    get_top_surplus_menus,
)


@pytest.fixture
def conn():
    c = sqlite3.connect(":memory:")
    c.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH) as f:
        c.executescript(f.read())
    c.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) VALUES (1, 'M', 'm@x.com', 'h', 'merchant')"
    )
    c.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (1, 1, 'Nasi')"
    )
    c.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu) VALUES (2, 1, 'Teh')"
    )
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


def test_summary_none_jika_kosong(conn):
    assert get_surplus_summary(1, conn) is None


def test_summary_menghitung_benar(conn):
    _isi_daily_records(conn, 1, 3, produksi=30, terjual=25)
    hasil = get_surplus_summary(1, conn)
    assert hasil == {
        "total_surplus": 15,
        "rata_rata_surplus": 5.0,
        "jumlah_hari_tercatat": 3,
    }


def test_rekomendasi_none_jika_kurang_7_hari(conn):
    _isi_daily_records(conn, 1, 6, produksi=30, terjual=25)
    assert get_rekomendasi_produksi(1, conn) is None


def test_rekomendasi_muncul_jika_cukup_data(conn):
    _isi_daily_records(conn, 1, 7, produksi=30, terjual=20)
    assert get_rekomendasi_produksi(1, conn) == 22  # 20 * 1.1


@pytest.mark.parametrize("terjual, harapan", [(15, 17), (25, 28)])  # x.5 -> ke atas
def test_rekomendasi_membulatkan_setengah_ke_atas(conn, terjual, harapan):
    _isi_daily_records(conn, 1, 7, produksi=30, terjual=terjual)
    assert get_rekomendasi_produksi(1, conn) == harapan


def test_top_surplus_menus_kosong_dan_menu_nonaktif(conn):
    assert get_top_surplus_menus(1, conn).empty
    _isi_daily_records(conn, 2, 1, produksi=10, terjual=5)
    conn.execute("UPDATE food_items SET aktif = 0 WHERE id = 2")
    assert list(get_top_surplus_menus(1, conn)["nama_menu"]) == ["Teh"]


@pytest.mark.parametrize(
    "sql",
    [
        "INSERT INTO daily_records (food_item_id, tanggal, jumlah_produksi, jumlah_terjual) VALUES (1, '2026-01-01', 5, 6)",
        "INSERT INTO daily_records (food_item_id, tanggal, jumlah_produksi, jumlah_terjual) VALUES (1, '2026-01-01', -1, 0)",
        "INSERT INTO food_items (merchant_id, nama_menu, harga_normal) VALUES (1, 'X', -1)",
        "INSERT INTO food_items (merchant_id, nama_menu, harga_normal) VALUES (1, 'X', NULL)",
        "INSERT INTO listings (food_item_id, harga_khusus, stok, batas_waktu_pengambilan) VALUES (1, 0, -1, '2099-01-01')",
        "INSERT INTO listings (food_item_id, harga_khusus, stok, batas_waktu_pengambilan) VALUES (1, -1, 1, '2099-01-01')",
        "INSERT INTO users (nama, email, password_hash, role) VALUES ('X', 'x@x.com', 'h', 'admin')",
        "INSERT INTO riwayat_poin (user_id, perubahan, alasan, waktu) VALUES (1, -10, 'x', '2026-01-01')",
        "INSERT INTO food_items (merchant_id, nama_menu, berat_gram) VALUES (1, 'X', 0)",
        "INSERT INTO lokasi_user (user_id, lat, lng, waktu) VALUES (1, 91, 0, '2026-01-01')",
        "INSERT INTO alamat_customer (customer_id, nama, alamat, lat, lng, waktu) VALUES (1, ' ', 'Jl. X', 0, 0, '2026-01-01')",
        "INSERT INTO alamat_customer (customer_id, nama, alamat, lat, lng, waktu) VALUES (1, 'Rumah', 'Jl. X', 0, 181, '2026-01-01')",
        "INSERT INTO alamat_customer (customer_id, nama, alamat, lat, lng, waktu) VALUES (99, 'Rumah', 'Jl. X', 0, 0, '2026-01-01')",
    ],
)
def test_schema_menolak_data_tidak_valid(conn, sql):
    with pytest.raises(sqlite3.IntegrityError):
        conn.execute(sql)


def test_schema_pickup_code_unik_dan_jumlah_minimal_1(conn):
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, batas_waktu_pengambilan) "
        "VALUES (1, 1, 0, 5, '2099-01-01')"
    )
    insert = (
        "INSERT INTO orders (listing_id, customer_id, jumlah, pickup_code, waktu_pesan) "
        "VALUES (1, 1, ?, ?, '2026-01-01')"
    )
    conn.execute(insert, (1, None))
    conn.execute(insert, (1, None))  # banyak NULL tetap boleh (order pending)
    conn.execute(insert, (1, "ABC234"))
    with pytest.raises(sqlite3.IntegrityError):
        conn.execute(insert, (1, "ABC234"))
    with pytest.raises(sqlite3.IntegrityError):
        conn.execute(insert, (0, None))


def test_get_connection_membuat_tabel_di_db_baru(tmp_path, monkeypatch):
    from database import connection

    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "baru.db"))
    conn = connection.get_connection()  # tanpa init_db()
    assert conn.execute("SELECT COUNT(*) FROM users").fetchone()[0] == 0
    conn.close()


def test_init_db_menjalankan_schema_sekali_dan_menambah_indeks(tmp_path, monkeypatch):
    from database import connection

    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "baru.db"))
    dibaca = []

    def open_tercatat(path, *args, **kwargs):
        dibaca.append(path)
        return open(path, *args, **kwargs)

    monkeypatch.setattr(connection, "open", open_tercatat, raising=False)
    connection.init_db()  # DB baru
    assert dibaca == [connection.SCHEMA_PATH]

    conn = sqlite3.connect(connection.DB_PATH)
    conn.execute("DROP INDEX orders_per_status")  # DB lama tanpa indeks baru
    conn.close()
    connection.init_db()
    conn = sqlite3.connect(connection.DB_PATH)
    indeks = conn.execute(
        "SELECT 1 FROM sqlite_master WHERE name = 'orders_per_status'"
    ).fetchone()
    conn.close()
    assert len(dibaca) == 2 and indeks is not None


def test_top_surplus_menus_urut_menurun(conn):
    _isi_daily_records(conn, 1, 3, produksi=30, terjual=20)  # surplus 10/hari
    _isi_daily_records(conn, 2, 3, produksi=10, terjual=8)  # surplus 2/hari
    df = get_top_surplus_menus(conn=conn)
    assert list(df["nama_menu"]) == ["Nasi", "Teh"]


def test_tanggal_ganda_ditolak(conn):
    _isi_daily_records(conn, 1, 1, produksi=30, terjual=25)
    with pytest.raises(sqlite3.IntegrityError):
        _isi_daily_records(conn, 1, 1, produksi=10, terjual=5)


def test_pola_surplus_urut_per_tanggal(conn):
    for tanggal, terjual in [
        ("2026-11-03", 28),
        ("2026-11-01", 20),
        ("2026-11-02", 25),
    ]:
        conn.execute(
            "INSERT INTO daily_records (food_item_id, tanggal, jumlah_produksi, jumlah_terjual) "
            "VALUES (1, ?, 30, ?)",
            (tanggal, terjual),
        )
    df = get_pola_surplus(1, conn)
    assert list(df["tanggal"]) == ["2026-11-01", "2026-11-02", "2026-11-03"]
    assert list(df["surplus"]) == [10, 5, 2]


PESANAN = (
    "INSERT INTO orders (listing_id, customer_id, jumlah, waktu_pesan, metode, "
    "alamat_antar, lat_antar, lng_antar, ongkir, driver_id, status) "
    "VALUES (1, 1, 1, '2026-01-01', ?, ?, ?, ?, ?, ?, ?)"
)
ANTAR = ("antar", "Jl. Mawar 1", -6.2, 106.8)  # metode, alamat, lat, lng yang sah


@pytest.fixture
def conn_pesanan(conn):
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, batas_waktu_pengambilan) "
        "VALUES (1, 1, 0, 5, '2099-01-01')"
    )
    conn.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) "
        "VALUES (2, 'D', 'd@x.com', 'h', 'driver')"
    )
    return conn


def test_schema_menerima_pesanan_ambil_dan_antar(conn_pesanan):
    for args in [
        ("ambil", None, None, None, 0, None, "pending"),
        (*ANTAR, 5000, None, "dikonfirmasi"),
        (*ANTAR, 5000, None, "menunggu_customer"),
        (*ANTAR, 5000, 2, "diantar"),
        (*ANTAR, 5000, 2, "dibatalkan"),  # driver tetap tercatat
        (*ANTAR, 5000, 2, "gagal_terkirim"),
    ]:
        conn_pesanan.execute(PESANAN, args)


@pytest.mark.parametrize(
    "args",
    [
        ("antar", None, -6.2, 106.8, 5000, None, "pending"),  # antar wajib beralamat
        ("antar", "  ", -6.2, 106.8, 5000, None, "pending"),  # alamat kosong
        ("antar", "Jl. Mawar 1", None, None, 5000, None, "pending"),  # tanpa lokasi
        ("antar", "Jl. Mawar 1", -91, 106.8, 5000, None, "pending"),  # lat tidak sah
        ("ambil", "Jl. Mawar 1", None, None, 0, None, "pending"),  # ambil + alamat
        ("ambil", None, -6.2, 106.8, 0, None, "pending"),  # ambil + lokasi
        ("ambil", None, None, None, 5000, None, "pending"),  # ambil + ongkir
        ("ambil", None, None, None, 0, 2, "selesai"),  # ambil + driver
        ("ambil", None, None, None, 0, None, "diantar"),  # status khusus antar
        (*ANTAR, 5000, None, "ditugaskan"),  # wajib ada driver
        (*ANTAR, 5000, None, "gagal_terkirim"),  # wajib ada driver
        ("ambil", None, None, None, 0, None, "gagal_terkirim"),  # status khusus antar
        (*ANTAR, 5000, 2, "dikonfirmasi"),  # driver belum boleh ada
        (*ANTAR, 5000, 2, "menunggu_customer"),  # driver yang batal sudah dilepas
        ("ambil", None, None, None, 0, None, "menunggu_customer"),  # khusus antar
        (*ANTAR, -1, None, "pending"),  # ongkir negatif
        ("kirim", None, None, None, 0, None, "pending"),  # metode tidak dikenal
    ],
)
def test_schema_menolak_pesanan_tidak_konsisten(conn_pesanan, args):
    with pytest.raises(sqlite3.IntegrityError):
        conn_pesanan.execute(PESANAN, args)


def test_schema_satu_tawaran_aktif_per_order_dan_per_driver(conn_pesanan):
    conn_pesanan.execute(PESANAN, (*ANTAR, 5000, None, "dikonfirmasi"))  # order 1
    conn_pesanan.execute(PESANAN, (*ANTAR, 5000, None, "dikonfirmasi"))  # order 2
    conn_pesanan.execute(
        "INSERT INTO users (id, nama, email, password_hash, role) "
        "VALUES (3, 'E', 'e@x.com', 'h', 'driver')"
    )
    tawar = (
        "INSERT INTO tawaran (order_id, driver_id, status, waktu, jarak_meter, "
        "durasi_detik, rute) VALUES (?, ?, ?, '2026-01-01', 0, 0, '[]')"
    )
    conn_pesanan.execute(tawar, (1, 2, "aktif"))
    conn_pesanan.execute(tawar, (2, 3, "dilewati"))
    for args in [
        (1, 3, "aktif"),  # order 1 sudah ditawarkan ke driver lain
        (2, 2, "aktif"),  # driver 2 masih memegang tawaran lain
        (2, 3, "kedaluwarsa"),  # order yang sama tidak ditawarkan ulang ke driver 3
    ]:
        with pytest.raises(sqlite3.IntegrityError):
            conn_pesanan.execute(tawar, args)


def test_schema_versi_sama_dengan_kode(conn):
    from database import connection

    versi = conn.execute("PRAGMA user_version").fetchone()[0]
    assert versi == connection.SCHEMA_VERSION


def test_get_connection_menolak_db_schema_lama(tmp_path, monkeypatch):
    from database import connection

    lama = sqlite3.connect(tmp_path / "lama.db")  # DB v1 tidak punya user_version
    lama.execute("CREATE TABLE users (id INTEGER PRIMARY KEY)")
    lama.commit()
    lama.close()
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "lama.db"))
    with pytest.raises(RuntimeError, match="foodrescue.db"):
        connection.get_connection()


def test_model_food_item_cocok_dengan_tabel(conn):
    from models.food_item import FoodItem

    conn.row_factory = sqlite3.Row
    conn.execute("UPDATE food_items SET berat_gram = 250 WHERE id = 1")
    row = conn.execute("SELECT * FROM food_items WHERE id = 1").fetchone()
    assert (
        FoodItem(**dict(row)).berat_gram == 250
    )  # gagal jika kolom tabel != field model


PENDAFTARAN = (
    "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, alasan, "
    "waktu) VALUES (?, ?, ?, ?, ?, ?, '2027-01-02T09:00:00')"
)


def test_schema_menerima_pendaftaran_diterima_dan_ditolak(conn):
    conn.execute(PENDAFTARAN, (1, "merchant", "2027-Q1", '{"a": 1}', "diterima", "[]"))
    conn.execute(PENDAFTARAN, (1, "merchant", "2027-Q2", "{}", "ditolak", '["x"]'))


@pytest.mark.parametrize(
    "args",
    [
        (1, "customer", "2027-Q1", "{}", "diterima", "[]"),  # customer tidak mendaftar
        (1, "driver", "2027-Q1", "{}", "menunggu", "[]"),  # status tidak dikenal
        (1, "driver", "2027-Q5", "{}", "diterima", "[]"),  # kuartal tidak sah
        (1, "driver", "2027-1", "{}", "diterima", "[]"),
        (1, "driver", "2027-Q1", "bukan json", "diterima", "[]"),
        (1, "driver", "2027-Q1", "[]", "diterima", "[]"),  # isi form harus objek
        (1, "driver", "2027-Q1", "{}", "diterima", '["x"]'),  # diterima tanpa alasan
        (1, "driver", "2027-Q1", "{}", "ditolak", "[]"),  # ditolak wajib beralasan
        (1, "driver", "2027-Q1", "{}", "ditolak", '"x"'),  # alasan harus array
        (99, "driver", "2027-Q1", "{}", "diterima", "[]"),  # user tidak ada
    ],
)
def test_schema_menolak_pendaftaran_tidak_valid(conn, args):
    with pytest.raises(sqlite3.IntegrityError):
        conn.execute(PENDAFTARAN, args)


def test_schema_satu_pendaftaran_per_user_per_kuartal(conn):
    conn.execute(PENDAFTARAN, (1, "driver", "2027-Q1", "{}", "ditolak", '["x"]'))
    with pytest.raises(sqlite3.IntegrityError):  # ditolak: tunggu kuartal berikutnya
        conn.execute(PENDAFTARAN, (1, "driver", "2027-Q1", "{}", "diterima", "[]"))
    conn.execute(PENDAFTARAN, (1, "driver", "2027-Q2", "{}", "diterima", "[]"))


def test_schema_perangkat_token_unik_dan_wajib(conn):
    tambah = (
        "INSERT INTO perangkat (token, user_id, diperbarui) VALUES (?, ?, '2027-01-01')"
    )
    conn.execute(tambah, ("token-hp-1", 1))
    conn.execute(tambah, ("token-hp-2", 1))  # satu user, dua HP
    for args in [("token-hp-1", 1), (None, 1), ("  ", 1), ("token-hp-3", 99)]:
        with pytest.raises(sqlite3.IntegrityError):
            conn.execute(tambah, args)
