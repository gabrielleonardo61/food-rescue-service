
"""Operasi pencatatan produksi dan penjualan untuk Role 1."""
import sqlite3
from datetime import date

from database.connection import get_connection


def _validate_record(tanggal, jumlah_produksi, jumlah_terjual):
    try:
        format_benar = date.fromisoformat(tanggal).isoformat() == tanggal
    except (TypeError, ValueError):
        format_benar = False
    if not format_benar:
        raise ValueError("Tanggal harus menggunakan format YYYY-MM-DD.")

    for label, value in (
        ("Produksi", jumlah_produksi),
        ("Penjualan", jumlah_terjual),
    ):
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            raise ValueError(
                f"Jumlah {label.lower()} harus bilangan bulat nol atau lebih."
            )

    if jumlah_terjual > jumlah_produksi:
        raise ValueError("Jumlah terjual tidak boleh melebihi jumlah produksi.")


def add_daily_record(
    merchant_id, food_item_id, tanggal, jumlah_produksi, jumlah_terjual
):
    _validate_record(tanggal, jumlah_produksi, jumlah_terjual)

    conn = get_connection()
    try:
        item = conn.execute(
            """SELECT id FROM food_items
               WHERE id = ? AND merchant_id = ? AND aktif = 1""",
            (food_item_id, merchant_id),
        ).fetchone()

        if item is None:
            raise ValueError(
                "Menu tidak ditemukan, bukan milik merchant, atau sudah nonaktif."
            )

        try:
            cursor = conn.execute(
                """INSERT INTO daily_records
                   (food_item_id, tanggal, jumlah_produksi, jumlah_terjual)
                   VALUES (?, ?, ?, ?)""",
                (food_item_id, tanggal, jumlah_produksi, jumlah_terjual),
            )
        except sqlite3.IntegrityError:
            raise ValueError(
                "Catatan menu ini untuk tanggal tersebut sudah ada."
            ) from None
        conn.commit()
        return cursor.lastrowid
    finally:
        conn.close()


def get_daily_records(merchant_id, limit=100):
    if isinstance(limit, bool) or not isinstance(limit, int) or limit < 1:
        raise ValueError("Batas riwayat harus bilangan bulat positif.")

    conn = get_connection()
    try:
        return conn.execute(
            """SELECT dr.id, dr.food_item_id, dr.tanggal, fi.nama_menu, dr.jumlah_produksi,
                      dr.jumlah_terjual,
                      MAX(dr.jumlah_produksi - dr.jumlah_terjual, 0) AS surplus
               FROM daily_records dr
               JOIN food_items fi ON fi.id = dr.food_item_id
               WHERE fi.merchant_id = ?
               ORDER BY dr.tanggal DESC, dr.id DESC LIMIT ?""",
            (merchant_id, limit),
        ).fetchall()
    finally:
        conn.close()


def get_dashboard_summary(merchant_id):
    conn = get_connection()
    try:
        return conn.execute(
            """SELECT
                 (SELECT COUNT(*) FROM food_items
                  WHERE merchant_id = ? AND aktif = 1) AS menu_aktif,
                 COALESCE(SUM(dr.jumlah_produksi), 0) AS total_produksi,
                 COALESCE(SUM(dr.jumlah_terjual), 0) AS total_terjual,
                 COALESCE(SUM(MAX(dr.jumlah_produksi - dr.jumlah_terjual, 0)), 0)
                    AS total_surplus
               FROM food_items fi
               LEFT JOIN daily_records dr ON dr.food_item_id = fi.id
               WHERE fi.merchant_id = ?""",
            (merchant_id, merchant_id),
        ).fetchone()
    finally:
        conn.close()


def get_daily_chart_data(merchant_id):
    conn = get_connection()
    try:
        return conn.execute(
            """SELECT dr.tanggal,
                      SUM(dr.jumlah_produksi) AS produksi,
                      SUM(dr.jumlah_terjual) AS terjual
               FROM daily_records dr
               JOIN food_items fi ON fi.id = dr.food_item_id
               WHERE fi.merchant_id = ?
               GROUP BY dr.tanggal ORDER BY dr.tanggal""",
            (merchant_id,),
        ).fetchall()
    finally:
        conn.close()
