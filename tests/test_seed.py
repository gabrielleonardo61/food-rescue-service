import pytest

from database import connection, seed
from services import lokasi_service, poin_service

RUTE = {"jarak_meter": 1000, "durasi_detik": 300, "legs": []}


@pytest.fixture
def db_seed(tmp_path, monkeypatch):
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "seed.db"))
    poin_service._gagal.clear()
    seed.run()
    conn = connection.get_connection()
    yield conn
    conn.close()


def user_id(conn, email):
    return conn.execute("SELECT id FROM users WHERE email = ?", (email,)).fetchone()[0]


def pemesan(conn, order_id):
    return conn.execute(
        "SELECT u.email FROM orders o JOIN users u ON u.id = o.customer_id "
        "WHERE o.id = ?",
        (order_id,),
    ).fetchone()[0]


def driver_online(conn, email):
    lokasi = lokasi_service.get_lokasi(user_id(conn, email), conn)
    lokasi_service.simpan_lokasi(
        user_id(conn, email), lokasi["lat"], lokasi["lng"], conn
    )


def test_seed_berisi_akun_demo_dan_poin_sesuai_aturan(db_seed):
    poin = {
        email: poin_service._poin(db_seed, user_id(db_seed, email))
        for email in [
            "customer1@demo.com",
            "customer2@demo.com",
            "driver1@demo.com",
            "driver2@demo.com",
        ]
    }
    assert poin == {
        "customer1@demo.com": 100,
        "customer2@demo.com": 40,
        "driver1@demo.com": 100,
        "driver2@demo.com": 75,
    }
    assert lokasi_service.get_lokasi(user_id(db_seed, "merchant@demo.com"), db_seed)


def test_seed_tidak_memanggil_google_sebelum_driver_online(db_seed, monkeypatch):
    dipanggil = []
    monkeypatch.setattr(
        lokasi_service, "hitung_rute", lambda titik: dipanggil.append(titik) or RUTE
    )
    assert (
        poin_service.get_tawaran(user_id(db_seed, "driver1@demo.com"), db_seed) is None
    )
    assert dipanggil == []


def test_seed_order_customer_berpoin_tinggi_ke_driver_berpoin_tinggi(
    db_seed, monkeypatch
):
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)
    driver_online(db_seed, "driver1@demo.com")
    driver_online(db_seed, "driver2@demo.com")

    untuk_driver1 = poin_service.get_tawaran(
        user_id(db_seed, "driver1@demo.com"), db_seed
    )
    untuk_driver2 = poin_service.get_tawaran(
        user_id(db_seed, "driver2@demo.com"), db_seed
    )
    # Nadia menunggu lebih lama, tetapi poinnya rendah: order Dimas ditawarkan dulu.
    assert pemesan(db_seed, untuk_driver1["order_id"]) == "customer1@demo.com"
    assert pemesan(db_seed, untuk_driver2["order_id"]) == "customer2@demo.com"
    assert untuk_driver1["berat_total_gram"] == 400


def test_seed_reset_bisa_diulang_setelah_ada_tawaran(db_seed, monkeypatch):
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)
    driver_online(db_seed, "driver1@demo.com")
    assert poin_service.get_tawaran(user_id(db_seed, "driver1@demo.com"), db_seed)

    seed.run(reset=True)
    seed.run(reset=True)
    jumlah = {
        tabel: db_seed.execute(f"SELECT COUNT(*) FROM {tabel}").fetchone()[0]
        for tabel in ["users", "orders", "riwayat_poin", "lokasi_user", "tawaran"]
    }
    assert jumlah == {
        "users": 5,
        "orders": 8,
        "riwayat_poin": 4,
        "lokasi_user": 3,
        "tawaran": 0,
    }
