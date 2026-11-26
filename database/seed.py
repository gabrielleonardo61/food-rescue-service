"""
Skrip pengisi data demo untuk FoodRescue.
Jalankan sekali setelah schema.sql dibuat, agar ada data untuk
testing dashboard, analisis surplus, dan listing/order.
"""

import sqlite3
import secrets
from datetime import date, timedelta, datetime

from database.connection import get_connection


def clear_data(conn: sqlite3.Connection) -> None:
    """Kosongkan tabel sebelum isi ulang, supaya seed bisa dijalankan berkali-kali."""
    tables = ["orders", "listings", "daily_records", "food_items", "users"]
    for table in tables:
        conn.execute(f"DELETE FROM {table}")
    conn.commit()


def seed_users(conn: sqlite3.Connection) -> dict:
    """Buat 1 merchant dan 2 customer demo. Password demo: 'password123' (belum di-hash asli,
    ganti dengan bcrypt.hashpw(...) saat auth_service Peran 3 sudah siap)."""
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Warung Bu Sari", "merchant@demo.com", "demo_hash_merchant", "merchant"),
    )
    merchant_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Dimas", "customer1@demo.com", "demo_hash_customer1", "customer"),
    )
    customer1_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Nadia", "customer2@demo.com", "demo_hash_customer2", "customer"),
    )
    customer2_id = cur.lastrowid

    conn.commit()
    return {"merchant_id": merchant_id, "customer1_id": customer1_id, "customer2_id": customer2_id}


def seed_food_items(conn: sqlite3.Connection, merchant_id: int) -> dict:
    """Buat 2 menu demo milik merchant."""
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO food_items (merchant_id, nama_menu, kategori, harga_normal, aktif) "
        "VALUES (?, ?, ?, ?, ?)",
        (merchant_id, "Nasi Padang", "makanan berat", 20000, 1),
    )
    nasi_padang_id = cur.lastrowid

    cur.execute(
        "INSERT INTO food_items (merchant_id, nama_menu, kategori, harga_normal, aktif) "
        "VALUES (?, ?, ?, ?, ?)",
        (merchant_id, "Es Teh Manis", "minuman", 5000, 1),
    )
    es_teh_id = cur.lastrowid

    conn.commit()
    return {"nasi_padang_id": nasi_padang_id, "es_teh_id": es_teh_id}


def seed_daily_records(conn: sqlite3.Connection, food_item_id: int) -> None:
    """Isi 10 hari riwayat produksi/penjualan untuk satu menu,
    supaya Production Recommendation punya cukup data (minimal 7 hari)."""
    cur = conn.cursor()
    today = date.today()

    # Pola: produksi cenderung lebih tinggi dari penjualan, supaya ada surplus
    data = [
        (10, 30, 25),
        (9, 30, 28),
        (8, 35, 30),
        (7, 30, 22),
        (6, 32, 29),
        (5, 30, 20),
        (4, 35, 33),
        (3, 30, 24),
        (2, 32, 30),
        (1, 30, 26),
    ]
    for hari_lalu, produksi, terjual in data:
        tanggal = today - timedelta(days=hari_lalu)
        cur.execute(
            "INSERT INTO daily_records (food_item_id, tanggal, jumlah_produksi, jumlah_terjual) "
            "VALUES (?, ?, ?, ?)",
            (food_item_id, tanggal.isoformat(), produksi, terjual),
        )
    conn.commit()


def seed_listings(conn: sqlite3.Connection, food_item_id: int) -> int:
    """Buat satu listing surplus aktif, batas waktu pengambilan 3 jam dari sekarang."""
    cur = conn.cursor()
    batas_waktu = datetime.now() + timedelta(hours=3)
    cur.execute(
        "INSERT INTO listings (food_item_id, harga_khusus, stok, batas_waktu_pengambilan, status) "
        "VALUES (?, ?, ?, ?, ?)",
        (food_item_id, 10000, 5, batas_waktu.isoformat(timespec="seconds"), "aktif"),
    )
    listing_id = cur.lastrowid
    conn.commit()
    return listing_id


def seed_orders(conn: sqlite3.Connection, listing_id: int, customer1_id: int, customer2_id: int) -> None:
    """Buat 2 order demo: satu masih pending (pickup_code NULL),
    satu sudah dikonfirmasi (pickup_code terisi)."""
    cur = conn.cursor()
    now = datetime.now().isoformat(timespec="seconds")

    # Order 1: masih pending, pickup_code belum ada
    cur.execute(
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, pickup_code, waktu_pesan) "
        "VALUES (?, ?, ?, ?, ?, ?)",
        (listing_id, customer1_id, 2, "pending", None, now),
    )

    # Order 2: sudah dikonfirmasi, pickup_code dibuat
    pickup_code = secrets.token_hex(3).upper()
    cur.execute(
        "INSERT INTO orders "
        "(listing_id, customer_id, jumlah, status, pickup_code, waktu_pesan, waktu_konfirmasi) "
        "VALUES (?, ?, ?, ?, ?, ?, ?)",
        (listing_id, customer2_id, 1, "dikonfirmasi", pickup_code, now, now),
    )

    conn.commit()


def run():
    conn = get_connection()
    clear_data(conn)

    users = seed_users(conn)
    items = seed_food_items(conn, users["merchant_id"])
    seed_daily_records(conn, items["nasi_padang_id"])
    listing_id = seed_listings(conn, items["nasi_padang_id"])
    seed_orders(conn, listing_id, users["customer1_id"], users["customer2_id"])

    conn.close()
    print("Seed data berhasil dibuat.")


if __name__ == "__main__":
    run()