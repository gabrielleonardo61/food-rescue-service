"""Operasi data menu untuk Role 1 (merchant)."""
from database.connection import get_connection


def _validate_menu(nama_menu, harga_normal):
    if not isinstance(nama_menu, str) or not nama_menu.strip():
        raise ValueError("Nama menu wajib diisi.")
    if isinstance(harga_normal, bool) or not isinstance(harga_normal, int) or harga_normal < 0:
        raise ValueError("Harga harus berupa bilangan bulat nol atau lebih.")


def get_food_items(merchant_id, include_inactive=False):
    conn = get_connection()
    try:
        query = "SELECT * FROM food_items WHERE merchant_id = ?"
        if not include_inactive:
            query += " AND aktif = 1"
        query += " ORDER BY nama_menu COLLATE NOCASE"
        return conn.execute(query, (merchant_id,)).fetchall()
    finally:
        conn.close()


def add_food_item(merchant_id, nama_menu, kategori="", harga_normal=0, foto_url=None):
    _validate_menu(nama_menu, harga_normal)
    conn = get_connection()
    try:
        cursor = conn.execute(
            """INSERT INTO food_items
               (merchant_id, nama_menu, kategori, harga_normal, foto_url)
               VALUES (?, ?, ?, ?, ?)""",
            (merchant_id, nama_menu.strip(), (kategori or "").strip(), harga_normal, foto_url),
        )
        conn.commit()
        return cursor.lastrowid
    finally:
        conn.close()


def update_food_item(food_item_id, merchant_id, nama_menu, kategori="", harga_normal=0, foto_url=None):
    _validate_menu(nama_menu, harga_normal)
    conn = get_connection()
    try:
        cursor = conn.execute(
            """UPDATE food_items
               SET nama_menu = ?, kategori = ?, harga_normal = ?, foto_url = ?
               WHERE id = ? AND merchant_id = ? AND aktif = 1""",
            (nama_menu.strip(), (kategori or "").strip(), harga_normal, foto_url,
             food_item_id, merchant_id),
        )
        conn.commit()
        return cursor.rowcount == 1
    finally:
        conn.close()


def deactivate_food_item(food_item_id, merchant_id):
    """Menonaktifkan menu tanpa menghapus catatan historisnya."""
    conn = get_connection()
    try:
        cursor = conn.execute(
            "UPDATE food_items SET aktif = 0 WHERE id = ? AND merchant_id = ? AND aktif = 1",
            (food_item_id, merchant_id),
        )
        conn.commit()
        return cursor.rowcount == 1
    finally:
        conn.close()
