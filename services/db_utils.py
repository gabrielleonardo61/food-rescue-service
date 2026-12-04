"""Helper transaksi database untuk service Peran 3."""

import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from datetime import datetime

from database.connection import get_connection


@contextmanager
def transaction() -> Iterator[sqlite3.Connection]:
    """Commit jika sukses, rollback jika error, dan selalu menutup koneksi."""
    conn = get_connection()
    try:
        with conn:
            yield conn
    finally:
        conn.close()


def now_text() -> str:
    # Format sama dengan seed.py, sehingga bisa dibandingkan sebagai teks.
    return datetime.now().isoformat(timespec="seconds")


def expire_outdated() -> None:
    """Tandai listing dan order yang sudah melewati batas pengambilan.

    Order ditugaskan dan menunggu_customer ikut kedaluwarsa tanpa sanksi.
    Order diantar tidak pernah kedaluwarsa: makanan sudah di tangan driver.
    """
    now = now_text()
    with transaction() as conn:
        conn.execute(
            """UPDATE orders SET status = 'kedaluwarsa'
               WHERE status IN ('pending', 'dikonfirmasi', 'menunggu_customer',
                                'ditugaskan')
                 AND listing_id IN (SELECT id FROM listings
                                    WHERE batas_waktu_pengambilan <= ?)""",
            (now,),
        )
        conn.execute(
            """UPDATE listings SET status = 'kedaluwarsa'
               WHERE batas_waktu_pengambilan <= ? AND status != 'kedaluwarsa'""",
            (now,),
        )
