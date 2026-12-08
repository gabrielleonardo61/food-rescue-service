import json
import sqlite3
import threading
import time
from datetime import datetime, timedelta

import pytest

from database.connection import SCHEMA_PATH
from services import beranda_service, lokasi_service, poin_service, statistik_service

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


def terima_pendaftaran(conn, driver_id, kuartal="2026-Q4", status="diterima"):
    conn.execute(
        "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, "
        "alasan, waktu) VALUES (?, 'driver', ?, '{}', ?, ?, '2026-10-01T09:00:00')",
        (driver_id, kuartal, status, "[]" if status == "diterima" else '["x"]'),
    )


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
    for driver_id in (DRIVER_A, DRIVER_B):
        terima_pendaftaran(conn, driver_id)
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


def tawaran_untuk(driver_id, conn):
    """Satu putaran pembagian (pekerjaan penjadwal), lalu notifikasi driver ini."""
    poin_service.bagikan_tawaran(conn)
    return poin_service.get_tawaran(driver_id, conn)


def status_tawaran(conn, tawaran_id):
    return conn.execute(
        "SELECT status FROM tawaran WHERE id = ?", (tawaran_id,)
    ).fetchone()[0]


def test_catat_poin_dibatasi_0_sampai_100(db):
    order = pesan_antar(db, BUDI)
    poin_service.catat_poin(db, DRIVER_A, "antar_selesai", order)  # sudah 100
    for _ in range(8):
        poin_service.catat_poin(db, DRIVER_A, "driver_batal_diantar", order)
    assert poin_service._poin(db, DRIVER_A) == 0
    perubahan = [r[0] for r in db.execute("SELECT perubahan FROM riwayat_poin")]
    assert perubahan == [0, -15, -15, -15, -15, -15, -15, -10, 0]


def pesan_ambil(conn, customer_id):
    return conn.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan) "
        "VALUES (1, ?, 1, 'selesai', ?)",
        (customer_id, _waktu()),
    ).lastrowid


def test_bonus_pesanan_selesai_hanya_untuk_pesanan_antar(db):
    antar = pesan_antar(db, BUDI)
    poin_service.catat_poin(db, BUDI, "customer_batal_diantar", antar)  # 95
    poin_service.catat_poin(db, BUDI, "customer_batal_diantar", antar)  # 90
    poin_service.catat_poin(db, BUDI, "pesanan_selesai", pesan_ambil(db, BUDI))
    assert poin_service._poin(db, BUDI) == 90
    poin_service.catat_poin(db, BUDI, "pesanan_selesai", antar)
    assert poin_service._poin(db, BUDI) == 100


@pytest.mark.parametrize(
    "menit_ditugaskan, poin",
    [
        (4, 100),  # jeda salah pencet: batal tanpa sanksi
        (6, 95),
    ],
)
@pytest.mark.parametrize(
    "kejadian", ["customer_batal_ditugaskan", "customer_batal_diantar"]
)
def test_customer_batal_dalam_5_menit_tanpa_sanksi(
    db, kejadian, menit_ditugaskan, poin
):
    order = pesan_antar(db, BUDI)
    db.execute(
        "UPDATE orders SET status = 'ditugaskan', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(menit_ditugaskan), order),
    )
    poin_service.catat_poin(db, BUDI, kejadian, order)
    assert poin_service._poin(db, BUDI) == poin


def test_jeda_salah_pencet_hanya_untuk_customer(db):
    order = pesan_antar(db, BUDI)
    db.execute(
        "UPDATE orders SET status = 'ditugaskan', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(1), order),
    )
    poin_service.catat_poin(db, DRIVER_A, "driver_batal_ditugaskan", order)
    assert poin_service._poin(db, DRIVER_A) == 90


def test_catat_poin_order_tidak_ada_ditolak(db):
    with pytest.raises(ValueError, match="order tidak ditemukan"):
        poin_service.catat_poin(db, BUDI, "pesanan_selesai", 999)


def test_tawaran_ke_driver_berpoin_tertinggi(db, rute_palsu):
    order = pesan_antar(db, BUDI)
    poin_service.catat_poin(db, DRIVER_A, "driver_batal_ditugaskan", order)  # A: 90

    assert tawaran_untuk(DRIVER_A, db) is None
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order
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
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order


def driver_b_offline(conn):
    conn.execute("DELETE FROM lokasi_user WHERE user_id = ?", (DRIVER_B,))


def test_order_customer_berpoin_lebih_tinggi_didahulukan(db):
    sari = pesan_antar(db, SARI, menit_konfirmasi_lalu=3)  # menunggu lebih lama
    poin_service.catat_poin(db, SARI, "customer_batal_diantar", sari)  # Sari: 95
    budi = pesan_antar(db, BUDI, menit_konfirmasi_lalu=1)
    driver_b_offline(db)

    assert tawaran_untuk(DRIVER_A, db)["order_id"] == budi


def test_poin_customer_sama_yang_lebih_dulu_dikonfirmasi_didahulukan(db):
    pesan_antar(db, BUDI, menit_konfirmasi_lalu=1)
    sari = pesan_antar(db, SARI, menit_konfirmasi_lalu=3)
    driver_b_offline(db)

    assert tawaran_untuk(DRIVER_A, db)["order_id"] == sari


def test_driver_tetap_online_walau_posisinya_lama(db):
    # HP ditutup: posisi berhenti dikirim, tetapi status hanya berubah lewat tombol.
    db.execute("UPDATE lokasi_user SET waktu = ?", (_waktu(24 * 60),))
    order = pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_A, db)["order_id"] == order


def test_driver_offline_atau_sedang_mengantar_tidak_ditawari(db):
    sibuk = pesan_antar(db, SARI)
    db.execute(
        "UPDATE orders SET status = 'diantar', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(), sibuk),
    )
    driver_b_offline(db)
    pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_A, db) is None
    assert tawaran_untuk(DRIVER_B, db) is None


def test_lewati_pindah_ke_driver_berikutnya_dan_tidak_kembali(db):
    order = pesan_antar(db, BUDI)
    tawaran = tawaran_untuk(DRIVER_A, db)
    poin_service.lewati_tawaran(DRIVER_A, tawaran["id"], db)

    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order
    assert tawaran_untuk(DRIVER_A, db) is None
    with pytest.raises(ValueError):
        poin_service.lewati_tawaran(DRIVER_A, tawaran["id"], db)


def test_driver_offline_tawarannya_langsung_pindah_tanpa_sanksi(db):
    order = pesan_antar(db, BUDI)
    tawaran = tawaran_untuk(DRIVER_A, db)
    poin_service.driver_offline(DRIVER_A, db)

    assert status_tawaran(db, tawaran["id"]) == "dilewati"
    # Dibagikan saat itu juga, tanpa menunggu putaran penjadwal.
    assert poin_service.get_tawaran(DRIVER_B, db)["order_id"] == order
    assert lokasi_service.get_lokasi(DRIVER_A, db) is None
    assert poin_service._poin(db, DRIVER_A) == 100

    pesan_antar(db, SARI)  # driver A bebas, tetapi offline: tidak ditawari
    assert tawaran_untuk(DRIVER_A, db) is None


def test_driver_offline_tidak_menghapus_titik_toko(db):
    poin_service.driver_offline(MERCHANT, db)
    assert lokasi_service.get_lokasi(MERCHANT, db) is not None


def test_driver_offline_saat_rute_dihitung_tidak_jadi_ditawari(db, monkeypatch):
    pesan_antar(db, BUDI)
    driver_b_offline(db)

    def rute_sambil_offline(titik):
        poin_service.driver_offline(DRIVER_A, db)
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute_sambil_offline)
    assert tawaran_untuk(DRIVER_A, db) is None
    assert db.execute("SELECT COUNT(*) FROM tawaran").fetchone()[0] == 0


def test_tekan_keenam_dalam_10_menit_mengunci_online_offline_5_menit():
    for _ in range(5):
        assert poin_service.catat_ganti_status(DRIVER_A) is None
    assert poin_service.catat_ganti_status(DRIVER_A) == 300  # tekan keenam berlaku
    with pytest.raises(ValueError, match="dalam 5 menit"):
        poin_service.catat_ganti_status(DRIVER_A)
    assert poin_service.catat_ganti_status(DRIVER_B) is None  # driver lain tidak ikut

    # 5 menit berlalu: tidak terkunci lagi dan hitungan mulai dari nol, karena tekan
    # yang ditolak tidak dihitung.
    poin_service._terkunci_sampai[DRIVER_A] -= 301
    for _ in range(5):
        assert poin_service.catat_ganti_status(DRIVER_A) is None
    assert poin_service.catat_ganti_status(DRIVER_A) == 300


def test_tekan_yang_lewat_10_menit_tidak_dihitung():
    for _ in range(5):
        poin_service.catat_ganti_status(DRIVER_A)
    poin_service._ganti_status[DRIVER_A][0] -= 601  # tekan pertama lewat 10 menit
    assert poin_service.catat_ganti_status(DRIVER_A) is None
    assert poin_service.catat_ganti_status(DRIVER_A) == 300


def test_tawaran_kedaluwarsa_setelah_30_detik(db):
    order = pesan_antar(db, BUDI)
    tawaran = tawaran_untuk(DRIVER_A, db)
    db.execute(
        "UPDATE tawaran SET waktu = ? WHERE id = ?", (_waktu(31 / 60), tawaran["id"])
    )

    with pytest.raises(ValueError):
        poin_service.tandai_diterima(db, DRIVER_A, tawaran["id"])
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order
    assert status_tawaran(db, tawaran["id"]) == "kedaluwarsa"


def test_order_dibatalkan_menghentikan_tawaran(db):
    order = pesan_antar(db, BUDI)
    tawaran = tawaran_untuk(DRIVER_A, db)
    db.execute("UPDATE orders SET status = 'dibatalkan' WHERE id = ?", (order,))

    assert tawaran_untuk(DRIVER_A, db) is None
    assert status_tawaran(db, tawaran["id"]) == "kedaluwarsa"


def test_merchant_tanpa_lokasi_toko_tidak_dibagikan(db, rute_palsu):
    db.execute("DELETE FROM lokasi_user WHERE user_id = ?", (MERCHANT,))
    pesan_antar(db, BUDI)
    assert tawaran_untuk(DRIVER_A, db) is None
    assert rute_palsu == []


def test_isi_notifikasi_lengkap_tanpa_poin(db):
    pesan_antar(db, BUDI, jumlah=3)
    tawaran = tawaran_untuk(DRIVER_A, db)

    assert tawaran["berat_total_gram"] == 1200  # 3 porsi x 400 g
    assert (tawaran["nama_menu"], tawaran["kategori"]) == (
        "Nasi Padang",
        "makanan berat",
    )
    # bagian driver: 90% dari ongkir Rp5.000
    assert (tawaran["alamat_antar"], tawaran["pendapatan"]) == ("Jl. Mawar 2", 4500)
    assert (tawaran["jarak_meter"], tawaran["durasi_detik"]) == (4600, 1020)
    assert len(tawaran["legs"]) == 2
    assert 0 < tawaran["sisa_detik"] <= tawaran["batas_detik"] == 30
    assert not any("poin" in kunci for kunci in tawaran)


def test_terima_tawaran_lalu_rute_navigasi(db):
    order = pesan_antar(db, BUDI)
    tawaran = tawaran_untuk(DRIVER_A, db)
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
    assert tawaran_untuk(DRIVER_A, db) is None  # sibuk, tidak ditawari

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
    assert tawaran_untuk(DRIVER_A, db) is not None
    assert saat_dipanggil == [False]


def test_satu_rute_gagal_tidak_menahan_order_lain(db, monkeypatch):
    sari = pesan_antar(db, SARI, menit_konfirmasi_lalu=3)  # dipasangkan ke driver A
    budi = pesan_antar(db, BUDI)  # dipasangkan ke driver B

    def rute(titik):
        if titik[0] == (-6.21, 106.8):  # posisi driver A
            raise ValueError("Gagal menghitung rute: tidak ada jalan")
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == budi
    assert tawaran_untuk(DRIVER_A, db) is None
    status = db.execute("SELECT status FROM orders WHERE id = ?", (sari,)).fetchone()[0]
    assert status == "dikonfirmasi"  # tetap menunggu driver


def test_tanpa_kunci_google_halaman_driver_tidak_error(db, monkeypatch, caplog):
    monkeypatch.setattr(lokasi_service, "hitung_rute", HITUNG_RUTE_ASLI)
    monkeypatch.delenv("GOOGLE_MAPS_API_KEY", raising=False)
    pesan_antar(db, BUDI)
    assert tawaran_untuk(DRIVER_A, db) is None
    assert "GOOGLE_MAPS_API_KEY" in caplog.text


def test_rute_gagal_tidak_dicoba_ulang_dalam_semenit(db, monkeypatch):
    panggilan = []

    def gagal(titik):
        panggilan.append(titik)
        raise ValueError("Gagal menghitung rute: tidak ada jalan")

    monkeypatch.setattr(lokasi_service, "hitung_rute", gagal)
    driver_b_offline(db)
    pesan_antar(db, BUDI)
    for _ in range(3):  # tiga kali polling halaman Driver
        assert tawaran_untuk(DRIVER_A, db) is None
    assert len(panggilan) == 1


def test_catatan_rute_gagal_yang_sudah_lewat_jeda_dibersihkan(db):
    sekarang = time.monotonic()
    poin_service._gagal[(998, 998)] = sekarang + 60  # masih dalam jeda
    poin_service._gagal[(999, 999)] = sekarang - 1  # jeda sudah lewat
    poin_service.bagikan_tawaran(db)
    assert list(poin_service._gagal) == [(998, 998)]


def test_order_batal_saat_rute_dihitung_tidak_jadi_ditawarkan(db, monkeypatch):
    order = pesan_antar(db, BUDI)

    def rute_sambil_batal(titik):
        db.execute("UPDATE orders SET status = 'dibatalkan' WHERE id = ?", (order,))
        db.commit()
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute_sambil_batal)
    assert tawaran_untuk(DRIVER_A, db) is None
    assert db.execute("SELECT COUNT(*) FROM tawaran").fetchone()[0] == 0


def test_driver_dengan_rute_lebih_dari_20_km_tidak_ditawari(db, monkeypatch):
    panggilan = []

    def rute(titik):
        panggilan.append(titik[0])
        jarak = 20_001 if titik[0] == (-6.21, 106.8) else 20_000  # A jauh, B pas batas
        return {**RUTE, "jarak_meter": jarak}

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    order = pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_A, db) is None
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order
    assert tawaran_untuk(DRIVER_A, db) is None
    assert panggilan.count((-6.21, 106.8)) == 1  # tidak dihitung ulang ke Google
    status = db.execute(
        "SELECT status FROM tawaran WHERE driver_id = ?", (DRIVER_A,)
    ).fetchone()[0]
    assert status == "terlalu_jauh"


def test_driver_jauh_tetap_bisa_ditawari_order_lain(db, monkeypatch):
    jauh = pesan_antar(db, BUDI)
    driver_b_offline(db)

    def rute(titik):
        return {**RUTE, "jarak_meter": 25_000 if titik[-1] == (-6.25, 106.82) else 3000}

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute)
    assert tawaran_untuk(DRIVER_A, db) is None
    dekat = db.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, waktu_pesan, "
        "waktu_konfirmasi, metode, alamat_antar, lat_antar, lng_antar, ongkir) "
        "VALUES (1, ?, 1, 'dikonfirmasi', ?, ?, 'antar', 'Jl. Dekat', -6.205, 106.8, "
        "8000)",
        (SARI, _waktu(), _waktu()),
    ).lastrowid
    assert tawaran_untuk(DRIVER_A, db)["order_id"] == dekat
    assert jauh != dekat


def test_driver_jauh_garis_lurus_tidak_ditanyakan_ke_google(db, rute_palsu):
    # A (id lebih kecil) biasanya didahulukan, tetapi sekitar 28 km dari toko.
    db.execute("UPDATE lokasi_user SET lat = -6.45 WHERE user_id = ?", (DRIVER_A,))
    order = pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order  # putaran pertama
    assert all(titik[0] != (-6.45, 106.8) for titik in rute_palsu)
    assert (
        db.execute(
            "SELECT COUNT(*) FROM tawaran WHERE driver_id = ?", (DRIVER_A,)
        ).fetchone()[0]
        == 0
    )


def test_get_tawaran_hanya_membaca(db, rute_palsu):
    order = pesan_antar(db, BUDI)

    assert poin_service.get_tawaran(DRIVER_A, db) is None  # belum ada putaran
    assert rute_palsu == []
    assert db.execute("SELECT COUNT(*) FROM tawaran").fetchone()[0] == 0
    poin_service.bagikan_tawaran(db)
    assert poin_service.get_tawaran(DRIVER_A, db)["order_id"] == order


def stok_listing(conn):
    return conn.execute("SELECT stok, status FROM listings WHERE id = 1").fetchone()


def status_order(conn, order_id):
    return conn.execute(
        "SELECT status FROM orders WHERE id = ?", (order_id,)
    ).fetchone()[0]


def test_order_tanpa_driver_5_menit_batal_otomatis_dan_stok_kembali(db):
    db.execute("UPDATE listings SET stok = 0, status = 'habis' WHERE id = 1")
    lama = pesan_antar(db, BUDI, menit_konfirmasi_lalu=5, jumlah=2)
    baru = pesan_antar(db, SARI, menit_konfirmasi_lalu=4, jumlah=1)
    ambil = db.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, pickup_code, "
        "waktu_pesan, waktu_konfirmasi) VALUES (1, ?, 1, 'dikonfirmasi', 'ABC234', ?, ?)",
        (BUDI, _waktu(30), _waktu(30)),
    ).lastrowid

    tawaran = tawaran_untuk(DRIVER_A, db)

    assert status_order(db, lama) == "kedaluwarsa"
    assert tuple(stok_listing(db)) == (2, "aktif")
    assert tawaran["order_id"] == baru  # order yang masih dalam 5 menit tetap jalan
    assert status_order(db, ambil) == "dikonfirmasi"  # ambil sendiri tidak terpengaruh
    assert db.execute("SELECT COUNT(*) FROM riwayat_poin").fetchone()[0] == 0


def test_batal_otomatis_mengakhiri_tawaran_yang_sedang_aktif(db):
    order = pesan_antar(db, BUDI, menit_konfirmasi_lalu=4)
    tawaran = tawaran_untuk(DRIVER_A, db)
    db.execute(
        "UPDATE orders SET waktu_konfirmasi = ? WHERE id = ?", (_waktu(6), order)
    )

    assert tawaran_untuk(DRIVER_A, db) is None
    assert status_tawaran(db, tawaran["id"]) == "kedaluwarsa"
    with pytest.raises(ValueError):
        poin_service.tandai_diterima(db, DRIVER_A, tawaran["id"])


def driver_batal(conn, order_id, menit_lalu=0):
    """Hasil order_service.batalkan_tugas: driver dilepas, customer diminta memilih."""
    conn.execute(
        "UPDATE orders SET status = 'menunggu_customer', driver_id = NULL, "
        "waktu_ditugaskan = NULL, waktu_konfirmasi = ? WHERE id = ?",
        (_waktu(menit_lalu), order_id),
    )


def test_driver_batal_order_dijeda_sampai_customer_melanjutkan(db):
    order = pesan_antar(db, BUDI)
    poin_service.tandai_diterima(db, DRIVER_A, tawaran_untuk(DRIVER_A, db)["id"])
    db.execute(
        "UPDATE orders SET status = 'ditugaskan', driver_id = ?, waktu_ditugaskan = ? "
        "WHERE id = ?",
        (DRIVER_A, _waktu(), order),
    )
    driver_batal(db, order)

    assert tawaran_untuk(DRIVER_B, db) is None  # belum ditawarkan sebelum dijawab

    # customer melanjutkan (order_service.lanjutkan_pencarian): 5 menit baru
    db.execute(
        "UPDATE orders SET status = 'dikonfirmasi', waktu_konfirmasi = ? WHERE id = ?",
        (_waktu(), order),
    )
    assert tawaran_untuk(DRIVER_A, db) is None  # driver yang batal tidak ditawari lagi
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order


@pytest.mark.parametrize(
    "menit_menunggu, status, stok",
    [(4, "menunggu_customer", 10), (5, "kedaluwarsa", 12)],
)
def test_customer_tidak_menjawab_5_menit_batal_tanpa_sanksi(
    db, menit_menunggu, status, stok
):
    order = pesan_antar(db, BUDI, jumlah=2)
    driver_batal(db, order, menit_lalu=menit_menunggu)

    kejadian = poin_service.bagikan_tawaran(db)

    assert status_order(db, order) == status
    assert stok_listing(db)[0] == stok
    assert db.execute("SELECT COUNT(*) FROM riwayat_poin").fetchone()[0] == 0
    if status == "kedaluwarsa":
        assert kejadian == [
            {
                "jenis": "tanpa_jawaban",
                "order_id": order,
                "user_id": BUDI,
                "judul": "Pesanan dibatalkan",
                "isi": "Pesanan dibatalkan karena pencarian driver baru tidak "
                "dilanjutkan dalam 5 menit.",
            },
            {
                "jenis": "tanpa_jawaban",
                "order_id": order,
                "user_id": MERCHANT,
                "judul": "Pesanan dibatalkan",
                "isi": f"Pesanan #{order} batal karena pencarian driver baru tidak "
                "dilanjutkan. Stok sudah dikembalikan.",
            },
        ]


def tugas_berjalan(conn, menit_ditugaskan, jarak_ke_merchant, menit_diantar=None):
    """Order yang sudah diterima driver A, dengan rute ke merchant sepanjang jarak."""
    order = pesan_antar(conn, BUDI)
    rute = [
        {"jarak_meter": jarak_ke_merchant, "durasi_detik": 600, "polyline": "a"},
        {"jarak_meter": 3000, "durasi_detik": 600, "polyline": "b"},
    ]
    conn.execute(
        "INSERT INTO tawaran (order_id, driver_id, status, waktu, jarak_meter, "
        "durasi_detik, rute) VALUES (?, ?, 'diterima', ?, 0, 0, ?)",
        (order, DRIVER_A, _waktu(menit_ditugaskan), json.dumps(rute)),
    )
    conn.execute(
        "UPDATE orders SET status = ?, driver_id = ?, waktu_ditugaskan = ?, "
        "waktu_diantar = ? WHERE id = ?",
        (
            "ditugaskan" if menit_diantar is None else "diantar",
            DRIVER_A,
            _waktu(menit_ditugaskan),
            None if menit_diantar is None else _waktu(menit_diantar),
            order,
        ),
    )
    return order


@pytest.mark.parametrize(
    "menit_ditugaskan, jarak_ke_merchant, menit_diantar, telat",
    [
        (9, 1200, None, False),  # batas minimal 10 menit
        (11, 1200, None, True),
        (14, 5000, None, False),  # 5 km x 3 menit = 15 menit
        (16, 5000, None, True),
        (30, 5000, 14, True),  # sampai merchant 16 menit setelah menerima order
        (30, 5000, 16, False),  # sampai merchant 14 menit setelah menerima order
    ],
)
def test_driver_telat_ke_merchant_kena_sanksi_sekali(
    db, menit_ditugaskan, jarak_ke_merchant, menit_diantar, telat
):
    order = tugas_berjalan(db, menit_ditugaskan, jarak_ke_merchant, menit_diantar)
    for _ in range(2):  # dua kali polling: sanksi tetap sekali
        tawaran_untuk(DRIVER_B, db)

    assert poin_service._poin(db, DRIVER_A) == (95 if telat else 100)
    assert status_order(db, order) in ("ditugaskan", "diantar")  # tetap berlanjut


def test_sanksi_gagal_terkirim_untuk_driver(db):
    order = pesan_antar(db, BUDI)
    poin_service.catat_poin(db, DRIVER_A, "antar_gagal_terkirim", order)
    assert poin_service._poin(db, DRIVER_A) == 90


@pytest.mark.parametrize(
    "pendaftaran",
    [
        [],  # belum pernah mendaftar
        [("2026-Q4", "ditolak")],
        [("2026-Q3", "diterima"), ("2026-Q4", "ditolak")],  # pengajuan terakhir ditolak
    ],
)
def test_hanya_driver_yang_diterima_ditawari_order(db, pendaftaran):
    db.execute("DELETE FROM pendaftaran WHERE user_id = ?", (DRIVER_A,))
    for kuartal, status in pendaftaran:
        terima_pendaftaran(db, DRIVER_A, kuartal, status)
    order = pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_A, db) is None
    assert tawaran_untuk(DRIVER_B, db)["order_id"] == order


def test_driver_ditolak_lalu_diterima_kuartal_berikutnya_ditawari(db):
    db.execute("DELETE FROM pendaftaran WHERE user_id = ?", (DRIVER_A,))
    terima_pendaftaran(db, DRIVER_A, "2026-Q3", "ditolak")
    terima_pendaftaran(db, DRIVER_A, "2026-Q4", "diterima")
    order = pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_A, db)["order_id"] == order


# ---------- pembagian berbasis kejadian dan notifikasi push (bagian D) ----------

TAWARAN_BARU = {
    "jenis": "tawaran_baru",
    "judul": "Order baru masuk",
    "isi": "Terima dalam 30 detik sebelum order dialihkan ke driver lain.",
}


@pytest.fixture
def terkirim(monkeypatch):
    """Pengirim push palsu; daftar ini berisi semua kejadian yang dikirim."""
    daftar = []
    monkeypatch.setattr(poin_service, "_pengirim", None)  # dipulihkan setelah test
    poin_service.atur_pengirim_push(daftar.extend)
    return daftar


def test_tawaran_baru_jadi_kejadian_untuk_driver_sekali_saja(db, terkirim):
    order = pesan_antar(db, BUDI)
    driver_b_offline(db)

    kejadian = poin_service.bagikan_tawaran(db)
    assert kejadian == [{**TAWARAN_BARU, "user_id": DRIVER_A, "order_id": order}]
    assert terkirim == kejadian
    assert poin_service.bagikan_tawaran(db) == []  # tidak ada notifikasi ganda
    assert "poin" not in json.dumps(kejadian).lower()


def test_tawaran_habis_30_detik_kejadian_untuk_driver_berikutnya(db, terkirim):
    order = pesan_antar(db, BUDI)
    poin_service.bagikan_tawaran(db)  # ke driver A
    db.execute("UPDATE tawaran SET waktu = ?", (_waktu(31 / 60),))

    assert poin_service.bagikan_tawaran(db) == [
        {**TAWARAN_BARU, "user_id": DRIVER_B, "order_id": order}
    ]


def test_lewati_langsung_ditawarkan_ke_driver_berikutnya(db, terkirim):
    order = pesan_antar(db, BUDI)
    tawaran = tawaran_untuk(DRIVER_A, db)
    poin_service.lewati_tawaran(DRIVER_A, tawaran["id"], db)

    assert [k["user_id"] for k in terkirim] == [DRIVER_A, DRIVER_B]
    aktif = db.execute(
        "SELECT driver_id FROM tawaran WHERE order_id = ? AND status = 'aktif'",
        (order,),
    ).fetchone()
    assert aktif[0] == DRIVER_B  # tanpa menunggu putaran berikutnya


def test_driver_terlalu_jauh_tidak_mendapat_notifikasi(db, terkirim, monkeypatch):
    monkeypatch.setattr(
        lokasi_service, "hitung_rute", lambda titik: {**RUTE, "jarak_meter": 25_000}
    )
    pesan_antar(db, BUDI)
    driver_b_offline(db)

    assert poin_service.bagikan_tawaran(db) == []
    assert terkirim == []


def test_order_tanpa_driver_kejadian_untuk_customer_dan_merchant(db, terkirim):
    order = pesan_antar(db, BUDI, menit_konfirmasi_lalu=6, jumlah=2)

    kejadian = poin_service.bagikan_tawaran(db)
    assert kejadian == [
        {
            "jenis": "tanpa_driver",
            "order_id": order,
            "user_id": BUDI,
            "judul": "Pesanan dibatalkan",
            "isi": "Sedang tidak ada driver.",
        },
        {
            "jenis": "tanpa_driver",
            "order_id": order,
            "user_id": MERCHANT,
            "judul": "Pesanan dibatalkan",
            "isi": f"Pesanan #{order} batal karena tidak ada driver. "
            "Stok sudah dikembalikan.",
        },
    ]
    assert poin_service.bagikan_tawaran(db) == []
    assert stok_listing(db)[0] == 12  # 10 + 2, dikembalikan sekali


def test_pengirim_push_gagal_tidak_menghentikan_pembagian(db, monkeypatch, caplog):
    def rusak(kejadian):
        raise ConnectionError("Firebase tidak bisa dihubungi")

    monkeypatch.setattr(poin_service, "_pengirim", rusak)
    order = pesan_antar(db, BUDI)

    assert tawaran_untuk(DRIVER_A, db)["order_id"] == order
    assert "Notifikasi push gagal dikirim" in caplog.text


def test_putaran_yang_sedang_berjalan_tidak_diulang_bersamaan(db, rute_palsu):
    pesan_antar(db, BUDI)
    with poin_service._kunci_bagikan:  # seolah penjadwal sedang membagikan
        assert poin_service.bagikan_tawaran(db) == []
        assert tawaran_untuk(DRIVER_A, db) is None
    assert rute_palsu == []
    assert tawaran_untuk(DRIVER_A, db) is not None  # kunci dilepas


def test_dua_thread_membagikan_bersamaan_google_dipanggil_sekali(
    tmp_path, monkeypatch, db
):
    from database import connection

    # salin isi db in-memory ke file, supaya dua thread memakai database sungguhan
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "bersama.db"))
    pesan_antar(db, BUDI)
    db.commit()
    file_db = sqlite3.connect(connection.DB_PATH)
    db.backup(file_db)
    file_db.close()

    mulai = threading.Barrier(2)

    panggilan = []

    def rute_lambat(titik):
        panggilan.append(titik)
        time.sleep(0.3)  # Google lambat: putaran kedua datang saat yang pertama jalan
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute_lambat)
    hasil = []

    def bagikan():
        mulai.wait()
        hasil.append(poin_service.bagikan_tawaran())

    threads = [threading.Thread(target=bagikan) for _ in range(2)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()

    assert sorted(len(k) for k in hasil) == [0, 1]
    assert len(panggilan) == 1  # tanpa kunci, rute yang sama ditagih Google dua kali
    conn = connection.get_connection()
    assert conn.execute("SELECT COUNT(*) FROM tawaran").fetchone()[0] == 1
    conn.close()


def test_driver_dibaca_sekali_per_putaran(db, rute_palsu):
    for customer in (BUDI, SARI, BUDI):
        pesan_antar(db, customer)
    perintah = []
    db.set_trace_callback(perintah.append)
    poin_service.bagikan_tawaran(db)
    db.set_trace_callback(None)

    assert sum("JOIN lokasi_user ld" in sql for sql in perintah) == 1
    assert len(rute_palsu) == 2  # 3 order, 2 driver: tiap driver satu tawaran


def test_query_rutin_memakai_indeks(db):
    """Putaran tawaran (tiap 5 detik), statistik driver, dan beranda tidak membaca
    seluruh tabel yang terus bertambah."""
    pesan_antar(db, BUDI)  # order menunggu, jadi _driver_terbaik ikut berjalan
    perintah = []
    db.set_trace_callback(perintah.append)
    poin_service.bagikan_tawaran(db)
    statistik_service.get_statistik_driver(DRIVER_A, db)
    beranda_service.get_beranda(BUDI, -6.2, 106.8, conn=db)
    db.set_trace_callback(None)

    rencana = " ".join(
        baris[3]
        for sql in perintah
        if sql.split()[0].upper() in ("SELECT", "UPDATE", "INSERT")
        # Python lama mengirim SQL dengan "?" ke trace; rencananya tidak bergantung nilai
        for baris in db.execute("EXPLAIN QUERY PLAN " + sql, [None] * sql.count("?"))
    )
    for indeks in (
        "users_per_role",
        "listings_per_status",
        "orders_per_status",
        "orders_per_driver",
        "orders_per_customer",
        "riwayat_poin_per_user",
        "riwayat_poin_per_order",
        "tawaran_per_status",
    ):
        assert f"INDEX {indeks}" in rencana
