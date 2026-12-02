"""
Skrip pengisi data demo untuk FoodRescue.
Jalankan sekali setelah schema.sql dibuat, agar ada data untuk
testing dashboard, analisis surplus, listing/order, dan pengantaran driver.
"""

import json
import sqlite3
import sys
from datetime import date, datetime, timedelta

from database.connection import get_connection, init_db
from services import pendaftaran_service, poin_service
from services.auth_service import hash_password
from services.order_service import generate_pickup_code


def clear_data(conn: sqlite3.Connection) -> None:
    """Kosongkan tabel sebelum isi ulang, supaya seed bisa dijalankan berkali-kali."""
    tables = [
        "pendaftaran",
        "perangkat",
        "tawaran",
        "riwayat_poin",
        "lokasi_user",
        "orders",
        "listings",
        "daily_records",
        "food_items",
        "users",
    ]
    for table in tables:
        conn.execute(f"DELETE FROM {table}")
    conn.commit()


def seed_users(conn: sqlite3.Connection) -> dict:
    """Buat 1 merchant, 2 customer, 2 driver, dan 1 calon driver yang ditolak.
    Password demo: 'password123'."""
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role, alamat) VALUES (?, ?, ?, ?, ?)",
        (
            "Warung Bu Sari",
            "merchant@demo.com",
            hash_password("password123"),
            "merchant",
            "Jl. Kenanga No. 12, Gambir",
        ),
    )
    merchant_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Dimas", "customer1@demo.com", hash_password("password123"), "customer"),
    )
    customer1_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Nadia", "customer2@demo.com", hash_password("password123"), "customer"),
    )
    customer2_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Budi", "driver1@demo.com", hash_password("password123"), "driver"),
    )
    driver1_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Rina", "driver2@demo.com", hash_password("password123"), "driver"),
    )
    driver2_id = cur.lastrowid

    cur.execute(
        "INSERT INTO users (nama, email, password_hash, role) VALUES (?, ?, ?, ?)",
        ("Joko", "driver3@demo.com", hash_password("password123"), "driver"),
    )
    driver_ditolak_id = cur.lastrowid

    conn.commit()
    return {
        "merchant_id": merchant_id,
        "customer1_id": customer1_id,
        "customer2_id": customer2_id,
        "driver1_id": driver1_id,
        "driver2_id": driver2_id,
        "driver_ditolak_id": driver_ditolak_id,
    }


def seed_food_items(conn: sqlite3.Connection, merchant_id: int) -> dict:
    """Buat 2 menu demo milik merchant."""
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO food_items (merchant_id, nama_menu, kategori, harga_normal, aktif, berat_gram) "
        "VALUES (?, ?, ?, ?, ?, ?)",
        (merchant_id, "Nasi Padang", "makanan berat", 20000, 1, 400),
    )
    nasi_padang_id = cur.lastrowid

    cur.execute(
        "INSERT INTO food_items (merchant_id, nama_menu, kategori, harga_normal, aktif, berat_gram) "
        "VALUES (?, ?, ?, ?, ?, ?)",
        (merchant_id, "Es Teh Manis", "minuman", 5000, 1, 350),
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


def seed_orders(
    conn: sqlite3.Connection, listing_id: int, customer1_id: int, customer2_id: int
) -> None:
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
    pickup_code = generate_pickup_code()
    cur.execute(
        "INSERT INTO orders "
        "(listing_id, customer_id, jumlah, status, pickup_code, waktu_pesan, waktu_konfirmasi) "
        "VALUES (?, ?, ?, ?, ?, ?, ?)",
        (listing_id, customer2_id, 1, "dikonfirmasi", pickup_code, now, now),
    )

    conn.commit()


def seed_pengantaran(conn: sqlite3.Connection, users: dict, listing_id: int) -> None:
    """Data demo pengantaran: lokasi toko, posisi driver, riwayat poin, dan 2 order
    antar yang menunggu driver.

    Posisi driver sengaja dicatat kemarin, jadi driver dianggap offline dan Google
    tidak dipanggil sampai posisi driver diperbarui. Ongkir 8000 = tarif dasar, karena
    semua alamat demo kurang dari 4 km dari toko. Poin dicatat lewat catat_poin supaya
    sesuai aturan: driver2 85, Nadia 85 (order-nya ditawarkan setelah order Dimas).
    Order antar batal otomatis 5 menit setelah dikonfirmasi jika tidak ada driver yang
    menerima, jadi jalankan seed ulang sesaat sebelum mencoba alur driver.
    """

    def teks(waktu: datetime) -> str:
        return waktu.isoformat(timespec="seconds")

    cur = conn.cursor()
    sekarang = datetime.now()
    kemarin = teks(sekarang - timedelta(days=1))
    cur.executemany(
        "INSERT INTO lokasi_user (user_id, lat, lng, waktu) VALUES (?, ?, ?, ?)",
        [
            (users["merchant_id"], -6.1754, 106.8272, teks(sekarang)),  # Gambir
            (users["driver1_id"], -6.1865, 106.8230, kemarin),
            (users["driver2_id"], -6.1700, 106.8400, kemarin),
        ],
    )

    pesan_antar = (
        "INSERT INTO orders (listing_id, customer_id, jumlah, status, pickup_code, "
        "waktu_pesan, waktu_konfirmasi, metode, alamat_antar, lat_antar, lng_antar, "
        "ongkir, driver_id) VALUES (?, ?, 1, ?, ?, ?, ?, 'antar', ?, ?, ?, 8000, ?)"
    )
    nadia = users["customer2_id"]
    alamat_nadia = ("Jl. Cikini Raya No. 8, Menteng", -6.1912, 106.8394)

    # Kemarin: driver2 batal setelah mengambil makanan, Nadia batal 3 kali saat diantar.
    riwayat = [(users["driver2_id"], "driver_batal_diantar")]
    riwayat += [(nadia, "customer_batal_diantar")] * 3
    for user_id, kejadian in riwayat:
        cur.execute(
            pesan_antar,
            (
                listing_id,
                nadia,
                "dibatalkan",
                None,
                kemarin,
                kemarin,
                *alamat_nadia,
                users["driver2_id"],
            ),
        )
        poin_service.catat_poin(conn, user_id, kejadian, cur.lastrowid)

    # Menunggu driver: Nadia dikonfirmasi lebih dulu, tetapi poinnya lebih rendah,
    # jadi order Dimas ditawarkan lebih dulu.
    alamat_dimas = ("Jl. Kebon Sirih No. 21, Menteng", -6.1834, 106.8301)
    for customer_id, menit_lalu, alamat in [
        (nadia, 3, alamat_nadia),
        (users["customer1_id"], 1, alamat_dimas),
    ]:
        waktu = teks(sekarang - timedelta(minutes=menit_lalu))
        cur.execute(
            pesan_antar,
            (
                listing_id,
                customer_id,
                "dikonfirmasi",
                generate_pickup_code(),
                waktu,
                waktu,
                *alamat,
                None,
            ),
        )
    conn.commit()


def seed_pendaftaran(conn: sqlite3.Connection, users: dict) -> None:
    """Pendaftaran di periode kuartal ini: merchant dan kedua driver diterima, Joko
    ditolak (SIM kedaluwarsa, motor terlalu tua), jadi baru bisa daftar kuartal depan.
    Tanggal dokumen dihitung dari hari ini supaya tetap berlaku kapan pun seed dijalankan.
    Hasil dan alasan memakai penilaian asli, jadi form di sini selalu berbentuk sah.
    """
    hari_ini = date.today()
    awal_kuartal = date(hari_ini.year, (hari_ini.month - 1) // 3 * 3 + 1, 1)
    kuartal = pendaftaran_service.periode_pendaftaran(hari_ini)["kuartal"]
    waktu = f"{awal_kuartal.isoformat()}T09:00:00"  # hari pertama periode pendaftaran
    berlaku = (hari_ini + timedelta(days=730)).isoformat()

    def driver(tanggal_lahir, no_hp, plat, sim_sampai, tahun_motor):
        return {
            "tanggal_lahir": tanggal_lahir,
            "no_hp": no_hp,
            "no_sim": "1234-5678-9012",
            "sim_berlaku_sampai": sim_sampai,
            "plat_nomor": plat,
            "stnk_berlaku_sampai": berlaku,
            "tahun_motor": tahun_motor,
            "setuju_sk": True,
        }

    merchant = {
        "nama_usaha": "Warung Bu Sari",
        "jenis_usaha": "makanan",
        "alamat": "Jl. Kenanga No. 12, Gambir",
        "lat": -6.1754,
        "lng": 106.8272,
        "jam_buka": "08:00",
        "jam_tutup": "21:00",
        "nib": "1234567890123",
        "pernyataan_keamanan_pangan": True,
        "no_hp": "081234567801",
        "setuju_sk": True,
    }
    tahun = hari_ini.year
    pengajuan = [
        (users["merchant_id"], "merchant", merchant),
        (
            users["driver1_id"],
            "driver",
            driver("1995-04-12", "081234567802", "B 1234 KJA", berlaku, tahun - 3),
        ),
        (
            users["driver2_id"],
            "driver",
            driver("1998-09-30", "081234567803", "B 5678 TRN", berlaku, tahun - 6),
        ),
        (
            users["driver_ditolak_id"],
            "driver",
            driver(
                "1990-01-05",
                "081234567804",
                "B 9012 XYZ",
                (hari_ini - timedelta(days=30)).isoformat(),
                tahun - 18,
            ),
        ),
    ]

    def alasan(role: str, data: dict) -> list[str]:
        if role == "driver":
            return pendaftaran_service.nilai_driver(data, hari_ini)
        return pendaftaran_service.nilai_merchant(data)

    conn.executemany(
        "INSERT INTO pendaftaran (user_id, role_diajukan, kuartal, data, status, alasan, "
        "waktu) VALUES (?, ?, ?, ?, ?, ?, ?)",
        [
            (
                user_id,
                role,
                kuartal,
                json.dumps(data),
                "ditolak" if (hasil := alasan(role, data)) else "diterima",
                json.dumps(hasil),
                waktu,
            )
            for user_id, role, data in pengajuan
        ],
    )
    conn.commit()


def run(reset: bool = False):
    init_db()
    conn = get_connection()
    if not reset and conn.execute("SELECT 1 FROM users LIMIT 1").fetchone():
        conn.close()
        print(
            "Database sudah berisi data. Jalankan dengan --reset untuk menghapus dan mengisi ulang."
        )
        return
    clear_data(conn)

    users = seed_users(conn)
    items = seed_food_items(conn, users["merchant_id"])
    seed_daily_records(conn, items["nasi_padang_id"])
    listing_id = seed_listings(conn, items["nasi_padang_id"])
    seed_orders(conn, listing_id, users["customer1_id"], users["customer2_id"])
    seed_pengantaran(conn, users, listing_id)
    seed_pendaftaran(conn, users)

    conn.close()
    print("Seed data berhasil dibuat.")


if __name__ == "__main__":
    run(reset="--reset" in sys.argv)
