import sqlite3
from datetime import datetime, timedelta

import pytest

from database.connection import SCHEMA_PATH
from services import lokasi_service, poin_service

RUTE = {
    "jarak_meter": 4600,
    "durasi_detik": 1020,
    "legs": [
        {"jarak_meter": 1200, "durasi_detik": 300, "polyline": "a"},
        {"jarak_meter": 3400, "durasi_detik": 720, "polyline": "b"},
    ],
}
MERCHANT, BUDI, SARI, DRIVER_A, DRIVER_B = 1, 2, 3, 10, 11


def _waktu(menit_lalu=0):
    return (datetime.now() - timedelta(minutes=menit_lalu)).isoformat(
        timespec="seconds"
    )


@pytest.fixture
def rute_palsu(monkeypatch):
    """Ganti Google Routes API; daftar ini mencatat titik yang diminta."""
    panggilan = []
    monkeypatch.setattr(
        lokasi_service, "hitung_rute", lambda titik: panggilan.append(titik) or RUTE
    )
    return panggilan


@pytest.fixture
def db(rute_palsu):
    conn = sqlite3.connect(":memory:")
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    with open(SCHEMA_PATH, encoding="utf-8") as f:
        conn.executescript(f.read())
    for uid, nama, role, alamat in [
        (MERCHANT, "Warung", "merchant", "Jl. Kenanga 1"),
        (BUDI, "Budi", "customer", None),
        (SARI, "Sari", "customer", None),
        (DRIVER_A, "Driver A", "driver", None),
        (DRIVER_B, "Driver B", "driver", None),
    ]:
        conn.execute(
            "INSERT INTO users (id, nama, email, password_hash, role, alamat) "
            "VALUES (?, ?, ?, 'h', ?, ?)",
            (uid, nama, f"{uid}@x.id", role, alamat),
        )
    conn.execute(
        "INSERT INTO food_items (id, merchant_id, nama_menu, kategori, berat_gram) "
        "VALUES (1, 1, 'Nasi Padang', 'makanan berat', 400)"
    )
    batas = (datetime.now() + timedelta(hours=3)).isoformat(timespec="seconds")
    conn.execute(
        "INSERT INTO listings (id, food_item_id, harga_khusus, stok, "
        "batas_waktu_pengambilan) VALUES (1, 1, 10000, 10, ?)",
        (batas,),
    )
    for uid, lat in [(MERCHANT, -6.20), (DRIVER_A, -6.21), (DRIVER_B, -6.22)]:
        conn.execute(
            "INSERT INTO lokasi_user (user_id, lat, lng, waktu) VALUES (?, ?, 106.8, ?)",
            (uid, lat, _waktu()),
        )
    yield conn
    conn.close()


def pesan_antar(conn, customer_id, menit_konfirmasi_lalu=1, jumlah=2):
    """Order antar yang sudah dikonfirmasi merchant dan menunggu driver."""
    waktu = _waktu(menit_konfirmasi_lalu)
    return conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan, "
        "waktu_konfirmasi, metode, alamat_antar, lat_antar, lng_antar, ongkir) "
        "VALUES (1, ?, ?, 'dikonfirmasi', ?, ?, 'antar', 'Jl. Mawar 2', -6.25, 106.82, 5000)",
        (customer_id, jumlah, waktu, waktu),
    ).lastrowid


def status_tawaran(conn, tawaran_id):
    return conn.execute(
        "SELECT status FROM tawaran WHERE id = ?", (tawaran_id,)
    ).fetchone()[0]


def test_catat_poin_dibatasi_0_sampai_100(db):
    order = pesan_antar(db, BUDI)
    poin_service.catat_poin(db, BUDI, "pesanan_selesai", order)  # sudah 100
    for _ in range(6):
        poin_service.catat_poin(db, BUDI, "customer_batal_diantar", order)
    assert poin_service._poin(db, BUDI) == 0
    perubahan = [r[0] for r in db.execute("SELECT perubahan FROM riwayat_poin")]
    assert perubahan == [0, -20, -20, -20, -20, -20, 0]


def test_tawaran_ke_driver_berpoin_tertinggi(db, rute_palsu):
    order = pesan_antar(db, BUDI)
    poin_service.catat_poin(db, DRIVER_A, "driver_batal_ditugaskan", order)  # A: 90

    assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert poin_service.get_tawaran(DRIVER_B, db)["order_id"] == order
    # rute: posisi driver B -> toko merchant -> lokasi customer
    assert rute_palsu == [[(-6.22, 106.8), (-6.20, 106.8), (-6.25, 106.82)]]


def test_poin_sama_driver_paling_lama_menganggur_didahulukan(db):
    sebelumnya = pesan_antar(db, SARI)
    db.execute(
        "UPDATE orders SET status = 'selesai', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(10), sebelumnya),
    )
    order = pesan_antar(db, BUDI)
    assert poin_service.get_tawaran(DRIVER_B, db)["order_id"] == order


def test_order_customer_poin_rendah_ditawarkan_terakhir(db):
    sari = pesan_antar(db, SARI, menit_konfirmasi_lalu=10)  # menunggu lebih lama
    for _ in range(3):
        poin_service.catat_poin(db, SARI, "customer_batal_diantar", sari)  # Sari: 40
    budi = pesan_antar(db, BUDI, menit_konfirmasi_lalu=1)
    db.execute(
        "UPDATE lokasi_user SET waktu = ? WHERE user_id = ?", (_waktu(5), DRIVER_B)
    )

    assert poin_service.get_tawaran(DRIVER_A, db)["order_id"] == budi


def test_driver_offline_atau_sedang_mengantar_tidak_ditawari(db):
    sibuk = pesan_antar(db, SARI)
    db.execute(
        "UPDATE orders SET status = 'diantar', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(), sibuk),
    )
    db.execute(
        "UPDATE lokasi_user SET waktu = ? WHERE user_id = ?", (_waktu(3), DRIVER_B)
    )
    pesan_antar(db, BUDI)

    assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert poin_service.get_tawaran(DRIVER_B, db) is None


def test_lewati_pindah_ke_driver_berikutnya_dan_tidak_kembali(db):
    order = pesan_antar(db, BUDI)
    tawaran = poin_service.get_tawaran(DRIVER_A, db)
    poin_service.lewati_tawaran(DRIVER_A, tawaran["id"], db)

    assert poin_service.get_tawaran(DRIVER_B, db)["order_id"] == order
    assert poin_service.get_tawaran(DRIVER_A, db) is None
    with pytest.raises(ValueError):
        poin_service.lewati_tawaran(DRIVER_A, tawaran["id"], db)


def test_tawaran_kedaluwarsa_setelah_2_menit(db):
    order = pesan_antar(db, BUDI)
    tawaran = poin_service.get_tawaran(DRIVER_A, db)
    db.execute("UPDATE tawaran SET waktu = ? WHERE id = ?", (_waktu(3), tawaran["id"]))

    with pytest.raises(ValueError):
        poin_service.tandai_diterima(db, DRIVER_A, tawaran["id"])
    assert poin_service.get_tawaran(DRIVER_B, db)["order_id"] == order
    assert status_tawaran(db, tawaran["id"]) == "kedaluwarsa"


def test_order_dibatalkan_menghentikan_tawaran(db):
    order = pesan_antar(db, BUDI)
    tawaran = poin_service.get_tawaran(DRIVER_A, db)
    db.execute("UPDATE orders SET status = 'dibatalkan' WHERE id = ?", (order,))

    assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert status_tawaran(db, tawaran["id"]) == "kedaluwarsa"


def test_merchant_tanpa_lokasi_toko_tidak_dibagikan(db, rute_palsu):
    db.execute("DELETE FROM lokasi_user WHERE user_id = ?", (MERCHANT,))
    pesan_antar(db, BUDI)
    assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert rute_palsu == []


def test_isi_notifikasi_lengkap_tanpa_poin(db):
    pesan_antar(db, BUDI, jumlah=3)
    tawaran = poin_service.get_tawaran(DRIVER_A, db)

    assert tawaran["berat_total_gram"] == 1200  # 3 porsi x 400 g
    assert (tawaran["nama_menu"], tawaran["kategori"]) == (
        "Nasi Padang",
        "makanan berat",
    )
    assert (tawaran["alamat_antar"], tawaran["ongkir"]) == ("Jl. Mawar 2", 5000)
    assert (tawaran["jarak_meter"], tawaran["durasi_detik"]) == (4600, 1020)
    assert len(tawaran["legs"]) == 2
    assert 0 < tawaran["sisa_detik"] <= tawaran["batas_detik"] == 120
    assert not any("poin" in kunci for kunci in tawaran)


def test_terima_tawaran_lalu_rute_navigasi(db):
    order = pesan_antar(db, BUDI)
    tawaran = poin_service.get_tawaran(DRIVER_A, db)
    assert poin_service.tandai_diterima(db, DRIVER_A, tawaran["id"]) == order
    # bagian order_service (Peran 3): order berpindah ke driver
    db.execute(
        "UPDATE orders SET status = 'ditugaskan', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(), order),
    )

    rute = poin_service.get_rute_tugas(DRIVER_A, db)
    assert (rute["status"], len(rute["legs"])) == ("ke_merchant", 2)
    assert rute["tujuan"] == {"nama": "Warung", "alamat": "Jl. Kenanga 1"}
    assert poin_service.get_tawaran(DRIVER_A, db) is None  # sibuk, tidak ditawari

    db.execute("UPDATE orders SET status = 'diantar' WHERE id = ?", (order,))
    rute = poin_service.get_rute_tugas(DRIVER_A, db)
    assert (rute["status"], len(rute["legs"])) == ("ke_customer", 1)
    assert rute["tujuan"] == {"nama": "Budi", "alamat": "Jl. Mawar 2"}


def test_catat_poin_kejadian_tidak_dikenal_ditolak_tanpa_menulis(db):
    order = pesan_antar(db, BUDI)
    with pytest.raises(ValueError, match="kejadian tidak dikenal"):
        poin_service.catat_poin(db, BUDI, "customer_batal", order)
    assert db.execute("SELECT COUNT(*) FROM riwayat_poin").fetchone()[0] == 0


HITUNG_RUTE_ASLI = lokasi_service.hitung_rute  # diambil sebelum fixture memalsukannya


@pytest.fixture(autouse=True)
def bersihkan_jeda_gagal():
    poin_service._gagal.clear()


def test_google_dipanggil_di_luar_transaksi(db, monkeypatch):
    saat_dipanggil = []
    monkeypatch.setattr(
        lokasi_service,
        "hitung_rute",
        lambda titik: saat_dipanggil.append(db.in_transaction) or RUTE,
    )
    pesan_antar(db, BUDI)
    assert poin_service.get_tawaran(DRIVER_A, db) is not None
    assert saat_dipanggil == [False]


def test_satu_rute_gagal_tidak_menahan_order_lain(db, monkeypatch):
    sari = pesan_antar(db, SARI, menit_konfirmasi_lalu=10)  # dipasangkan ke driver A
    budi = pesan_antar(db, BUDI)  # dipasangkan ke driver B

    def rute(titik):
        if titik[0] == (-6.21, 106.8):  # posisi driver A
            raise ValueError("Gagal menghitung rute: tidak ada jalan")
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    assert poin_service.get_tawaran(DRIVER_B, db)["order_id"] == budi
    assert poin_service.get_tawaran(DRIVER_A, db) is None
    status = db.execute("SELECT status FROM orders WHERE id = ?", (sari,)).fetchone()[0]
    assert status == "dikonfirmasi"  # tetap menunggu driver


def test_tanpa_kunci_google_halaman_driver_tidak_error(db, monkeypatch, caplog):
    monkeypatch.setattr(lokasi_service, "hitung_rute", HITUNG_RUTE_ASLI)
    monkeypatch.delenv("GOOGLE_MAPS_API_KEY", raising=False)
    pesan_antar(db, BUDI)
    assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert "GOOGLE_MAPS_API_KEY" in caplog.text


def test_rute_gagal_tidak_dicoba_ulang_dalam_semenit(db, monkeypatch):
    panggilan = []

    def gagal(titik):
        panggilan.append(titik)
        raise ValueError("Gagal menghitung rute: tidak ada jalan")

    monkeypatch.setattr(lokasi_service, "hitung_rute", gagal)
    db.execute(
        "UPDATE lokasi_user SET waktu = ? WHERE user_id = ?", (_waktu(5), DRIVER_B)
    )
    pesan_antar(db, BUDI)
    for _ in range(3):  # tiga kali polling halaman Driver
        assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert len(panggilan) == 1


def test_order_batal_saat_rute_dihitung_tidak_jadi_ditawarkan(db, monkeypatch):
    order = pesan_antar(db, BUDI)

    def rute_sambil_batal(titik):
        db.execute("UPDATE orders SET status = 'dibatalkan' WHERE id = ?", (order,))
        db.commit()
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute_sambil_batal)
    assert poin_service.get_tawaran(DRIVER_A, db) is None
    assert db.execute("SELECT COUNT(*) FROM tawaran").fetchone()[0] == 0
