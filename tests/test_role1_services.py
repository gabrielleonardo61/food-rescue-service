import pytest

from database import connection
from services.daily_record_service import (
    add_daily_record,
    get_daily_chart_data,
    get_daily_records,
    get_dashboard_summary,
)
from services.food_item_service import (
    add_food_item,
    deactivate_food_item,
    get_food_items,
    update_food_item,
)


@pytest.fixture
def db(tmp_path, monkeypatch):
    db_path = tmp_path / "test.db"

    monkeypatch.setattr(connection, "DB_PATH", str(db_path))
    monkeypatch.setattr(
        connection,
        "SCHEMA_PATH",
        str(
            __import__("pathlib").Path(__file__).parents[1] / "database" / "schema.sql"
        ),
    )

    connection.init_db()

    conn = connection.get_connection()
    conn.execute("""INSERT INTO users (nama, email, password_hash, role)
           VALUES ('Merchant A', 'a@test.id', 'x', 'merchant')""")
    conn.execute("""INSERT INTO users (nama, email, password_hash, role)
           VALUES ('Merchant B', 'b@test.id', 'x', 'merchant')""")
    conn.commit()
    conn.close()

    return 1, 2


def test_menu_crud_and_soft_delete(db):
    merchant_id, _ = db

    item_id = add_food_item(merchant_id, "  Nasi Ayam  ", "Makanan", 15000)

    assert get_food_items(merchant_id)[0]["nama_menu"] == "Nasi Ayam"

    assert update_food_item(item_id, merchant_id, "Nasi Ayam Bakar", "Makanan", 17000)
    assert get_food_items(merchant_id)[0]["harga_normal"] == 17000

    assert deactivate_food_item(item_id, merchant_id)
    assert get_food_items(merchant_id) == []
    assert len(get_food_items(merchant_id, include_inactive=True)) == 1


def test_menu_cannot_be_changed_by_other_merchant(db):
    merchant_id, other_id = db

    item_id = add_food_item(merchant_id, "Soto", "Makanan", 12000)

    assert update_food_item(item_id, other_id, "Soto Baru", "Makanan", 13000) is False
    assert deactivate_food_item(item_id, other_id) is False


def test_daily_record_and_dashboard(db):
    merchant_id, _ = db

    item_id = add_food_item(merchant_id, "Nasi", "Makanan", 10000)

    add_daily_record(merchant_id, item_id, "2026-11-29", 20, 15)
    add_daily_record(merchant_id, item_id, "2026-11-28", 10, 10)

    summary = get_dashboard_summary(merchant_id)

    assert tuple(summary) == (1, 30, 25, 5)

    records = get_daily_records(merchant_id)
    assert records[0]["surplus"] == 5

    chart = get_daily_chart_data(merchant_id)
    assert len(chart) == 2
    assert chart[-1]["produksi"] == 20


def test_record_validation(db):
    merchant_id, _ = db

    item_id = add_food_item(merchant_id, "Roti", "Snack", 5000)

    with pytest.raises(ValueError):
        add_daily_record(merchant_id, item_id, "29-11-2026", 10, 5)

    with pytest.raises(ValueError):
        add_daily_record(merchant_id, item_id, "2026-11-29", 5, 6)

    with pytest.raises(ValueError):
        add_daily_record(merchant_id, item_id, "2026-11-29", -1, 0)


def test_cannot_record_to_inactive_menu(db):
    merchant_id, _ = db

    item_id = add_food_item(merchant_id, "Kue", "Snack", 3000)
    deactivate_food_item(item_id, merchant_id)

    with pytest.raises(ValueError):
        add_daily_record(merchant_id, item_id, "2026-11-29", 10, 2)


def test_merchant_cannot_record_other_merchants_menu(db):
    merchant_id, other_id = db

    item_id = add_food_item(merchant_id, "Nasi Goreng", "Makanan", 15000)

    with pytest.raises(ValueError):
        add_daily_record(other_id, item_id, "2026-11-29", 20, 15)


def test_tanggal_ganda_menjadi_value_error(db):
    merchant_id, _ = db
    item_id = add_food_item(merchant_id, "Bakso", "Makanan", 10000)
    add_daily_record(merchant_id, item_id, "2026-12-01", 10, 8)

    with pytest.raises(ValueError, match="sudah ada"):
        add_daily_record(merchant_id, item_id, "2026-12-01", 12, 9)

    assert len(get_daily_records(merchant_id)) == 1


def test_tanggal_tanpa_tanda_hubung_ditolak(db):
    merchant_id, _ = db
    item_id = add_food_item(merchant_id, "Bakso", "Makanan", 10000)

    with pytest.raises(ValueError, match="YYYY-MM-DD"):
        add_daily_record(merchant_id, item_id, "20261201", 10, 8)


def test_berat_per_porsi_disimpan_dan_boleh_kosong(db):
    merchant_id, _ = db
    add_food_item(merchant_id, "Ayam", "Makanan", 15000, berat_gram=350)
    add_food_item(merchant_id, "Bakwan", "Snack", 2000)

    berat = {m["nama_menu"]: m["berat_gram"] for m in get_food_items(merchant_id)}

    assert berat == {"Ayam": 350, "Bakwan": None}


def test_ubah_menu_tanpa_berat_tidak_menghapus_berat_lama(db):
    merchant_id, _ = db
    item_id = add_food_item(merchant_id, "Ayam", "Makanan", 15000, berat_gram=350)

    assert update_food_item(item_id, merchant_id, "Ayam", "Makanan", 16000)
    assert get_food_items(merchant_id)[0]["berat_gram"] == 350

    assert update_food_item(
        item_id, merchant_id, "Ayam", "Makanan", 16000, berat_gram=400
    )
    assert get_food_items(merchant_id)[0]["berat_gram"] == 400

    assert update_food_item(
        item_id, merchant_id, "Ayam", "Makanan", 16000, berat_gram=None
    )
    assert get_food_items(merchant_id)[0]["berat_gram"] is None


@pytest.mark.parametrize("berat", [0, -5, 1.5, "300", True])
def test_berat_tidak_valid_ditolak(db, berat):
    merchant_id, _ = db

    with pytest.raises(ValueError, match="Berat"):
        add_food_item(merchant_id, "Ayam", "Makanan", 15000, berat_gram=berat)

    item_id = add_food_item(merchant_id, "Soto", "Makanan", 12000, berat_gram=300)
    with pytest.raises(ValueError, match="Berat"):
        update_food_item(
            item_id, merchant_id, "Soto", "Makanan", 12000, berat_gram=berat
        )
    assert get_food_items(merchant_id)[0]["berat_gram"] == 300


def test_riwayat_menyertakan_id_menu(db):
    merchant_id, _ = db
    item_id = add_food_item(merchant_id, "Bakso", "Makanan", 10000)
    add_daily_record(merchant_id, item_id, "2026-12-01", 10, 8)

    assert get_daily_records(merchant_id)[0]["food_item_id"] == item_id
