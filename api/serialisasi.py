"""Bentuk data yang keluar dari API. Tanpa FastAPI.

Aturan tetap: Poin Pengantaran tertutup, jadi tidak ada angka poin, sanksi, atau
riwayatnya di respons mana pun. Pickup code hanya dilihat pihak yang harus
menunjukkannya: customer untuk pesanan ambil, driver untuk pesanan antar.
Merchant tidak pernah melihat kode.
"""

import sqlite3


def akun(user, status_akun: str) -> dict:
    return {
        "id": user.id,
        "nama": user.nama,
        "email": user.email,
        "role": user.role,
        "alamat": user.alamat,
        "status_akun": status_akun,
    }


def listing(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "food_item_id": row["food_item_id"],
        "nama_menu": row["nama_menu"],
        "nama_merchant": row["nama_merchant"],
        "harga_normal": row["harga_normal"],
        "harga_khusus": row["harga_khusus"],
        "stok": row["stok"],
        "batas_waktu_pengambilan": row["batas_waktu_pengambilan"],
        "status": row["status"],
    }


_UMUM = (
    "id",
    "listing_id",
    "jumlah",
    "status",
    "metode",
    "nama_menu",
    "harga_khusus",
    "waktu_pesan",
    "waktu_konfirmasi",
    "waktu_selesai",
    "batas_waktu_pengambilan",
    "alamat_antar",
    "ongkir",
)


def pesanan(row: sqlite3.Row, untuk: str) -> dict:
    """Pesanan untuk `untuk` = customer, merchant, atau driver."""
    hasil = {kunci: row[kunci] for kunci in _UMUM}
    hasil["total_harga"] = row["jumlah"] * row["harga_khusus"]
    if untuk == "customer":
        hasil["nama_merchant"] = row["nama_merchant"]
        hasil["alamat_merchant"] = row["alamat_merchant"]
        hasil["nama_driver"] = row["nama_driver"]
        # Pesanan antar: driver yang menunjukkan kode, bukan customer.
        if row["metode"] == "ambil" and row["status"] == "dikonfirmasi":
            hasil["pickup_code"] = row["pickup_code"]
    elif untuk == "merchant":
        hasil["nama_customer"] = row["nama_customer"]
        hasil["nama_driver"] = row["nama_driver"]
    elif untuk == "driver":
        hasil["nama_merchant"] = row["nama_merchant"]
        hasil["alamat_merchant"] = row["alamat_merchant"]
        hasil["nama_customer"] = row["nama_customer"]
        hasil["lat_antar"] = row["lat_antar"]
        hasil["lng_antar"] = row["lng_antar"]
        if row["status"] == "ditugaskan":  # ditunjukkan ke merchant saat mengambil
            hasil["pickup_code"] = row["pickup_code"]
    else:
        raise ValueError(f"penerima tidak dikenal: {untuk!r}")
    return hasil
