"""Alamat tersimpan customer untuk pesanan antar: paling banyak 5, masing-masing
bernama (Rumah, Kos, ...). Hanya pemiliknya yang bisa melihat dan menghapusnya."""

from datetime import datetime

from database.connection import get_connection

MAKS_ALAMAT = 5


def daftar_alamat(customer_id: int, conn=None) -> list[dict]:
    """Alamat tersimpan customer ini (id, nama, alamat, lat, lng), terbaru dulu."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        rows = conn.execute(
            "SELECT id, nama, alamat, lat, lng FROM alamat_customer "
            "WHERE customer_id = ? ORDER BY id DESC",
            (customer_id,),
        ).fetchall()
    finally:
        if own_conn:
            conn.close()
    return [dict(row) for row in rows]


def simpan_alamat(
    customer_id: int, nama: str, alamat: str, lat: float, lng: float, conn=None
) -> dict:
    """Simpan alamat baru dan kembalikan isinya. ValueError jika nama atau alamat
    kosong, atau customer sudah punya 5 alamat (alamat lama tidak ditimpa)."""
    nama = (nama or "").strip()
    alamat = (alamat or "").strip()
    if not nama:
        raise ValueError("Nama alamat wajib diisi, misalnya Rumah atau Kos.")
    if not alamat:
        raise ValueError("Alamat wajib diisi.")
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            # Kunci tulis sebelum menghitung: dua simpan bersamaan tidak bisa
            # sama-sama lolos dari batas 5.
            conn.execute("BEGIN IMMEDIATE")
            (jumlah,) = conn.execute(
                "SELECT COUNT(*) FROM alamat_customer WHERE customer_id = ?",
                (customer_id,),
            ).fetchone()
            if jumlah >= MAKS_ALAMAT:
                raise ValueError(
                    f"Alamat tersimpan sudah {MAKS_ALAMAT}. Hapus salah satu dulu."
                )
            cursor = conn.execute(
                "INSERT INTO alamat_customer (customer_id, nama, alamat, lat, lng, waktu) "
                "VALUES (?, ?, ?, ?, ?, ?)",
                (
                    customer_id,
                    nama,
                    alamat,
                    lat,
                    lng,
                    datetime.now().isoformat(timespec="seconds"),
                ),
            )
    finally:
        if own_conn:
            conn.close()
    return {
        "id": cursor.lastrowid,
        "nama": nama,
        "alamat": alamat,
        "lat": lat,
        "lng": lng,
    }


def hapus_alamat(customer_id: int, alamat_id: int, conn=None) -> bool:
    """Hapus alamat milik customer ini; False jika tidak ada atau milik orang lain."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            cursor = conn.execute(
                "DELETE FROM alamat_customer WHERE id = ? AND customer_id = ?",
                (alamat_id, customer_id),
            )
    finally:
        if own_conn:
            conn.close()
    return cursor.rowcount > 0
