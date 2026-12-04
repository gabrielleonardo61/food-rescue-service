"""Test API dengan TestClient. Google dan Firebase dipalsukan.

Dilewati otomatis jika FastAPI/httpx belum terpasang (pip install -r requirements.txt).
Lifespan sengaja tidak dijalankan: pembagian tawaran dipanggil langsung di test.
"""

from datetime import datetime, timedelta

import pytest

pytest.importorskip("fastapi")
pytest.importorskip("httpx")

from fastapi.testclient import TestClient  # noqa: E402

from api.main import app  # noqa: E402
from database import connection  # noqa: E402
from services import auth_service, lokasi_service, poin_service  # noqa: E402
from services.db_utils import transaction  # noqa: E402
from services.food_item_service import add_food_item  # noqa: E402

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
    budi, toko = masuk(client, "budi@t.id"), masuk(client, "toko@t.id")
    client.post("/pesanan", headers=budi, json={"listing_id": listing_id, "jumlah": 1})
    teks = " ".join(
        client.get(path, headers=h).text.lower()
        for path, h in (
            ("/pesanan", budi),
            ("/listing", budi),
            ("/merchant/pesanan", toko),
            ("/merchant/listing", toko),
        )
    )
    assert "poin" not in teks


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
