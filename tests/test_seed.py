import json
from datetime import date, timedelta

import pytest

from database import connection, seed
from services import (
    lokasi_service,
    pendaftaran_service,
    poin_service,
    statistik_service,
)

RUTE = {"jarak_meter": 1000, "durasi_detik": 300, "legs": []}


def tawaran_untuk(driver_id, conn):
    """Satu putaran pembagian (pekerjaan penjadwal), lalu notifikasi driver ini."""
    poin_service.bagikan_tawaran(conn)
    return poin_service.get_tawaran(driver_id, conn)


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


# Posisi saat menekan Online, dekat toko demo di Gambir.
POSISI_DRIVER = {
    "driver1@demo.com": (-6.1865, 106.8230),
    "driver2@demo.com": (-6.1700, 106.8400),
}


def driver_online(conn, email):
    lokasi_service.simpan_lokasi(user_id(conn, email), *POSISI_DRIVER[email], conn)


def test_seed_gagal_di_tengah_tidak_meninggalkan_data(tmp_path, monkeypatch):
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "gagal.db"))
    asli = seed.seed_pendaftaran

    def rusak(conn, users):
        raise RuntimeError("langkah terakhir gagal")

    monkeypatch.setattr(seed, "seed_pendaftaran", rusak)
    with pytest.raises(RuntimeError):
        seed.run()
    conn = connection.get_connection()
    assert conn.execute("SELECT COUNT(*) FROM users").fetchone()[0] == 0
    conn.close()

    monkeypatch.setattr(seed, "seed_pendaftaran", asli)
    seed.run()  # tanpa --reset, karena tidak ada data setengah yang tertinggal
    conn = connection.get_connection()
    assert conn.execute("SELECT COUNT(*) FROM pendaftaran").fetchone()[0] == 4
    conn.close()


def test_riwayat_driver_dari_seed_selalu_punya_waktu(db_seed):
    driver2 = user_id(db_seed, "driver2@demo.com")
    riwayat = statistik_service.get_statistik_driver(driver2, db_seed)["riwayat"]
    assert len(riwayat) == 4
    assert all(r["waktu"] for r in riwayat)  # layar Flutter mengurai waktu ini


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
        "customer2@demo.com": 85,
        "driver1@demo.com": 100,
        "driver2@demo.com": 85,
    }
    merchant = user_id(db_seed, "merchant@demo.com")
    assert lokasi_service.get_lokasi(merchant, db_seed)
    # Toko demo dianggap baru terdaftar: belum boleh pindah selama 180 hari.
    mulai = (date.today() + timedelta(days=180)).isoformat()
    assert lokasi_service.bisa_pindah_mulai(merchant, db_seed) == mulai


def test_seed_tidak_memanggil_google_sebelum_driver_online(db_seed, monkeypatch):
    dipanggil = []
    monkeypatch.setattr(
        lokasi_service, "hitung_rute", lambda titik: dipanggil.append(titik) or RUTE
    )
    for email in POSISI_DRIVER:  # driver demo mulai offline
        assert lokasi_service.get_lokasi(user_id(db_seed, email), db_seed) is None
    assert tawaran_untuk(user_id(db_seed, "driver1@demo.com"), db_seed) is None
    assert dipanggil == []


def test_seed_order_customer_berpoin_tinggi_ke_driver_berpoin_tinggi(
    db_seed, monkeypatch
):
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)
    driver_online(db_seed, "driver1@demo.com")
    driver_online(db_seed, "driver2@demo.com")

    untuk_driver1 = tawaran_untuk(user_id(db_seed, "driver1@demo.com"), db_seed)
    untuk_driver2 = tawaran_untuk(user_id(db_seed, "driver2@demo.com"), db_seed)
    # Nadia dikonfirmasi lebih dulu, tetapi poinnya lebih rendah: order Dimas dulu.
    assert pemesan(db_seed, untuk_driver1["order_id"]) == "customer1@demo.com"
    assert pemesan(db_seed, untuk_driver2["order_id"]) == "customer2@demo.com"
    assert untuk_driver1["berat_total_gram"] == 400


def test_seed_reset_bisa_diulang_setelah_ada_tawaran(db_seed, monkeypatch):
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)
    driver_online(db_seed, "driver1@demo.com")
    assert tawaran_untuk(user_id(db_seed, "driver1@demo.com"), db_seed)
    db_seed.execute(
        "INSERT INTO alamat_customer (customer_id, nama, alamat, lat, lng, waktu) "
        "VALUES (?, 'Rumah', 'Jl. X', -6.2, 106.8, '2026-12-07T10:00:00')",
        (user_id(db_seed, "customer1@demo.com"),),
    )
    db_seed.commit()

    seed.run(reset=True)
    seed.run(reset=True)
    jumlah = {
        tabel: db_seed.execute(f"SELECT COUNT(*) FROM {tabel}").fetchone()[0]
        for tabel in [
            "users",
            "orders",
            "riwayat_poin",
            "lokasi_user",
            "riwayat_lokasi_toko",
            "tawaran",
            "pendaftaran",
            "perangkat",
            "alamat_customer",
        ]
    }
    assert jumlah == {
        "users": 6,
        "orders": 8,
        "riwayat_poin": 4,
        "lokasi_user": 1,
        "riwayat_lokasi_toko": 1,
        "tawaran": 0,
        "pendaftaran": 4,
        "perangkat": 0,
        "alamat_customer": 0,
    }


def test_seed_pendaftaran_kuartal_ini(db_seed):
    hari_ini = date.today()
    kuartal = f"{hari_ini.year}-Q{(hari_ini.month - 1) // 3 + 1}"
    hasil = {
        row["email"]: (row["role_diajukan"], row["status"], json.loads(row["alasan"]))
        for row in db_seed.execute(
            "SELECT u.email, p.role_diajukan, p.status, p.alasan, p.kuartal, p.waktu "
            "FROM pendaftaran p JOIN users u ON u.id = p.user_id"
        )
        if row["kuartal"] == kuartal
        and date.fromisoformat(row["waktu"][:10]).day <= 14  # di dalam periode
    }
    assert hasil == {
        "merchant@demo.com": ("merchant", "diterima", []),
        "driver1@demo.com": ("driver", "diterima", []),
        "driver2@demo.com": ("driver", "diterima", []),
        "driver3@demo.com": (
            "driver",
            "ditolak",
            ["SIM C sudah tidak berlaku", "Usia motor lebih dari 15 tahun"],
        ),
    }
    form_merchant = json.loads(
        db_seed.execute(
            "SELECT data FROM pendaftaran WHERE role_diajukan = 'merchant'"
        ).fetchone()[0]
    )
    lokasi = lokasi_service.get_lokasi(user_id(db_seed, "merchant@demo.com"), db_seed)
    assert (form_merchant["lat"], form_merchant["lng"]) == (
        lokasi["lat"],
        lokasi["lng"],
    )


def test_seed_calon_driver_ditolak_tidak_ditawari_walau_online(db_seed, monkeypatch):
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)
    joko = user_id(db_seed, "driver3@demo.com")
    assert lokasi_service.get_lokasi(joko, db_seed) is None  # demo: tidak punya lokasi
    lokasi_service.simpan_lokasi(joko, -6.18, 106.83, db_seed)

    assert tawaran_untuk(joko, db_seed) is None
    assert pendaftaran_service.status_akun(joko, db_seed) == "ditolak"
