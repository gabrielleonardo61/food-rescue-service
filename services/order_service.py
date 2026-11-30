"""Reservasi dan pickup code (Peran 3).

Alur status: pending -> dikonfirmasi -> selesai.
Order bisa menjadi dibatalkan atau kedaluwarsa.
Stok dikurangi saat memesan dan dikembalikan jika order dibatalkan.
"""

import secrets
import sqlite3

from services.db_utils import expire_outdated, now_text, transaction

# Tanpa 0/O dan 1/I supaya kode mudah dibaca.
CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

SELECT = """
    SELECT o.*, l.harga_khusus, l.batas_waktu_pengambilan, fi.nama_menu,
           c.nama AS nama_customer, m.nama AS nama_merchant
    FROM orders o
    JOIN listings l ON l.id = o.listing_id
    JOIN food_items fi ON fi.id = l.food_item_id
    JOIN users c ON c.id = o.customer_id
    JOIN users m ON m.id = fi.merchant_id
"""

# Dipakai untuk memastikan order berada di listing milik merchant.
OWNED_BY_MERCHANT = """
    listing_id IN (SELECT l.id FROM listings l
                   JOIN food_items fi ON fi.id = l.food_item_id
                   WHERE fi.merchant_id = ?)
"""


def generate_pickup_code() -> str:
    return "".join(secrets.choice(CODE_ALPHABET) for _ in range(6))


def create_order(customer_id: int, listing_id: int, jumlah: int) -> int:
    """Buat order pending dan kurangi stok dalam satu transaksi."""
    if jumlah < 1:
        raise ValueError("Jumlah minimal 1.")
    expire_outdated()
    now = now_text()

    with transaction() as conn:
        customer = conn.execute(
            "SELECT 1 FROM users WHERE id = ? AND role = 'customer'", (customer_id,)
        ).fetchone()
        if customer is None:
            raise ValueError("Hanya customer yang bisa memesan.")

        # Cek dan kurangi stok sekaligus, jadi dua customer tidak bisa oversell.
        cursor = conn.execute(
            """UPDATE listings
               SET stok = stok - ?,
                   status = CASE WHEN stok - ? = 0 THEN 'habis' ELSE 'aktif' END
               WHERE id = ? AND status = 'aktif' AND stok >= ?
                 AND batas_waktu_pengambilan > ?
                 AND food_item_id IN (SELECT id FROM food_items WHERE aktif = 1)""",
            (jumlah, jumlah, listing_id, jumlah, now),
        )
        if cursor.rowcount == 0:
            raise ValueError("Stok tidak cukup atau listing sudah tidak tersedia.")

        cursor = conn.execute(
            """INSERT INTO orders (listing_id, customer_id, jumlah, waktu_pesan)
               VALUES (?, ?, ?, ?)""",
            (listing_id, customer_id, jumlah, now),
        )
        return cursor.lastrowid


def confirm_order(merchant_id: int, order_id: int) -> str:
    """Merchant menerima order. Pickup code dibuat di sini."""
    expire_outdated()
    with transaction() as conn:
        cursor = conn.execute(
            f"""UPDATE orders SET status = 'dikonfirmasi', waktu_konfirmasi = ?
                WHERE id = ? AND status = 'pending' AND {OWNED_BY_MERCHANT}""",
            (now_text(), order_id, merchant_id),
        )
        if cursor.rowcount == 0:
            raise ValueError("Order tidak bisa dikonfirmasi.")

        code = generate_pickup_code()
        while conn.execute(
            "SELECT 1 FROM orders WHERE pickup_code = ?", (code,)
        ).fetchone():
            code = generate_pickup_code()
        conn.execute("UPDATE orders SET pickup_code = ? WHERE id = ?", (code, order_id))
        return code


def verify_pickup(merchant_id: int, pickup_code: str) -> sqlite3.Row:
    """Verifikasi kode dan selesaikan order. Kode hanya bisa dipakai sekali."""
    expire_outdated()
    code = pickup_code.strip().upper()
    with transaction() as conn:
        row = conn.execute(
            f"""SELECT id FROM orders
                WHERE pickup_code = ? AND status = 'dikonfirmasi'
                  AND {OWNED_BY_MERCHANT}""",
            (code, merchant_id),
        ).fetchone()
        if row is not None:
            cursor = conn.execute(
                """UPDATE orders
                   SET status = 'selesai', sudah_diverifikasi = 1, waktu_selesai = ?
                   WHERE id = ? AND status = 'dikonfirmasi'""",
                (now_text(), row["id"]),
            )
        if row is None or cursor.rowcount == 0:
            raise ValueError("Kode tidak valid, kedaluwarsa, atau sudah dipakai.")
        return conn.execute(SELECT + " WHERE o.id = ?", (row["id"],)).fetchone()


def _cancel(order_id: int, owner_condition: str, owner_id: int) -> None:
    expire_outdated()
    with transaction() as conn:
        cursor = conn.execute(
            f"""UPDATE orders SET status = 'dibatalkan'
                WHERE id = ? AND status IN ('pending', 'dikonfirmasi')
                  AND {owner_condition}""",
            (order_id, owner_id),
        )
        if cursor.rowcount == 0:
            raise ValueError("Order tidak bisa dibatalkan.")
        conn.execute(
            """UPDATE listings
               SET stok = stok + (SELECT jumlah FROM orders WHERE id = ?),
                   status = 'aktif'
               WHERE id = (SELECT listing_id FROM orders WHERE id = ?)""",
            (order_id, order_id),
        )


def cancel_order(customer_id: int, order_id: int) -> None:
    """Customer membatalkan order miliknya."""
    _cancel(order_id, "customer_id = ?", customer_id)


def reject_order(merchant_id: int, order_id: int) -> None:
    """Merchant menolak atau membatalkan order di listing miliknya."""
    _cancel(order_id, OWNED_BY_MERCHANT, merchant_id)


def get_customer_orders(customer_id: int) -> list[sqlite3.Row]:
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + " WHERE o.customer_id = ? ORDER BY o.id DESC", (customer_id,)
        ).fetchall()


def get_merchant_orders(merchant_id: int) -> list[sqlite3.Row]:
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + " WHERE fi.merchant_id = ? ORDER BY o.id DESC", (merchant_id,)
        ).fetchall()
