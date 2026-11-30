from datetime import datetime, timedelta

import pytest

from database import connection
from services import auth_service, listing_service, order_service
from services.db_utils import transaction
from services.food_item_service import add_food_item


@pytest.fixture
def data(tmp_path, monkeypatch):
    # Pakai database sementara supaya data asli tidak tersentuh.
    monkeypatch.setattr(connection, "DB_PATH", str(tmp_path / "test.db"))
    connection.init_db()
    merchant = auth_service.register("Toko", "toko@test.id", "rahasia123", "merchant")
    customer = auth_service.register("Budi", "budi@test.id", "rahasia123", "customer")
    item_id = add_food_item(merchant.id, "Roti", "Snack", 10000)
    listing_id = listing_service.create_listing(
        merchant.id, item_id, 5000, 3, datetime.now() + timedelta(hours=2)
    )
    return merchant, customer, item_id, listing_id


def listing(merchant):
    return listing_service.get_merchant_listings(merchant.id)[0]


def order(customer):
    return order_service.get_customer_orders(customer.id)[0]


def test_login(data):
    assert auth_service.login("BUDI@test.id", "rahasia123").role == "customer"
    assert auth_service.login("budi@test.id", "salah") is None


def test_duplicate_email(data):
    with pytest.raises(ValueError):
        auth_service.register("B", "budi@test.id", "rahasia123", "customer")


def test_full_flow(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 2)
    assert listing(merchant)["stok"] == 1
    assert order(customer)["status"] == "pending"
    assert order(customer)["pickup_code"] is None

    code = order_service.confirm_order(merchant.id, order_id)
    assert order(customer)["waktu_konfirmasi"] is not None

    result = order_service.verify_pickup(merchant.id, code.lower())
    assert result["status"] == "selesai"
    assert result["sudah_diverifikasi"] == 1
    assert result["waktu_selesai"] is not None
    with pytest.raises(ValueError):
        order_service.verify_pickup(merchant.id, code)
    with pytest.raises(ValueError):
        order_service.cancel_order(customer.id, order_id)


@pytest.mark.parametrize("jumlah", [0, -1, 4])
def test_invalid_quantity(data, jumlah):
    merchant, customer, _, listing_id = data
    with pytest.raises(ValueError):
        order_service.create_order(customer.id, listing_id, jumlah)
    assert listing(merchant)["stok"] == 3
    assert order_service.get_customer_orders(customer.id) == []


def test_sold_out_then_cancel_once(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 3)
    assert listing(merchant)["status"] == "habis"
    assert listing_service.get_available_listings() == []

    order_service.cancel_order(customer.id, order_id)
    assert (listing(merchant)["stok"], listing(merchant)["status"]) == (3, "aktif")
    with pytest.raises(ValueError):
        order_service.cancel_order(customer.id, order_id)
    assert listing(merchant)["stok"] == 3


def test_reject_restores_stock(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 1)
    order_service.reject_order(merchant.id, order_id)
    assert order(customer)["status"] == "dibatalkan"
    assert listing(merchant)["stok"] == 3


def test_other_users_cannot_touch_order(data):
    merchant, customer, _, listing_id = data
    other = auth_service.register("Lain", "lain@test.id", "rahasia123", "merchant")
    stranger = auth_service.register("Ani", "ani@test.id", "rahasia123", "customer")
    order_id = order_service.create_order(customer.id, listing_id, 1)

    with pytest.raises(ValueError):
        order_service.confirm_order(other.id, order_id)
    with pytest.raises(ValueError):
        order_service.reject_order(other.id, order_id)
    with pytest.raises(ValueError):
        order_service.cancel_order(stranger.id, order_id)

    code = order_service.confirm_order(merchant.id, order_id)
    with pytest.raises(ValueError):
        order_service.verify_pickup(other.id, code)


def test_merchant_cannot_order(data):
    merchant, _, _, listing_id = data
    with pytest.raises(ValueError):
        order_service.create_order(merchant.id, listing_id, 1)


def test_listing_validation(data):
    merchant, customer, item_id, _ = data
    later = datetime.now() + timedelta(hours=1)
    past = datetime.now() - timedelta(minutes=1)
    for args in [
        (customer.id, item_id, 5000, 1, later),  # bukan pemilik menu
        (merchant.id, item_id, 20000, 1, later),  # di atas harga normal
        (merchant.id, item_id, 5000, 0, later),
        (merchant.id, item_id, 5000, 1, past),
    ]:
        with pytest.raises(ValueError):
            listing_service.create_listing(*args)


def test_expiry(data):
    merchant, customer, _, listing_id = data
    order_id = order_service.create_order(customer.id, listing_id, 1)
    code = order_service.confirm_order(merchant.id, order_id)
    past = (datetime.now() - timedelta(minutes=1)).isoformat(timespec="seconds")
    with transaction() as conn:
        conn.execute("UPDATE listings SET batas_waktu_pengambilan = ?", (past,))

    assert order(customer)["status"] == "kedaluwarsa"
    assert listing(merchant)["status"] == "kedaluwarsa"
    with pytest.raises(ValueError):
        order_service.verify_pickup(merchant.id, code)
    with pytest.raises(ValueError):
        order_service.create_order(customer.id, listing_id, 1)
