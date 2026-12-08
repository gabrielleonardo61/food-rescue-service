"""Test integrasi alur pesanan (Peran 3). Google dan Firebase dipalsukan."""

import sqlite3
from datetime import datetime, timedelta

import pytest

from database import connection
from services import (
    auth_service,
    listing_service,
    lokasi_service,
    order_service,
    poin_service,
)
from services.db_utils import transaction
from services.food_item_service import add_food_item

TOKO = (-6.20, 106.80)
CUSTOMER_LOKASI = (-6.25, 106.82)
RUTE = {
    "jarak_meter": 3000,
    "durasi_detik": 600,
    "legs": [
        {"jarak_meter": 1000, "durasi_detik": 200, "polyline": "a"},
        {"jarak_meter": 2000, "durasi_detik": 400, "polyline": "b"},
    ],
}


def _waktu(menit_lalu=0):
    return (datetime.now() - timedelta(minutes=menit_lalu)).isoformat(
        timespec="seconds"
    )


def terima(conn, user_id, role, kuartal="2026-Q4"):
    conn.execute(
        "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, "
        "alasan, waktu) VALUES (?, ?, ?, '{}', 'diterima', '[]', ?)",
        (user_id, role, kuartal, _waktu()),
    )


@pytest.fixture
def data(tmp_path, monkeypatch):
    """Database sementara berisi merchant, customer, driver, dan satu listing."""
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "test.db"))
    connection.init_db()
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)

    merchant = auth_service.register("Toko", "toko@test.id", "rahasia123", "merchant")
    customer = auth_service.register("Budi", "budi@test.id", "rahasia123", "customer")
    driver = auth_service.register("Dedi", "dedi@test.id", "rahasia123", "driver")
    with transaction() as conn:
        terima(conn, merchant.id, "merchant")
        terima(conn, driver.id, "driver")
    lokasi_service.simpan_lokasi(merchant.id, *TOKO)
    lokasi_service.simpan_lokasi(driver.id, -6.21, 106.80)
    item_id = add_food_item(merchant.id, "Roti", "Snack", 10000)
    listing_id = listing_service.create_listing(
        merchant.id, item_id, 5000, 3, datetime.now() + timedelta(hours=2)
    )
    return merchant, customer, driver, listing_id


def baca(sql, *params):
    with transaction() as conn:
        return conn.execute(sql, params).fetchone()


def stok():
    return baca("SELECT stok FROM listings")["stok"]


def status(order_id):
    return baca("SELECT status FROM orders WHERE id = ?", order_id)["status"]


def poin_driver_dan_customer(user_id):
    return baca(
        "SELECT COALESCE(SUM(perubahan), 0) AS n FROM riwayat_poin WHERE user_id = ?",
        user_id,
    )["n"]


def pesan_antar(customer, listing_id, jumlah=1):
    return order_service.create_order(
        customer.id, listing_id, jumlah, "antar", "Jl. Mawar 2", *CUSTOMER_LOKASI
    )


def antar_ditugaskan(data):
    """Order antar yang sudah diterima driver (status ditugaskan)."""
    merchant, customer, driver, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    order_service.confirm_order(merchant.id, order_id)
    tawaran = poin_service.get_tawaran(driver.id)
    assert tawaran is not None and tawaran["order_id"] == order_id
    order_service.terima_tawaran(driver.id, tawaran["id"])
    return order_id


def lewati_jeda_salah_pencet(order_id):
    with transaction() as conn:
        conn.execute(
            "UPDATE orders SET waktu_ditugaskan = ? WHERE id = ?",
            (_waktu(10), order_id),
        )


def tandai_diantar(merchant, order_id):
    code = baca("SELECT pickup_code FROM orders WHERE id = ?", order_id)["pickup_code"]
    order_service.verify_pickup(merchant.id, code)


# --- akun --------------------------------------------------------------------


def test_login(data):
    assert auth_service.login("BUDI@test.id", "rahasia123").role == "customer"
    assert auth_service.login("budi@test.id", "salah") is None


def test_duplicate_email(data):
    with pytest.raises(ValueError):
        auth_service.register("B", "budi@test.id", "rahasia123", "customer")


def test_role_driver_bisa_login(data):
    assert auth_service.login("dedi@test.id", "rahasia123").role == "driver"


# --- pesanan ambil -----------------------------------------------------------


def test_alur_ambil(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 2)
    assert stok() == 1
    assert baca("SELECT pickup_code FROM orders")["pickup_code"] is None

    code = order_service.confirm_order(merchant.id, order_id)
    hasil = order_service.verify_pickup(merchant.id, code.lower())
    assert hasil["status"] == "selesai"
    assert hasil["sudah_diverifikasi"] == 1
    assert hasil["waktu_selesai"] is not None
    with pytest.raises(ValueError):
        order_service.verify_pickup(merchant.id, code)
    with pytest.raises(ValueError):
        order_service.cancel_order(customer.id, order_id)


@pytest.mark.parametrize("jumlah", [0, -1, 4])
def test_jumlah_tidak_valid(data, jumlah):
    _, customer, _, listing_id = data
    with pytest.raises(ValueError):
        order_service.create_order(customer.id, listing_id, jumlah)
    assert stok() == 3


def test_habis_lalu_batal_mengembalikan_stok_sekali(data):
    _, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 3)
    assert baca("SELECT status FROM listings")["status"] == "habis"
    order_service.cancel_order(customer.id, order_id)
    assert (stok(), baca("SELECT status FROM listings")["status"]) == (3, "aktif")
    with pytest.raises(ValueError):
        order_service.cancel_order(customer.id, order_id)
    assert stok() == 3


def test_merchant_tolak_mengembalikan_stok(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 1)
    order_service.reject_order(merchant.id, order_id)
    assert status(order_id) == "dibatalkan"
    assert stok() == 3


def test_orang_lain_tidak_bisa_mengubah_order(data):
    merchant, customer, _, listing_id = data
    lain = auth_service.register("Lain", "lain@test.id", "rahasia123", "merchant")
    asing = auth_service.register("Ani", "ani@test.id", "rahasia123", "customer")
    order_id = order_service.create_order(customer.id, listing_id, 1)
    with pytest.raises(ValueError):
        order_service.confirm_order(lain.id, order_id)
    with pytest.raises(ValueError):
        order_service.reject_order(lain.id, order_id)
    with pytest.raises(ValueError):
        order_service.cancel_order(asing.id, order_id)
    code = order_service.confirm_order(merchant.id, order_id)
    with pytest.raises(ValueError):
        order_service.verify_pickup(lain.id, code)


def test_hanya_customer_bisa_memesan(data):
    merchant, _, driver, listing_id = data
    for pemesan in (merchant, driver):
        with pytest.raises(ValueError):
            order_service.create_order(pemesan.id, listing_id, 1)


def test_listing_merchant_belum_diterima_tidak_tampil_dan_tidak_bisa_dipesan(data):
    _, customer, _, listing_id = data
    with transaction() as conn:
        conn.execute("DELETE FROM pendaftaran WHERE role_diajukan = 'merchant'")
    assert listing_service.get_available_listings() == []
    with pytest.raises(ValueError):
        order_service.create_order(customer.id, listing_id, 1)


def test_validasi_listing(data):
    merchant, customer, _, _ = data
    item_id = baca("SELECT id FROM food_items")["id"]
    depan = datetime.now() + timedelta(hours=1)
    for args in [
        (customer.id, item_id, 5000, 1, depan),  # bukan pemilik menu
        (merchant.id, item_id, 20000, 1, depan),  # di atas harga normal
        (merchant.id, item_id, 5000, 0, depan),
        (merchant.id, item_id, 5000, 1, datetime.now() - timedelta(minutes=1)),
    ]:
        with pytest.raises(ValueError):
            listing_service.create_listing(*args)


def test_kedaluwarsa_ambil(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 1)
    code = order_service.confirm_order(merchant.id, order_id)
    with transaction() as conn:
        conn.execute("UPDATE listings SET batas_waktu_pengambilan = ?", (_waktu(1),))
    assert order_service.get_customer_orders(customer.id)[0]["status"] == "kedaluwarsa"
    with pytest.raises(ValueError):
        order_service.verify_pickup(merchant.id, code)
    with pytest.raises(ValueError):
        order_service.create_order(customer.id, listing_id, 1)


# --- pesanan antar -----------------------------------------------------------


def test_antar_menyimpan_alamat_lokasi_dan_ongkir(data):
    _, customer, _, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert row["metode"] == "antar"
    assert row["alamat_antar"] == "Jl. Mawar 2"
    assert (row["lat_antar"], row["lng_antar"]) == CUSTOMER_LOKASI
    assert row["ongkir"] == 8000  # 3 km, tarif dasar


def test_antar_ditolak_jika_google_gagal_tapi_ambil_tetap_bisa(data, monkeypatch):
    _, customer, _, listing_id = data

    def gagal(titik):
        raise RuntimeError("tanpa key")

    monkeypatch.setattr(lokasi_service, "hitung_rute", gagal)
    with pytest.raises(ValueError, match="Ongkir belum bisa dihitung"):
        pesan_antar(customer, listing_id)
    assert stok() == 3
    assert order_service.create_order(customer.id, listing_id, 1)


@pytest.mark.parametrize(
    "alamat, lat, lng",
    [("", -6.2, 106.8), ("Jl. A", None, None), ("Jl. A", 95, 106.8)],
)
def test_antar_wajib_alamat_dan_lokasi_valid(data, alamat, lat, lng):
    _, customer, _, listing_id = data
    with pytest.raises(ValueError):
        order_service.create_order(
            customer.id, listing_id, 1, "antar", alamat, lat, lng
        )
    assert stok() == 3


def test_toko_tanpa_lokasi_menolak_antar(data):
    _, customer, _, listing_id = data
    with transaction() as conn:
        conn.execute("DELETE FROM lokasi_user WHERE user_id = 1")
    with pytest.raises(ValueError, match="lokasi"):
        pesan_antar(customer, listing_id)


def test_toko_pindah_saat_ongkir_dihitung_pesanan_ditolak(data, monkeypatch):
    merchant, customer, _, listing_id = data
    toko_dipakai = []

    def rute_sambil_toko_pindah(titik):
        toko_dipakai.append(titik[0])
        if len(toko_dipakai) == 1:  # toko pindah sebelum pesanan sempat tersimpan
            lokasi_service.pindah_toko(merchant.id, -6.19, 106.80, "Jl. Baru")
        return RUTE

    monkeypatch.setattr(lokasi_service, "hitung_rute", rute_sambil_toko_pindah)
    with pytest.raises(ValueError, match="Lokasi toko baru saja berubah"):
        pesan_antar(customer, listing_id)
    assert stok() == 3
    assert baca("SELECT COUNT(*) AS n FROM orders")["n"] == 0

    order_id = pesan_antar(customer, listing_id)  # pesan ulang: ongkir dari titik baru
    assert toko_dipakai == [TOKO, (-6.19, 106.80)]
    assert status(order_id) == "pending"


def test_pindah_toko_memegang_kunci_tulis_selama_pengecekan(data, monkeypatch):
    merchant = data[0]
    jarak_asli = lokasi_service.jarak_garis_lurus
    hasil = []

    def jarak_sambil_coba_menulis(a, b):
        # penulis lain (misalnya create_order) harus menunggu pemindahan selesai
        lain = sqlite3.connect(connection.DB_PATH, timeout=0)
        try:
            lain.execute("BEGIN IMMEDIATE")
            hasil.append("bisa menulis")
        except sqlite3.OperationalError as error:
            hasil.append(str(error))
        finally:
            lain.close()
        return jarak_asli(a, b)

    monkeypatch.setattr(lokasi_service, "jarak_garis_lurus", jarak_sambil_coba_menulis)
    lokasi_service.pindah_toko(merchant.id, -6.19, 106.80, "Jl. Baru")
    assert hasil == ["database is locked"]


def test_konfirmasi_antar_membagikan_tawaran(data):
    merchant, customer, driver, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    assert poin_service.get_tawaran(driver.id) is None  # belum dikonfirmasi
    order_service.confirm_order(merchant.id, order_id)
    assert poin_service.get_tawaran(driver.id)["order_id"] == order_id


def test_alur_antar_penuh(data):
    merchant, _customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert (row["status"], row["driver_id"]) == ("ditugaskan", driver.id)
    assert row["waktu_ditugaskan"] is not None
    assert order_service.get_tugas_aktif(driver.id)["id"] == order_id

    # kode pesanan antar bukan untuk selesai: merchant hanya menyerahkan ke driver
    tandai_diantar(merchant, order_id)
    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert row["status"] == "diantar" and row["waktu_diantar"] is not None
    assert order_service.get_tugas_aktif(driver.id)["status"] == "diantar"

    assert order_service.selesaikan_antar(driver.id, order_id, *CUSTOMER_LOKASI) == (
        "selesai"
    )
    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert row["waktu_selesai"] is not None
    assert order_service.get_tugas_aktif(driver.id) is None
    assert poin_driver_dan_customer(driver.id) == 0  # sudah di batas 100, tak naik
    assert (
        baca("SELECT COUNT(*) AS n FROM riwayat_poin WHERE alasan = 'antar_selesai'")[
            "n"
        ]
        == 1
    )
    assert (
        baca("SELECT COUNT(*) AS n FROM riwayat_poin WHERE alasan = 'pesanan_selesai'")[
            "n"
        ]
        == 1
    )


def test_kode_antar_tanpa_driver_ditolak(data):
    merchant, customer, _, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    code = order_service.confirm_order(merchant.id, order_id)
    with pytest.raises(ValueError, match="driver"):
        order_service.verify_pickup(merchant.id, code)
    assert status(order_id) == "dikonfirmasi"


def test_gagal_terkirim_di_luar_100_meter(data):
    merchant, customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    tandai_diantar(merchant, order_id)
    hasil = order_service.selesaikan_antar(driver.id, order_id, -6.30, 106.90)
    assert hasil == "gagal_terkirim"
    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert row["waktu_selesai"] is not None
    assert (
        baca(
            "SELECT perubahan FROM riwayat_poin WHERE alasan = 'antar_gagal_terkirim'"
        )["perubahan"]
        == -10
    )
    assert poin_driver_dan_customer(customer.id) == 0  # tanpa bonus pesanan selesai


def test_selesaikan_antar_hanya_driver_pemilik_dan_status_diantar(data):
    merchant, _, driver, _ = data
    order_id = antar_ditugaskan(data)
    with pytest.raises(ValueError):  # belum diambil dari merchant
        order_service.selesaikan_antar(driver.id, order_id, *CUSTOMER_LOKASI)
    tandai_diantar(merchant, order_id)
    lain = auth_service.register("Lain", "d2@test.id", "rahasia123", "driver")
    with pytest.raises(ValueError):
        order_service.selesaikan_antar(lain.id, order_id, *CUSTOMER_LOKASI)
    order_service.selesaikan_antar(driver.id, order_id, *CUSTOMER_LOKASI)
    with pytest.raises(ValueError):  # tidak bisa dua kali
        order_service.selesaikan_antar(driver.id, order_id, *CUSTOMER_LOKASI)


# --- notifikasi push -----------------------------------------------------------


@pytest.fixture
def push(monkeypatch):
    """Semua kejadian push dari order_service, berurutan."""
    terkirim = []
    monkeypatch.setattr(order_service, "_pengirim", terkirim.extend)
    return terkirim


def ringkas(push):
    return [(k["user_id"], k["jenis"], k["order_id"]) for k in push]


def test_push_merchant_dan_driver_sepanjang_alur_antar(data, push):
    merchant, _, driver, _ = data
    order_id = antar_ditugaskan(data)
    assert ringkas(push) == [(merchant.id, "pesanan_masuk", order_id)]
    assert push[0]["isi"] == (
        f"Pesanan #{order_id}: 1 porsi Roti, diantar. Konfirmasi atau tolak di aplikasi."
    )

    with pytest.raises(ValueError, match="belum sampai"):  # 33 m dari titik toko
        order_service.lapor_tiba(driver.id, -6.2003, 106.80)
    order_service.lapor_tiba(driver.id, -6.2001, 106.80)  # 11 m
    # laporan ulang: merchant tetap dikabari sekali
    order_service.lapor_tiba(driver.id, *TOKO)
    assert ringkas(push)[1:] == [(merchant.id, "driver_tiba", order_id)]
    assert push[1]["isi"].startswith(f"Dedi sudah di toko untuk pesanan #{order_id}")

    tandai_diantar(merchant, order_id)
    assert ringkas(push)[2:] == [(driver.id, "kode_terverifikasi", order_id)]
    assert push[2]["isi"].endswith("Antar ke Jl. Mawar 2.")

    order_service.selesaikan_antar(driver.id, order_id, *CUSTOMER_LOKASI)
    assert ringkas(push)[3:] == [
        (merchant.id, "pesanan_selesai", order_id),
        (driver.id, "antar_selesai", order_id),
    ]
    assert push[3]["isi"] == (
        f"Pesanan #{order_id} (1 porsi Roti) sudah diterima customer."
    )
    # ongkir Rp8.000, bagian driver 90%
    assert push[4]["isi"] == (
        f"Pengantaran pesanan #{order_id} selesai. Pendapatan Rp7.200."
    )
    assert not any("poin" in (k["judul"] + k["isi"]).lower() for k in push)


def test_push_pesanan_ambil_hanya_saat_masuk(data, push):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 2)
    code = order_service.confirm_order(merchant.id, order_id)
    order_service.verify_pickup(merchant.id, code)  # oleh merchant sendiri
    assert ringkas(push) == [(merchant.id, "pesanan_masuk", order_id)]
    assert "2 porsi Roti, ambil sendiri." in push[0]["isi"]


def test_tanpa_push_jika_aksi_gagal(data, push):
    merchant, customer, driver, listing_id = data
    with pytest.raises(ValueError):  # stok hanya 3
        order_service.create_order(customer.id, listing_id, 4)
    with pytest.raises(ValueError, match="tidak sedang menuju"):
        order_service.lapor_tiba(driver.id, *TOKO)
    assert push == []

    order_id = antar_ditugaskan(data)
    tandai_diantar(merchant, order_id)
    # makanan sudah diambil
    with pytest.raises(ValueError, match="tidak sedang menuju"):
        order_service.lapor_tiba(driver.id, *TOKO)
    assert order_service.selesaikan_antar(driver.id, order_id, -6.30, 106.90) == (
        "gagal_terkirim"
    )
    assert [k["jenis"] for k in push] == ["pesanan_masuk", "kode_terverifikasi"]


def test_tawaran_lewat_30_detik_ditolak(data):
    merchant, customer, driver, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    order_service.confirm_order(merchant.id, order_id)
    tawaran = poin_service.get_tawaran(driver.id)
    with transaction() as conn:
        conn.execute("UPDATE tawaran SET waktu = ?", (_waktu(1),))
    with pytest.raises(ValueError):
        order_service.terima_tawaran(driver.id, tawaran["id"])
    assert status(order_id) == "dikonfirmasi"


def test_hanya_driver_bisa_menerima_tawaran(data):
    merchant, customer, driver, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    order_service.confirm_order(merchant.id, order_id)
    tawaran = poin_service.get_tawaran(driver.id)
    with pytest.raises(ValueError):
        order_service.terima_tawaran(customer.id, tawaran["id"])
    assert status(order_id) == "dikonfirmasi"


# --- batal -------------------------------------------------------------------


def test_customer_batal_saat_ditugaskan_dalam_5_menit_tanpa_sanksi(data):
    _, customer, _, _ = data
    order_id = antar_ditugaskan(data)
    order_service.cancel_order(customer.id, order_id)
    assert status(order_id) == "dibatalkan"
    assert stok() == 3
    assert poin_driver_dan_customer(customer.id) == 0


def test_customer_batal_saat_ditugaskan_lewat_5_menit_kena_sanksi(data):
    _, customer, _, _ = data
    order_id = antar_ditugaskan(data)
    lewati_jeda_salah_pencet(order_id)
    order_service.cancel_order(customer.id, order_id)
    assert stok() == 3
    assert poin_driver_dan_customer(customer.id) == -5


def test_customer_batal_saat_diantar_stok_tidak_kembali(data):
    merchant, customer, _, _ = data
    order_id = antar_ditugaskan(data)
    tandai_diantar(merchant, order_id)
    lewati_jeda_salah_pencet(order_id)
    order_service.cancel_order(customer.id, order_id)
    assert status(order_id) == "dibatalkan"
    assert stok() == 2
    assert poin_driver_dan_customer(customer.id) == -5


def test_driver_batal_sebelum_ambil_makanan(data, monkeypatch):
    _merchant, customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    kode_lama = baca("SELECT pickup_code FROM orders")["pickup_code"]
    terkirim = []  # sesudah pesanan dibuat: push pesanan_masuk tidak ikut
    order_service.atur_pengirim_push(terkirim.append)
    monkeypatch.setattr(order_service, "_pengirim", terkirim.append)

    order_service.batalkan_tugas(driver.id, order_id)

    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert row["status"] == "menunggu_customer"
    assert row["driver_id"] is None and row["waktu_ditugaskan"] is None
    assert row["pickup_code"] != kode_lama
    assert poin_driver_dan_customer(driver.id) == -10
    assert stok() == 2  # stok belum kembali sampai customer memilih batal
    assert terkirim == [
        [
            {
                "user_id": customer.id,
                "jenis": "driver_batal",
                "order_id": order_id,
                "judul": "Driver membatalkan pesanan",
                "isi": "Lanjutkan mencari driver lain? Tanpa jawaban dalam 5 menit, "
                "pesanan dibatalkan.",
            }
        ]
    ]
    # pesanan dijeda: tidak ditawarkan ke driver mana pun
    assert poin_service.get_tawaran(driver.id) is None
    assert order_service.get_tugas_aktif(driver.id) is None


def test_customer_lanjutkan_pencarian_driver_yang_batal_tidak_ditawari_lagi(data):
    _merchant, customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    order_service.batalkan_tugas(driver.id, order_id)
    order_service.lanjutkan_pencarian(customer.id, order_id)
    row = baca("SELECT * FROM orders WHERE id = ?", order_id)
    assert row["status"] == "dikonfirmasi"
    assert row["waktu_konfirmasi"] >= row["waktu_pesan"]
    assert poin_service.get_tawaran(driver.id) is None
    # driver lain bisa ditawari
    baru = auth_service.register("Eko", "eko@test.id", "rahasia123", "driver")
    with transaction() as conn:
        terima(conn, baru.id, "driver")
    lokasi_service.simpan_lokasi(baru.id, -6.22, 106.80)
    poin_service.bagikan_tawaran()
    assert poin_service.get_tawaran(baru.id)["order_id"] == order_id


def test_customer_batal_dari_menunggu_customer_tanpa_sanksi(data):
    _, customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    order_service.batalkan_tugas(driver.id, order_id)
    order_service.cancel_order(customer.id, order_id)
    assert status(order_id) == "dibatalkan"
    assert stok() == 3
    assert poin_driver_dan_customer(customer.id) == 0


def test_lanjutkan_hanya_dari_menunggu_customer_dan_milik_customer(data):
    _merchant, customer, driver, _ = data
    asing = auth_service.register("Ani", "ani@test.id", "rahasia123", "customer")
    order_id = antar_ditugaskan(data)
    with pytest.raises(ValueError):  # masih ditugaskan
        order_service.lanjutkan_pencarian(customer.id, order_id)
    order_service.batalkan_tugas(driver.id, order_id)
    with pytest.raises(ValueError):  # bukan pemilik
        order_service.lanjutkan_pencarian(asing.id, order_id)
    order_service.lanjutkan_pencarian(customer.id, order_id)
    with pytest.raises(ValueError):  # sudah dilanjutkan
        order_service.lanjutkan_pencarian(customer.id, order_id)


def test_lanjutkan_setelah_penjadwal_membatalkan_ditolak(data):
    _, customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    order_service.batalkan_tugas(driver.id, order_id)
    with transaction() as conn:
        conn.execute("UPDATE orders SET waktu_konfirmasi = ?", (_waktu(6),))
    poin_service.bagikan_tawaran()  # penjadwal: 5 menit tanpa jawaban
    assert status(order_id) == "kedaluwarsa"
    with pytest.raises(ValueError):
        order_service.lanjutkan_pencarian(customer.id, order_id)
    assert stok() == 3


def test_driver_batal_setelah_mengambil_makanan(data):
    merchant, _customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    tandai_diantar(merchant, order_id)
    order_service.batalkan_tugas(driver.id, order_id)
    assert status(order_id) == "dibatalkan"
    assert stok() == 2  # makanan sudah dibawa driver
    assert poin_driver_dan_customer(driver.id) == -15


def test_batalkan_tugas_hanya_driver_pemilik(data):
    _, _, _, _ = data
    order_id = antar_ditugaskan(data)
    lain = auth_service.register("Lain", "d2@test.id", "rahasia123", "driver")
    with pytest.raises(ValueError):
        order_service.batalkan_tugas(lain.id, order_id)
    assert status(order_id) == "ditugaskan"


def test_merchant_tidak_bisa_menolak_setelah_driver_ditugaskan(data):
    merchant, _, driver, _ = data
    order_id = antar_ditugaskan(data)
    with pytest.raises(ValueError):
        order_service.reject_order(merchant.id, order_id)
    order_service.batalkan_tugas(driver.id, order_id)
    with pytest.raises(ValueError):  # pilihan ada di tangan customer
        order_service.reject_order(merchant.id, order_id)


def test_ditugaskan_dan_menunggu_customer_kedaluwarsa_tanpa_sanksi(data):
    _, customer, driver, _ = data
    order_id = antar_ditugaskan(data)
    with transaction() as conn:
        conn.execute("UPDATE listings SET batas_waktu_pengambilan = ?", (_waktu(1),))
    assert order_service.get_customer_orders(customer.id)[0]["status"] == "kedaluwarsa"
    assert poin_driver_dan_customer(customer.id) == 0
    assert poin_driver_dan_customer(driver.id) == 0
    assert order_service.get_tugas_aktif(driver.id) is None
    assert status(order_id) == "kedaluwarsa"


def test_diantar_tidak_pernah_kedaluwarsa(data):
    merchant, _, driver, _ = data
    order_id = antar_ditugaskan(data)
    tandai_diantar(merchant, order_id)
    with transaction() as conn:
        conn.execute("UPDATE listings SET batas_waktu_pengambilan = ?", (_waktu(1),))
    assert order_service.get_tugas_aktif(driver.id)["status"] == "diantar"


def test_driver_hanya_satu_tugas_aktif(data):
    merchant, customer, driver, listing_id = data
    antar_ditugaskan(data)
    kedua = pesan_antar(customer, listing_id)
    order_service.confirm_order(merchant.id, kedua)
    with transaction() as conn:  # tawaran paksa, seandainya terbagi ke driver sibuk
        conn.execute(
            "INSERT INTO tawaran (order_id, driver_id, waktu, jarak_meter, "
            "durasi_detik, rute) VALUES (?, ?, ?, 0, 0, '[]')",
            (kedua, driver.id, _waktu()),
        )
        tawaran_id = conn.execute("SELECT MAX(id) AS i FROM tawaran").fetchone()["i"]
    with pytest.raises(ValueError):
        order_service.terima_tawaran(driver.id, tawaran_id)
    assert status(kedua) == "dikonfirmasi"


def test_transaksi_gagal_tidak_meninggalkan_setengah_perubahan(data, monkeypatch):
    merchant, customer, driver, listing_id = data
    order_id = pesan_antar(customer, listing_id)
    order_service.confirm_order(merchant.id, order_id)
    tawaran = poin_service.get_tawaran(driver.id)

    def rusak(conn, *args):
        raise sqlite3.OperationalError("disk penuh")

    monkeypatch.setattr(poin_service, "catat_poin", rusak)
    monkeypatch.setattr(order_service.poin_service, "catat_poin", rusak)
    order_service.terima_tawaran(driver.id, tawaran["id"])  # tidak memakai catat_poin
    tandai_diantar(merchant, order_id)
    with pytest.raises(sqlite3.OperationalError):
        order_service.selesaikan_antar(driver.id, order_id, *CUSTOMER_LOKASI)
    assert status(order_id) == "diantar"  # status ikut dibatalkan bersama poin
