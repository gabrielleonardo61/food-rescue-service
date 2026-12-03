"""Operasi data menu untuk Role 1 (merchant)."""

from database.connection import get_connection

# Penanda "berat tidak dikirim", dibedakan dari None yang berarti dikosongkan.
_TIDAK_DIUBAH = object()


def _validate_menu(nama_menu, harga_normal):
    if not isinstance(nama_menu, str) or not nama_menu.strip():
        raise ValueError("Nama menu wajib diisi.")
    if (
        isinstance(harga_normal, bool)
        or not isinstance(harga_normal, int)
        or harga_normal < 0
    ):
        raise ValueError("Harga harus berupa bilangan bulat nol atau lebih.")


def _validate_berat(berat_gram):
    if berat_gram is None:
        return
    if (
        isinstance(berat_gram, bool)
        or not isinstance(berat_gram, int)
        or berat_gram <= 0
    ):
        raise ValueError("Berat per porsi harus bilangan bulat lebih dari 0 gram.")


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


def add_food_item(
    merchant_id,
    nama_menu,
    kategori="",
    harga_normal=0,
    foto_url=None,
    berat_gram=None,
):
    _validate_menu(nama_menu, harga_normal)
    _validate_berat(berat_gram)
    conn = get_connection()
    try:
        cursor = conn.execute(
            """INSERT INTO food_items
               (merchant_id, nama_menu, kategori, harga_normal, foto_url,
                berat_gram)
               VALUES (?, ?, ?, ?, ?, ?)""",
            (
                merchant_id,
                nama_menu.strip(),
                (kategori or "").strip(),
                harga_normal,
                foto_url,
                berat_gram,
            ),
        )
        conn.commit()
        return cursor.lastrowid
    finally:
        conn.close()


def update_food_item(
    food_item_id,
    merchant_id,
    nama_menu,
    kategori="",
    harga_normal=0,
    foto_url=None,
    berat_gram=_TIDAK_DIUBAH,
):
    """Ubah menu aktif milik merchant.

    berat_gram yang tidak dikirim membiarkan berat lama; None mengosongkannya.
    """
    _validate_menu(nama_menu, harga_normal)
    kolom = "nama_menu = ?, kategori = ?, harga_normal = ?, foto_url = ?"
    nilai = [nama_menu.strip(), (kategori or "").strip(), harga_normal, foto_url]
    if berat_gram is not _TIDAK_DIUBAH:
        _validate_berat(berat_gram)
        kolom += ", berat_gram = ?"
        nilai.append(berat_gram)

    conn = get_connection()
    try:
        cursor = conn.execute(
            f"""UPDATE food_items SET {kolom}
                WHERE id = ? AND merchant_id = ? AND aktif = 1""",
            (*nilai, food_item_id, merchant_id),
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
