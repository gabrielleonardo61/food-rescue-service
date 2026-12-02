# database/connection.py
import os
import sqlite3

DB_PATH = os.path.join(os.path.dirname(__file__), "..", "data", "foodrescue.db")
SCHEMA_PATH = os.path.join(os.path.dirname(__file__), "schema.sql")
SCHEMA_VERSION = 4  # sama dengan PRAGMA user_version di schema.sql


def get_connection() -> sqlite3.Connection:
    """Buka koneksi ke database SQLite, dengan foreign key aktif."""
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    baru = not os.path.exists(DB_PATH)
    conn = sqlite3.connect(DB_PATH)

    # Agar hasil query bisa diakses menggunakan nama kolom
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    if baru:  # buat tabel di DB baru, agar halaman mana pun aman dibuka pertama kali
        with open(SCHEMA_PATH, "r", encoding="utf-8") as f:
            conn.executescript(f.read())
    else:
        versi = conn.execute("PRAGMA user_version").fetchone()[0]
        if versi != SCHEMA_VERSION:
            # tabel lama tidak ikut berubah, jadi DB harus dibuat ulang
            conn.close()
            raise RuntimeError(
                f"Database memakai schema versi {versi}, kode butuh versi "
                f"{SCHEMA_VERSION}. Hapus data/foodrescue.db, lalu jalankan: "
                "python -m database.seed"
            )
    return conn


def init_db() -> None:
    """Jalankan schema.sql untuk membuat tabel dan indeks yang belum ada."""
    baru = not os.path.exists(DB_PATH)
    conn = get_connection()
    if not baru:  # DB baru sudah dibuat lengkap oleh get_connection()
        with open(SCHEMA_PATH, "r", encoding="utf-8") as f:
            conn.executescript(f.read())
        conn.commit()
    conn.close()


if __name__ == "__main__":
    init_db()
    print("Database berhasil diinisialisasi.")
