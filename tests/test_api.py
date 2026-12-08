"""Test API dengan TestClient. Google dan Firebase dipalsukan.

Dilewati otomatis jika FastAPI/httpx belum terpasang (pip install -r requirements.txt).
Lifespan sengaja tidak dijalankan: pembagian tawaran dipanggil langsung di test.
"""

from datetime import date, datetime, timedelta

import pytest

pytest.importorskip("fastapi")
pytest.importorskip("httpx")

from fastapi.testclient import TestClient

from api.main import app
from database import connection
from services import auth_service, lokasi_service, poin_service
from services.daily_record_service import add_daily_record
from services.db_utils import transaction
from services.food_item_service import add_food_item

SECRET = "rahasia-uji-yang-cukup-panjang-untuk-hs256-123456"
RUTE = {
    "jarak_meter": 3000,
    "durasi_detik": 600,
    "legs": [
        {"jarak_meter": 1000, "durasi_detik": 200, "polyline": "a"},
        {"jarak_meter": 2000, "durasi_detik": 400, "polyline": "b"},
    ],
}
LOKASI_CUSTOMER = {"lat": -6.25, "lng": 106.82}


def _waktu():
    return datetime.now().isoformat(timespec="seconds")


def terima(conn, user_id, role):
    conn.execute(
        "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, "
        "alasan, waktu) VALUES (?, ?, '2026-Q4', '{}', 'diterima', '[]', ?)",
        (user_id, role, _waktu()),
    )


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "test.db"))
    connection.init_db()
    monkeypatch.setenv("FOODRESCUE_JWT_SECRET", SECRET)
    monkeypatch.setattr(lokasi_service, "hitung_rute", lambda titik: RUTE)

    merchant = auth_service.register("Toko", "toko@t.id", "rahasia123", "merchant")
    auth_service.register("Budi", "budi@t.id", "rahasia123", "customer")
    driver = auth_service.register("Dedi", "dedi@t.id", "rahasia123", "driver")
    auth_service.register("Calon", "calon@t.id", "rahasia123", "driver")  # belum daftar
    with transaction() as conn:
        terima(conn, merchant.id, "merchant")
        terima(conn, driver.id, "driver")
    lokasi_service.simpan_lokasi(merchant.id, -6.20, 106.80)
    lokasi_service.simpan_lokasi(driver.id, -6.21, 106.80)
    add_food_item(merchant.id, "Roti", "Snack", 10000)
    return TestClient(app)


def masuk(client, email):
    respons = client.post(
        "/auth/login", json={"email": email, "password": "rahasia123"}
    )
    assert respons.status_code == 200, respons.text
    return {"Authorization": f"Bearer {respons.json()['access_token']}"}


def buat_listing(client):
    h = masuk(client, "toko@t.id")
    respons = client.post(
        "/merchant/listing",
        headers=h,
        json={
            "food_item_id": 1,
            "harga_khusus": 5000,
            "stok": 5,
            "batas_waktu_pengambilan": (datetime.now() + timedelta(hours=2)).isoformat(
                timespec="seconds"
            ),
        },
    )
    assert respons.status_code == 201, respons.text
    return respons.json()["id"]


def pesan_antar(client, budi):
    """Pesanan antar baru (pending) dari listing baru; kembalikan id-nya."""
    respons = client.post(
        "/pesanan",
        headers=budi,
        json={
            "listing_id": buat_listing(client),
            "jumlah": 1,
            "metode": "antar",
            "alamat_antar": "Jl. Mawar 2",
            **LOKASI_CUSTOMER,
        },
    )
    assert respons.status_code == 201, respons.text
    return respons.json()["id"]


def konfirmasi(client, toko, order_id):
    """Merchant mengonfirmasi; pesanan antar langsung ditawarkan ke driver."""
    respons = client.post(f"/merchant/pesanan/{order_id}/konfirmasi", headers=toko)
    assert respons.status_code == 200, respons.text


# --- login dan role ----------------------------------------------------------


def test_login_berhasil_dan_token_dipakai(client):
    respons = client.post(
        "/auth/login", json={"email": "BUDI@t.id", "password": "rahasia123"}
    )
    assert respons.status_code == 200
    isi = respons.json()
    assert isi["user"]["role"] == "customer" and isi["user"]["status_akun"] == "aktif"
    assert "password_hash" not in isi["user"]
    h = {"Authorization": f"Bearer {isi['access_token']}"}
    assert client.get("/pesanan", headers=h).status_code == 200


def test_login_salah_401(client):
    respons = client.post("/auth/login", json={"email": "budi@t.id", "password": "x"})
    assert respons.status_code == 401


@pytest.mark.parametrize(
    "header",
    [{}, {"Authorization": "Bearer sampah"}, {"Authorization": "Basic abc"}],
)
def test_tanpa_token_atau_token_salah_401(client, header):
    assert client.get("/pesanan", headers=header).status_code == 401


def test_role_salah_403(client):
    customer = masuk(client, "budi@t.id")
    merchant = masuk(client, "toko@t.id")
    assert client.get("/merchant/pesanan", headers=customer).status_code == 403
    assert client.get("/pesanan", headers=merchant).status_code == 403
    assert client.get("/driver/tugas", headers=merchant).status_code == 403


def test_driver_belum_diterima_diblokir_403(client):
    calon = masuk(client, "calon@t.id")
    respons = client.get("/driver/tugas", headers=calon)
    assert respons.status_code == 403
    assert "belum diterima" in respons.json()["detail"]
    # tetapi masih bisa menyimpan perangkat dan melihat periode pendaftaran
    assert (
        client.put("/perangkat", headers=calon, json={"token": "t"}).status_code == 200
    )
    assert client.get("/pendaftaran/periode").status_code == 200


def test_token_user_yang_role_berubah_ditolak(client):
    h = masuk(client, "budi@t.id")
    with transaction() as conn:
        conn.execute("UPDATE users SET role = 'merchant' WHERE email = 'budi@t.id'")
    assert client.get("/pesanan", headers=h).status_code == 401


def test_daftar_customer(client):
    respons = client.post(
        "/auth/register",
        json={"nama": "Ani", "email": "ani@t.id", "password": "rahasia123"},
    )
    assert respons.status_code == 201
    assert respons.json()["user"]["role"] == "customer"
    ulang = client.post(
        "/auth/register",
        json={"nama": "Ani", "email": "ani@t.id", "password": "rahasia123"},
    )
    assert ulang.status_code == 400 and "terdaftar" in ulang.json()["detail"]


def test_value_error_menjadi_400_dengan_pesan_sama(client):
    h = masuk(client, "budi@t.id")
    respons = client.post("/pesanan", headers=h, json={"listing_id": 999, "jumlah": 1})
    assert respons.status_code == 400
    assert "tidak tersedia" in respons.json()["detail"]


# --- alur pesanan lewat API --------------------------------------------------


def test_alur_antar_lewat_api(client):
    listing_id = buat_listing(client)
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )

    tersedia = client.get("/listing", headers=budi).json()
    assert [item["id"] for item in tersedia] == [listing_id]

    respons = client.post(
        "/pesanan",
        headers=budi,
        json={
            "listing_id": listing_id,
            "jumlah": 1,
            "metode": "antar",
            "alamat_antar": "Jl. Mawar 2",
            **LOKASI_CUSTOMER,
        },
    )
    assert respons.status_code == 201, respons.text
    order_id = respons.json()["id"]
    assert client.get("/pesanan", headers=budi).json()[0]["ongkir"] == 8000

    assert (
        client.post(
            f"/merchant/pesanan/{order_id}/konfirmasi", headers=toko
        ).status_code
        == 200
    )
    # merchant dan customer tidak melihat kode pesanan antar
    for h, endpoint in ((toko, "/merchant/pesanan"), (budi, "/pesanan")):
        assert "pickup_code" not in client.get(endpoint, headers=h).json()[0]

    tawaran = poin_service.get_tawaran(3)  # driver pertama yang terdaftar di fixture
    assert tawaran and tawaran["order_id"] == order_id
    assert client.post(
        f"/driver/tawaran/{tawaran['id']}/terima", headers=dedi
    ).json() == {"message": "Tugas diterima.", "order_id": order_id}

    tugas = client.get("/driver/tugas", headers=dedi).json()
    assert tugas["status"] == "ditugaskan" and len(tugas["pickup_code"]) == 6

    diverifikasi = client.post(
        "/merchant/pesanan/verifikasi",
        headers=toko,
        json={"kode": tugas["pickup_code"]},
    )
    assert (
        diverifikasi.status_code == 200 and diverifikasi.json()["status"] == "diantar"
    )
    assert "pickup_code" not in diverifikasi.json()

    jauh = client.post(
        f"/driver/tugas/{order_id}/selesai",
        headers=dedi,
        json={"lat": -6.0, "lng": 106.0},
    )
    assert jauh.json() == {"status": "gagal_terkirim"}


def test_alur_antar_selesai_di_titik_antar(client):
    listing_id = buat_listing(client)
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    order_id = client.post(
        "/pesanan",
        headers=budi,
        json={
            "listing_id": listing_id,
            "jumlah": 1,
            "metode": "antar",
            "alamat_antar": "Jl. Mawar 2",
            **LOKASI_CUSTOMER,
        },
    ).json()["id"]
    client.post(f"/merchant/pesanan/{order_id}/konfirmasi", headers=toko)
    tawaran = poin_service.get_tawaran(3)
    client.post(f"/driver/tawaran/{tawaran['id']}/terima", headers=dedi)
    kode = client.get("/driver/tugas", headers=dedi).json()["pickup_code"]
    client.post("/merchant/pesanan/verifikasi", headers=toko, json={"kode": kode})
    respons = client.post(
        f"/driver/tugas/{order_id}/selesai", headers=dedi, json=LOKASI_CUSTOMER
    )
    assert respons.json() == {"status": "selesai"}
    assert client.get("/driver/tugas", headers=dedi).json() is None


def test_ambil_customer_melihat_kode_merchant_tidak(client):
    listing_id = buat_listing(client)
    budi, toko = masuk(client, "budi@t.id"), masuk(client, "toko@t.id")
    order_id = client.post(
        "/pesanan", headers=budi, json={"listing_id": listing_id, "jumlah": 2}
    ).json()["id"]
    assert "pickup_code" not in client.get("/pesanan", headers=budi).json()[0]
    client.post(f"/merchant/pesanan/{order_id}/konfirmasi", headers=toko)
    kode = client.get("/pesanan", headers=budi).json()[0]["pickup_code"]
    assert "pickup_code" not in client.get("/merchant/pesanan", headers=toko).json()[0]
    selesai = client.post(
        "/merchant/pesanan/verifikasi", headers=toko, json={"kode": kode}
    )
    assert selesai.json()["status"] == "selesai"


def test_antar_tanpa_alamat_400(client):
    listing_id = buat_listing(client)
    budi = masuk(client, "budi@t.id")
    respons = client.post(
        "/pesanan",
        headers=budi,
        json={"listing_id": listing_id, "jumlah": 1, "metode": "antar"},
    )
    assert respons.status_code == 400


def test_validasi_input_422(client):
    budi = masuk(client, "budi@t.id")
    assert (
        client.post(
            "/pesanan", headers=budi, json={"listing_id": 1, "jumlah": 0}
        ).status_code
        == 422
    )
    assert (
        client.post(
            "/pesanan",
            headers=budi,
            json={"listing_id": 1, "jumlah": 1, "metode": "antar", "lat": 95, "lng": 0},
        ).status_code
        == 422
    )


def test_perangkat_simpan_dan_hapus(client):
    budi = masuk(client, "budi@t.id")
    assert (
        client.put("/perangkat", headers=budi, json={"token": "abc"}).status_code == 200
    )
    assert (
        client.put("/perangkat", headers=budi, json={"token": " "}).status_code == 400
    )
    # DELETE dengan body: memakai request() karena delete() tidak menerima json
    hapus = client.request("DELETE", "/perangkat", headers=budi, json={"token": "abc"})
    assert hapus.status_code == 200


def test_tidak_ada_poin_di_respons_mana_pun(client):
    listing_id = buat_listing(client)
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    client.post("/pesanan", headers=budi, json={"listing_id": listing_id, "jumlah": 1})
    konfirmasi(client, toko, pesan_antar(client, budi))
    add_daily_record(1, 1, "2026-11-01", 10, 4)  # supaya analisis surplus tidak kosong

    def isi(path, h, **params):
        respons = client.get(path, headers=h, params=params)
        # respons kosong atau null lolos pengecekan tanpa membuktikan apa pun
        assert respons.status_code == 200 and respons.json(), path
        return respons.text.lower()

    teks = [
        isi("/pesanan", budi),
        isi("/listing", budi),
        isi("/merchant/pesanan", toko),
        isi("/merchant/listing", toko),
        isi("/ongkir", budi, listing_id=listing_id, **LOKASI_CUSTOMER),
        isi("/merchant/lokasi", toko),
        isi("/merchant/surplus", toko),
        isi("/beranda", budi, **LOKASI_CUSTOMER),
        isi("/customer/dampak", budi),
        isi("/pendaftaran/status", dedi),
        isi("/driver/statistik", dedi),
        isi("/driver/tawaran", dedi),
    ]
    tawaran_id = client.get("/driver/tawaran", headers=dedi).json()["id"]
    client.post(f"/driver/tawaran/{tawaran_id}/terima", headers=dedi)
    teks += [isi("/driver/rute", dedi), isi("/driver/tugas", dedi)]
    assert "poin" not in " ".join(teks)


def test_register_hanya_untuk_customer(client):
    respons = client.post(
        "/auth/register",
        json={
            "nama": "X",
            "email": "x@t.id",
            "password": "rahasia123",
            "role": "merchant",
        },
    )
    assert respons.status_code == 422


# --- endpoint Peran 2: tawaran, posisi, rute, ongkir, lokasi toko ------------


def test_tawaran_kosong_200_null(client):
    # 404 dibaca aplikasi sebagai "server belum punya endpoint tawaran"
    respons = client.get("/driver/tawaran", headers=masuk(client, "dedi@t.id"))
    assert respons.status_code == 200 and respons.json() is None


def test_tawaran_hanya_membaca_tanpa_membagikan(client, monkeypatch):
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    order_id = pesan_antar(client, budi)
    konfirmasi(client, toko, order_id)  # tawaran dibagikan ke Dedi di sini

    dipanggil = []

    def bagikan_dicatat(conn):
        dipanggil.append(conn)
        return []

    monkeypatch.setattr(poin_service, "_bagikan_tawaran", bagikan_dicatat)
    for _ in range(2):  # polling berulang
        respons = client.get("/driver/tawaran", headers=dedi)
        assert respons.status_code == 200
    assert dipanggil == []

    tawaran = respons.json()
    assert tawaran["order_id"] == order_id
    assert tawaran["pendapatan"] == 7200  # 90% dari ongkir 8000
    assert tawaran["legs"] == RUTE["legs"]
    assert tawaran["titik"]["customer"] == LOKASI_CUSTOMER
    assert 0 < tawaran["sisa_detik"] <= tawaran["batas_detik"] == 30


def test_lewati_tawaran_berpindah_ke_driver_lain(client):
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    order_id = pesan_antar(client, budi)
    konfirmasi(client, toko, order_id)
    tawaran_id = client.get("/driver/tawaran", headers=dedi).json()["id"]

    # driver kedua baru online setelah tawaran pertama jatuh ke Dedi
    eko = auth_service.register("Eko", "eko@t.id", "rahasia123", "driver")
    with transaction() as conn:
        terima(conn, eko.id, "driver")
    lokasi_service.simpan_lokasi(eko.id, -6.21, 106.81)
    h_eko = masuk(client, "eko@t.id")

    bukan_miliknya = client.post(f"/driver/tawaran/{tawaran_id}/lewati", headers=h_eko)
    assert bukan_miliknya.status_code == 400
    assert "tidak berlaku" in bukan_miliknya.json()["detail"]

    lewati = client.post(f"/driver/tawaran/{tawaran_id}/lewati", headers=dedi)
    assert lewati.status_code == 200
    assert lewati.json() == {"message": "Tawaran dilewati."}
    ulang = client.post(f"/driver/tawaran/{tawaran_id}/lewati", headers=dedi)
    assert ulang.status_code == 400

    assert client.get("/driver/tawaran", headers=dedi).json() is None
    assert client.get("/driver/tawaran", headers=h_eko).json()["order_id"] == order_id


def test_online_posisi_berkala_lalu_offline(client):
    dedi = masuk(client, "dedi@t.id")
    online = client.post(
        "/driver/online", headers=dedi, json={"lat": -6.3, "lng": 106.9}
    )
    assert online.status_code == 200
    assert online.json() == {"message": "Anda online.", "terkunci_detik": None}
    lokasi = lokasi_service.get_lokasi(3)  # Dedi
    assert (lokasi["lat"], lokasi["lng"]) == (-6.3, 106.9)
    # Status dibaca aplikasi saat dibuka ulang atau login lagi, walau posisi lama.
    assert client.get("/driver/status", headers=dedi).json() == {"online": True}

    respons = client.put(
        "/driver/posisi", headers=dedi, json={"lat": -6.31, "lng": 106.91}
    )
    assert respons.status_code == 200
    lokasi = lokasi_service.get_lokasi(3)
    assert (lokasi["lat"], lokasi["lng"]) == (-6.31, 106.91)
    for salah in ({"lat": 91, "lng": 0}, {"lat": 0, "lng": -181}, {"lat": 0}):
        assert client.put("/driver/posisi", headers=dedi, json=salah).status_code == 422
        assert (
            client.post("/driver/online", headers=dedi, json=salah).status_code == 422
        )

    offline = client.post("/driver/offline", headers=dedi)
    assert offline.status_code == 200
    assert offline.json() == {"message": "Anda offline.", "terkunci_detik": None}
    assert lokasi_service.get_lokasi(3) is None
    assert client.get("/driver/status", headers=dedi).json() == {"online": False}
    # Posisi berkala tidak bisa menyalakan lagi driver yang sudah offline.
    ditolak = client.put(
        "/driver/posisi", headers=dedi, json={"lat": -6.3, "lng": 106.9}
    )
    assert ditolak.status_code == 400 and "sedang offline" in ditolak.json()["detail"]
    assert lokasi_service.get_lokasi(3) is None


def test_driver_tiba_di_merchant(client):
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    di_toko = {"lat": -6.20, "lng": 106.80}  # titik toko di fixture
    tanpa_tugas = client.post("/driver/tiba", headers=dedi, json=di_toko)
    assert tanpa_tugas.status_code == 400
    assert "tidak sedang menuju" in tanpa_tugas.json()["detail"]

    order_id = pesan_antar(client, budi)
    konfirmasi(client, toko, order_id)
    tawaran_id = client.get("/driver/tawaran", headers=dedi).json()["id"]
    client.post(f"/driver/tawaran/{tawaran_id}/terima", headers=dedi)
    jauh = client.post("/driver/tiba", headers=dedi, json=LOKASI_CUSTOMER)
    assert jauh.status_code == 400 and "belum sampai" in jauh.json()["detail"]
    tiba = client.post("/driver/tiba", headers=dedi, json=di_toko)
    assert tiba.json() == {"message": "Merchant sudah dikabari."}


def test_tekan_keenam_mengunci_online_offline_5_menit(client):
    dedi = masuk(client, "dedi@t.id")

    def tekan(ke):  # bergantian Online, Offline, Online, ...
        if ke % 2 == 0:
            return client.post("/driver/online", headers=dedi, json=LOKASI_CUSTOMER)
        return client.post("/driver/offline", headers=dedi)

    kunci = [tekan(ke).json()["terkunci_detik"] for ke in range(6)]
    assert kunci == [None, None, None, None, None, 300]  # tekan keenam tetap berlaku
    ditolak = tekan(6)  # Online saat terkunci
    assert ditolak.status_code == 429
    assert "dalam 5 menit" in ditolak.json()["detail"]
    assert lokasi_service.get_lokasi(3) is None  # tetap offline seperti tekan keenam


def test_rute_mengikuti_status_tugas(client):
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    assert client.get("/driver/rute", headers=dedi).json() is None

    order_id = pesan_antar(client, budi)
    konfirmasi(client, toko, order_id)
    tawaran_id = client.get("/driver/tawaran", headers=dedi).json()["id"]
    terima_tugas = client.post(f"/driver/tawaran/{tawaran_id}/terima", headers=dedi)
    assert terima_tugas.status_code == 200
    rute = client.get("/driver/rute", headers=dedi).json()
    assert rute["status"] == "ke_merchant" and rute["legs"] == RUTE["legs"]
    assert rute["tujuan"]["nama"] == "Toko"

    kode = client.get("/driver/tugas", headers=dedi).json()["pickup_code"]
    verifikasi = client.post(
        "/merchant/pesanan/verifikasi", headers=toko, json={"kode": kode}
    )
    assert verifikasi.status_code == 200
    rute = client.get("/driver/rute", headers=dedi).json()
    assert rute["status"] == "ke_customer" and rute["legs"] == RUTE["legs"][1:]
    assert rute["tujuan"] == {"nama": "Budi", "alamat": "Jl. Mawar 2"}

    selesai = client.post(
        f"/driver/tugas/{order_id}/selesai", headers=dedi, json=LOKASI_CUSTOMER
    )
    assert selesai.json() == {"status": "selesai"}
    assert client.get("/driver/rute", headers=dedi).json() is None


def test_ongkir_sebelum_memesan(client):
    listing_id = buat_listing(client)
    budi = masuk(client, "budi@t.id")

    def ongkir(**params):
        return client.get("/ongkir", headers=budi, params=params)

    respons = ongkir(listing_id=listing_id, **LOKASI_CUSTOMER)
    assert respons.status_code == 200
    assert respons.json() == {"jarak_meter": 3000, "ongkir": 8000}

    tidak_ada = ongkir(listing_id=999, **LOKASI_CUSTOMER)
    assert (
        tidak_ada.status_code == 400 and "tidak ditemukan" in tidak_ada.json()["detail"]
    )

    for salah in (
        {"listing_id": listing_id, "lat": -6.25},  # lng tidak dikirim
        {"listing_id": listing_id, "lat": 95, "lng": 106.82},
        {"listing_id": listing_id, "lat": -6.25, "lng": 181},
        {"lat": -6.25, "lng": 106.82},  # listing_id tidak dikirim
    ):
        assert ongkir(**salah).status_code == 422


def google_menolak(titik):
    raise ValueError("Gagal menghitung rute: API key not valid")


def test_ongkir_gagal_dengan_pesan_untuk_customer(client, monkeypatch):
    listing_id = buat_listing(client)
    budi = masuk(client, "budi@t.id")
    params = {"listing_id": listing_id, **LOKASI_CUSTOMER}

    monkeypatch.setattr(lokasi_service, "hitung_rute", google_menolak)
    gagal = client.get("/ongkir", headers=budi, params=params)
    assert gagal.status_code == 503  # Google gagal: aplikasi mencoba lagi sendiri
    assert gagal.json()["detail"] == "Ongkir belum bisa dihitung."
    assert "API key" not in gagal.json()["detail"]  # error Google tidak bocor

    with transaction() as conn:
        conn.execute("DELETE FROM lokasi_user WHERE user_id = 1")  # toko tanpa titik
    tanpa_titik = client.get("/ongkir", headers=budi, params=params)
    assert tanpa_titik.status_code == 400
    assert "belum mengatur lokasi" in tanpa_titik.json()["detail"]


def test_cek_ongkir_10_kali_per_jam_tanpa_menghalangi_pesan(client, monkeypatch):
    listing_id = buat_listing(client)
    budi = masuk(client, "budi@t.id")
    params = {"listing_id": listing_id, **LOKASI_CUSTOMER}

    # Yang gagal tidak memakai jatah: listing tidak ada (400) dan Google gagal (503).
    tidak_ada = {**params, "listing_id": 999}
    assert client.get("/ongkir", headers=budi, params=tidak_ada).status_code == 400
    with monkeypatch.context() as m:
        m.setattr(lokasi_service, "hitung_rute", google_menolak)
        assert client.get("/ongkir", headers=budi, params=params).status_code == 503

    for _ in range(10):
        assert client.get("/ongkir", headers=budi, params=params).status_code == 200

    terlalu_sering = client.get("/ongkir", headers=budi, params=params)
    assert terlalu_sering.status_code == 429
    assert "Bisa cek lagi dalam 60 menit" in terlalu_sering.json()["detail"]

    # Ongkir yang dihitung ulang saat memesan tidak memakai jatah cek ongkir.
    pesan = client.post(
        "/pesanan",
        headers=budi,
        json={
            "listing_id": listing_id,
            "jumlah": 1,
            "metode": "antar",
            "alamat_antar": "Jl. Mawar 2",
            **LOKASI_CUSTOMER,
        },
    )
    assert pesan.status_code == 201, pesan.text


def test_lokasi_toko_dilihat_dan_dipindah_minimal_1_km(client):
    toko = masuk(client, "toko@t.id")
    assert client.get("/merchant/lokasi", headers=toko).json() == {
        "alamat": None,  # akun fixture dibuat tanpa form pendaftaran
        "lat": -6.20,
        "lng": 106.80,
        "bisa_pindah_mulai": None,  # belum ada riwayat: boleh langsung pindah
    }

    def pindah(**body):
        return client.put("/merchant/lokasi", headers=toko, json=body)

    dekat = pindah(lat=-6.205, lng=106.80, alamat="Jl. Dekat")  # sekitar 556 m
    assert dekat.status_code == 400 and "minimal 1 km" in dekat.json()["detail"]
    kosong = pindah(lat=-6.19, lng=106.80, alamat="  ")
    assert kosong.status_code == 400 and "Alamat toko wajib" in kosong.json()["detail"]
    assert pindah(lat=-6.19, lng=106.80).status_code == 422  # tanpa alamat
    assert pindah(lat=-91, lng=106.80, alamat="Jl. X").status_code == 422

    jauh = pindah(lat=-6.19, lng=106.80, alamat="Jl. Baru 9")  # sekitar 1,1 km
    assert jauh.status_code == 200
    mulai = (datetime.now().date() + timedelta(days=180)).isoformat()
    assert client.get("/merchant/lokasi", headers=toko).json() == {
        "alamat": "Jl. Baru 9",
        "lat": -6.19,
        "lng": 106.80,
        "bisa_pindah_mulai": mulai,
    }
    lagi = pindah(lat=-6.17, lng=106.80, alamat="Jl. Lagi 1")
    assert lagi.status_code == 400
    assert (
        lagi.json()["detail"] == f"Lokasi toko baru bisa dipindah lagi mulai {mulai}."
    )


def test_pindah_toko_ditolak_selama_pesanan_antar_berjalan(client):
    budi, toko = masuk(client, "budi@t.id"), masuk(client, "toko@t.id")
    pesan_antar(client, budi)  # pending: menunggu konfirmasi merchant
    respons = client.put(
        "/merchant/lokasi",
        headers=toko,
        json={"lat": -6.19, "lng": 106.80, "alamat": "Jl. Baru 9"},
    )
    assert respons.status_code == 400
    assert "Selesaikan dulu pesanan antar" in respons.json()["detail"]


def test_endpoint_peran2_hanya_untuk_role_dan_akun_diterima(client):
    budi, toko, dedi, calon = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id", "calon@t.id")
    )
    untuk_customer = [
        ("GET", "/ongkir", {"params": {"listing_id": 1, **LOKASI_CUSTOMER}}),
        ("GET", "/beranda", {}),
        ("GET", "/customer/alamat", {}),
        (
            "POST",
            "/customer/alamat",
            {"json": {**LOKASI_CUSTOMER, "nama": "Rumah", "alamat": "Jl. X"}},
        ),
        ("DELETE", "/customer/alamat/1", {}),
        ("GET", "/customer/dampak", {}),
    ]
    untuk_driver = [
        ("GET", "/driver/tawaran", {}),
        ("POST", "/driver/tawaran/1/lewati", {}),
        ("PUT", "/driver/posisi", {"json": LOKASI_CUSTOMER}),
        ("POST", "/driver/online", {"json": LOKASI_CUSTOMER}),
        ("POST", "/driver/offline", {}),
        ("GET", "/driver/status", {}),
        ("POST", "/driver/tiba", {"json": LOKASI_CUSTOMER}),
        ("GET", "/driver/rute", {}),
        ("GET", "/driver/navigasi", {"params": LOKASI_CUSTOMER}),
        ("GET", "/driver/statistik", {}),
    ]
    untuk_merchant = [
        ("GET", "/merchant/lokasi", {}),
        ("PUT", "/merchant/lokasi", {"json": {**LOKASI_CUSTOMER, "alamat": "Jl. X"}}),
        ("GET", "/merchant/surplus", {}),
    ]

    def kirim(h, method, path, kwargs):
        return client.request(method, path, headers=h, **kwargs)

    for h, endpoint in (
        *((h, e) for h in (budi, toko) for e in untuk_driver),
        *((h, e) for h in (budi, dedi) for e in untuk_merchant),
        *((h, e) for h in (toko, dedi) for e in untuk_customer),
    ):
        assert kirim(h, *endpoint).status_code == 403, endpoint
    for endpoint in (*untuk_driver, *untuk_merchant, *untuk_customer):
        assert kirim({}, *endpoint).status_code == 401, endpoint
    for endpoint in untuk_driver:  # driver yang pendaftarannya belum diterima
        respons = kirim(calon, *endpoint)
        assert (
            respons.status_code == 403 and "belum diterima" in respons.json()["detail"]
        )
    assert lokasi_service.get_lokasi(4) is None  # posisi Calon tidak tersimpan


# --- data Peran 2: statistik, beranda, analisis surplus, status pendaftaran --


def test_statistik_driver_setelah_antar_selesai(client):
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    kosong = client.get("/driver/statistik", headers=dedi).json()
    assert kosong["jumlah_pengantaran"] == 0 and kosong["riwayat"] == []

    order_id = pesan_antar(client, budi)
    konfirmasi(client, toko, order_id)
    tawaran_id = client.get("/driver/tawaran", headers=dedi).json()["id"]
    client.post(f"/driver/tawaran/{tawaran_id}/terima", headers=dedi)
    kode = client.get("/driver/tugas", headers=dedi).json()["pickup_code"]
    client.post("/merchant/pesanan/verifikasi", headers=toko, json={"kode": kode})
    client.post(f"/driver/tugas/{order_id}/selesai", headers=dedi, json=LOKASI_CUSTOMER)

    isi = client.get("/driver/statistik", headers=dedi).json()
    # Ongkir Rp8.000 (rute 3 km), bagian driver 90%.
    assert isi["pendapatan"] == {
        "hari_ini": 7200,
        "minggu_ini": 7200,
        "bulan_ini": 7200,
    }
    assert isi["jumlah_pengantaran"] == 1 and isi["total_km"] == 3.0
    assert [(r["order_id"], r["status"], r["pendapatan"]) for r in isi["riwayat"]] == [
        (order_id, "selesai", 7200)
    ]


def test_dampak_customer_bertambah_setelah_pesanan_ambil_selesai(client):
    budi, toko = masuk(client, "budi@t.id"), masuk(client, "toko@t.id")
    order_id = client.post(
        "/pesanan", headers=budi, json={"listing_id": buat_listing(client), "jumlah": 2}
    ).json()["id"]
    konfirmasi(client, toko, order_id)
    sebelum = client.get("/customer/dampak", headers=budi).json()
    assert sebelum["total_porsi"] == 0 and len(sebelum["tren"]) == 30

    kode = client.get("/pesanan", headers=budi).json()[0]["pickup_code"]
    client.post("/merchant/pesanan/verifikasi", headers=toko, json={"kode": kode})

    isi = client.get("/customer/dampak", headers=budi).json()
    # Roti di fixture tanpa berat: porsinya dihitung, beratnya tidak.
    assert (isi["total_porsi"], isi["total_gram"], isi["ada_tanpa_berat"]) == (
        2,
        0,
        True,
    )
    assert isi["tren"][-1] == {
        "tanggal": datetime.now().date().isoformat(),
        "porsi": 2,
        "gram": 0,
    }


def test_navigasi_driver_ke_merchant_lalu_ke_titik_antar(client, monkeypatch):
    budi, toko, dedi = (
        masuk(client, e) for e in ("budi@t.id", "toko@t.id", "dedi@t.id")
    )
    posisi = {"lat": -6.22, "lng": 106.81}
    diminta = []
    rute = {
        "jarak_meter": 900,
        "durasi_detik": 180,
        "langkah": [{"instruksi": "Belok kiri", "jarak_meter": 900, "polyline": "a"}],
    }

    def hitung_navigasi(asal, tujuan):
        diminta.append((asal, tujuan))
        return rute

    monkeypatch.setattr(lokasi_service, "hitung_navigasi", hitung_navigasi)

    def navigasi(params=posisi):
        return client.get("/driver/navigasi", headers=dedi, params=params)

    assert navigasi().json() is None  # belum ada tugas
    assert diminta == []

    order_id = pesan_antar(client, budi)
    konfirmasi(client, toko, order_id)
    tawaran_id = client.get("/driver/tawaran", headers=dedi).json()["id"]
    client.post(f"/driver/tawaran/{tawaran_id}/terima", headers=dedi)
    assert navigasi().json() == {"status": "ke_merchant", **rute}
    assert diminta[-1] == ((-6.22, 106.81), (-6.20, 106.80))  # posisi -> toko

    kode = client.get("/driver/tugas", headers=dedi).json()["pickup_code"]
    client.post("/merchant/pesanan/verifikasi", headers=toko, json={"kode": kode})
    assert navigasi().json()["status"] == "ke_customer"
    assert diminta[-1] == ((-6.22, 106.81), (-6.25, 106.82))  # posisi -> titik antar

    for error in (
        RuntimeError("tanpa key"),
        lokasi_service.GoogleGagalSementara("Backend Error"),
        lokasi_service.requests.ConnectionError("putus"),
    ):

        def gagal(asal, tujuan, error=error):
            raise error

        monkeypatch.setattr(lokasi_service, "hitung_navigasi", gagal)
        respons = navigasi()
        assert respons.status_code == 503, error
        assert respons.json()["detail"] == "Rute belum bisa dihitung."
    assert navigasi({"lat": 95, "lng": 0}).status_code == 422


def test_beranda_terdekat_hanya_dengan_lokasi_yang_tidak_disimpan(client):
    listing_id = buat_listing(client)
    budi = masuk(client, "budi@t.id")

    tanpa = client.get("/beranda", headers=budi).json()
    assert [x["listing_id"] for x in tanpa["segera_berakhir"]] == [listing_id]
    assert tanpa["diskon_terbesar"][0]["diskon_persen"] == 50
    assert tanpa["terdekat"] == [] and tanpa["untukmu"] == []

    dengan = client.get("/beranda", headers=budi, params=LOKASI_CUSTOMER).json()
    jarak = round(lokasi_service.jarak_garis_lurus((-6.25, 106.82), (-6.20, 106.80)))
    assert [(x["listing_id"], x["jarak_meter"]) for x in dengan["terdekat"]] == [
        (listing_id, jarak)
    ]
    assert lokasi_service.get_lokasi(2) is None  # posisi Budi tidak disimpan

    client.post("/pesanan", headers=budi, json={"listing_id": listing_id, "jumlah": 1})
    untukmu = client.get("/beranda", headers=budi).json()["untukmu"]
    assert [x["listing_id"] for x in untukmu] == [listing_id]  # kategori Snack
    salah = client.get("/beranda", headers=budi, params={"lat": 95, "lng": 0})
    assert salah.status_code == 422


def test_analisis_surplus_hanya_menu_milik_merchant(client):
    toko = masuk(client, "toko@t.id")
    assert client.get("/merchant/surplus", headers=toko).json() == []

    kopi = add_food_item(1, "Kopi", "Minuman", 5000)
    awal = date(2026, 11, 1)

    def catat(merchant_id, menu_id, produksi, terjual):
        for i, jual in enumerate(terjual):
            tanggal = (awal + timedelta(days=i)).isoformat()
            add_daily_record(merchant_id, menu_id, tanggal, produksi, jual)

    catat(1, 1, 10, [8, 7, 10, 6, 9, 5, 8])  # surplus 17 dalam 7 hari
    catat(1, kopi, 5, [5, 4, 3])  # surplus 3, baru 3 hari
    lain = auth_service.register("Lain", "lain@t.id", "rahasia123", "merchant")
    with transaction() as conn:
        terima(conn, lain.id, "merchant")
    catat(lain.id, add_food_item(lain.id, "Bakso", "Makanan", 15000), 50, [0])

    assert client.get("/merchant/surplus", headers=toko).json() == [
        {
            "food_item_id": 1,
            "nama_menu": "Roti",
            "total_surplus": 17,
            "rata_rata_surplus": 2.4,
            "jumlah_hari_tercatat": 7,
            # rata-rata terjual 53/7 x 1,1 = 8,33 -> 8
            "rekomendasi_produksi": 8,
            "pola": [
                {"tanggal": f"2026-11-0{i + 1}", "surplus": surplus}
                for i, surplus in enumerate([2, 3, 0, 4, 1, 5, 2])
            ],
        },
        {
            "food_item_id": kopi,
            "nama_menu": "Kopi",
            "total_surplus": 3,
            "rata_rata_surplus": 1.0,
            "jumlah_hari_tercatat": 3,
            "rekomendasi_produksi": None,  # kurang dari 7 hari
            "pola": [
                {"tanggal": "2026-11-01", "surplus": 0},
                {"tanggal": "2026-11-02", "surplus": 1},
                {"tanggal": "2026-11-03", "surplus": 2},
            ],
        },
    ]


def test_pola_surplus_hanya_30_catatan_terakhir_terlama_dulu(client):
    toko = masuk(client, "toko@t.id")
    awal = date(2026, 10, 1)
    # Dicatat dari tanggal terbaru: urutan menyimpan tidak boleh memengaruhi grafik.
    for i in reversed(range(31)):
        add_daily_record(1, 1, (awal + timedelta(days=i)).isoformat(), 40, i)

    pola = client.get("/merchant/surplus", headers=toko).json()[0]["pola"]

    assert pola == [  # 1 Oktober (catatan ke-31 dari belakang) tidak ikut
        {"tanggal": (awal + timedelta(days=i)).isoformat(), "surplus": 40 - i}
        for i in range(1, 31)
    ]


def test_status_pendaftaran_alasan_tetap_ada_setelah_login_ulang(client):
    calon = masuk(client, "calon@t.id")
    assert client.get("/pendaftaran/status", headers=calon).json() == {
        "status_akun": "belum_mendaftar",
        "kuartal": None,
        "alasan": [],
    }
    with transaction() as conn:
        conn.execute(
            "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, "
            "alasan, waktu) VALUES (4, 'driver', '2026-Q3', '{\"no_sim\": \"123\"}', "
            "'ditolak', '[\"SIM sudah tidak berlaku.\"]', ?)",
            (_waktu(),),
        )
    lagi = masuk(client, "calon@t.id")  # login ulang: alasan dibaca dari server
    assert client.get("/pendaftaran/status", headers=lagi).json() == {
        "status_akun": "ditolak",
        "kuartal": "2026-Q3",
        "alasan": ["SIM sudah tidak berlaku."],  # isi form tidak ikut
    }
    with transaction() as conn:
        terima(conn, 4, "driver")  # pengajuan lebih baru (2026-Q4)
    assert client.get("/pendaftaran/status", headers=lagi).json() == {
        "status_akun": "aktif",
        "kuartal": "2026-Q4",
        "alasan": [],
    }
    budi = masuk(client, "budi@t.id")
    assert client.get("/pendaftaran/status", headers=budi).json() == {
        "status_akun": "aktif",
        "kuartal": None,
        "alasan": [],
    }
    assert client.get("/pendaftaran/status").status_code == 401


# --- alamat tersimpan customer --------------------------------------------


def test_alamat_tersimpan_paling_banyak_5_dan_hanya_milik_sendiri(client):
    budi = masuk(client, "budi@t.id")
    auth_service.register("Sari", "sari@t.id", "rahasia123", "customer")
    sari = masuk(client, "sari@t.id")
    assert client.get("/customer/alamat", headers=budi).json() == []

    def simpan(h, nama):
        isi = {**LOKASI_CUSTOMER, "nama": nama, "alamat": f"Jl. {nama}"}
        return client.post("/customer/alamat", headers=h, json=isi)

    ids = [simpan(budi, f"Alamat {i}").json()["id"] for i in range(5)]
    keenam = simpan(budi, "Kantor")
    assert keenam.status_code == 400
    assert keenam.json()["detail"] == "Alamat tersimpan sudah 5. Hapus salah satu dulu."
    daftar = client.get("/customer/alamat", headers=budi).json()
    assert [a["id"] for a in daftar] == ids[::-1]  # terbaru dulu
    assert daftar[0] == {
        "id": ids[4],
        "nama": "Alamat 4",
        "alamat": "Jl. Alamat 4",
        **LOKASI_CUSTOMER,
    }

    # Batasnya per customer; alamat customer lain tidak terlihat dan tak bisa dihapus.
    assert simpan(sari, "Rumah").status_code == 200
    milik_sari = client.get("/customer/alamat", headers=sari).json()
    assert [a["nama"] for a in milik_sari] == ["Rumah"]
    assert client.delete(f"/customer/alamat/{ids[0]}", headers=sari).status_code == 404
    assert len(client.get("/customer/alamat", headers=budi).json()) == 5

    assert client.delete(f"/customer/alamat/{ids[0]}", headers=budi).status_code == 200
    assert client.delete(f"/customer/alamat/{ids[0]}", headers=budi).status_code == 404
    assert simpan(budi, "Kantor").status_code == 200  # ada tempat lagi


def test_alamat_tersimpan_menolak_isian_tidak_sah(client):
    budi = masuk(client, "budi@t.id")

    def simpan(**ubah):
        isi = {**LOKASI_CUSTOMER, "nama": "Rumah", "alamat": "Jl. X", **ubah}
        return client.post("/customer/alamat", headers=budi, json=isi)

    assert simpan(nama="   ").status_code == 400
    assert simpan(alamat="").status_code == 400
    assert simpan(nama="x" * 31).status_code == 422
    assert simpan(lat=95).status_code == 422
    assert simpan(nama="  Kos  ").json()["nama"] == "Kos"
    assert [a["nama"] for a in client.get("/customer/alamat", headers=budi).json()] == [
        "Kos"
    ]
