"""Kelola rescue listing (Peran 3)."""

import sqlite3
from datetime import datetime

from services import pendaftaran_service
from services.db_utils import expire_outdated, now_text, transaction

SELECT = """
    SELECT l.*, fi.nama_menu, fi.harga_normal, u.nama AS nama_merchant
    FROM listings l
    JOIN food_items fi ON fi.id = l.food_item_id
    JOIN users u ON u.id = fi.merchant_id
"""


def create_listing(
    merchant_id: int,
    food_item_id: int,
    harga_khusus: int,
    stok: int,
    batas_waktu: datetime,
) -> int:
    if harga_khusus < 0:
        raise ValueError("Harga khusus tidak boleh negatif.")
    if stok < 1:
        raise ValueError("Stok minimal 1.")
    if batas_waktu <= datetime.now():
        raise ValueError("Batas pengambilan harus di masa depan.")

    with transaction() as conn:
        item = conn.execute(
            """SELECT fi.harga_normal FROM food_items fi
               JOIN users u ON u.id = fi.merchant_id
               WHERE fi.id = ? AND fi.merchant_id = ? AND fi.aktif = 1
                 AND u.role = 'merchant'""",
            (food_item_id, merchant_id),
        ).fetchone()
        if item is None:
            raise ValueError(
                "Menu tidak ditemukan, bukan milik merchant, atau sudah nonaktif."
            )
        if harga_khusus > item["harga_normal"]:
            raise ValueError("Harga khusus tidak boleh melebihi harga normal.")

        cursor = conn.execute(
            """INSERT INTO listings
               (food_item_id, harga_khusus, stok, batas_waktu_pengambilan)
               VALUES (?, ?, ?, ?)""",
            (
                food_item_id,
                harga_khusus,
                stok,
                batas_waktu.isoformat(timespec="seconds"),
            ),
        )
        return cursor.lastrowid


def get_available_listings() -> list[sqlite3.Row]:
    """Listing aktif yang masih ada stoknya, untuk customer."""
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + f""" WHERE l.status = 'aktif' AND l.stok > 0 AND fi.aktif = 1
                    AND l.batas_waktu_pengambilan > ?
                    AND {pendaftaran_service.status_terakhir_sql("u.id")} = 'diterima'
                  ORDER BY l.batas_waktu_pengambilan""",
            (now_text(),),
        ).fetchall()


def get_merchant_listings(merchant_id: int) -> list[sqlite3.Row]:
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + " WHERE fi.merchant_id = ? ORDER BY l.id DESC", (merchant_id,)
        ).fetchall()
