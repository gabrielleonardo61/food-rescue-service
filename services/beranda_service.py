# services/beranda_service.py
# Isi beranda customer: listing yang tersedia, dikelompokkan dalam empat daftar (Peran 2).
from datetime import datetime

from database.connection import get_connection
from services.lokasi_service import jarak_garis_lurus

_JUMLAH_PER_DAFTAR = 10

# Sama dengan listing_service.get_available_listings, ditambah merchant yang
# pendaftaran terakhirnya diterima. Parameter: waktu sekarang.
_TERSEDIA = """
    SELECT l.id AS listing_id, l.harga_khusus, l.stok, l.batas_waktu_pengambilan,
           fi.nama_menu, fi.kategori, fi.foto_url, fi.harga_normal,
           m.id AS merchant_id, m.nama AS nama_merchant, lm.lat, lm.lng
    FROM listings l
    JOIN food_items fi ON fi.id = l.food_item_id
    JOIN users m ON m.id = fi.merchant_id
    LEFT JOIN lokasi_user lm ON lm.user_id = m.id
    WHERE l.status = 'aktif' AND l.stok > 0 AND fi.aktif = 1
      AND l.batas_waktu_pengambilan > ?
      AND (SELECT p.status FROM pendaftaran p WHERE p.user_id = m.id
           ORDER BY p.id DESC LIMIT 1) = 'diterima'
"""


def get_beranda(
    customer_id: int | None = None,
    lat: float | None = None,
    lng: float | None = None,
    conn=None,
) -> dict:
    """Empat daftar listing untuk beranda, masing-masing paling banyak 10:

    - diskon_terbesar: potongan dari harga normal terbesar (listing tanpa diskon
      tidak masuk)
    - segera_berakhir: batas pengambilan paling dekat
    - terdekat: jarak garis lurus dari (lat, lng) customer ke toko; kosong tanpa lokasi
    - untukmu: kategori yang paling sering dipesan customer; kosong tanpa riwayat

    Setiap listing: listing_id, nama_menu, kategori, foto_url, merchant_id,
    nama_merchant, harga_normal, harga_khusus, diskon_persen, stok,
    batas_waktu_pengambilan, jarak_meter (None tanpa lokasi customer atau toko).
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        rows = conn.execute(
            _TERSEDIA + " ORDER BY l.batas_waktu_pengambilan, l.id",
            (datetime.now().isoformat(timespec="seconds"),),
        ).fetchall()
        kategori_favorit = (
            _kategori_favorit(conn, customer_id) if customer_id is not None else []
        )
    finally:
        if own_conn:
            conn.close()

    listing = [_listing(row, lat, lng) for row in rows]  # urut batas pengambilan
    peringkat = {kategori: i for i, kategori in enumerate(kategori_favorit)}
    return {
        "diskon_terbesar": sorted(
            (x for x in listing if x["diskon_persen"] > 0),
            key=lambda x: -x["diskon_persen"],
        )[:_JUMLAH_PER_DAFTAR],
        "segera_berakhir": listing[:_JUMLAH_PER_DAFTAR],
        "terdekat": sorted(
            (x for x in listing if x["jarak_meter"] is not None),
            key=lambda x: x["jarak_meter"],
        )[:_JUMLAH_PER_DAFTAR],
        "untukmu": sorted(
            (x for x in listing if x["kategori"] in peringkat),
            key=lambda x: peringkat[x["kategori"]],
        )[:_JUMLAH_PER_DAFTAR],
    }


def _kategori_favorit(conn, customer_id: int) -> list[str]:
    """Kategori pesanan customer yang tidak batal, dari yang paling sering."""
    return [
        row[0]
        for row in conn.execute(
            """SELECT fi.kategori FROM orders o
               JOIN listings l ON l.id = o.listing_id
               JOIN food_items fi ON fi.id = l.food_item_id
               WHERE o.customer_id = ? AND fi.kategori IS NOT NULL
                 AND o.status NOT IN ('dibatalkan', 'kedaluwarsa')
               GROUP BY fi.kategori
               ORDER BY COUNT(*) DESC, MAX(o.waktu_pesan) DESC""",
            (customer_id,),
        )
    ]


def _listing(row, lat: float | None, lng: float | None) -> dict:
    harga_normal = row["harga_normal"]
    diskon = (  # dibulatkan ke bawah: label "hemat 33%" tidak pernah melebihi aslinya
        (harga_normal - row["harga_khusus"]) * 100 // harga_normal
        if harga_normal > 0
        else 0
    )
    ada_lokasi = None not in (lat, lng, row["lat"], row["lng"])
    return {
        "listing_id": row["listing_id"],
        "nama_menu": row["nama_menu"],
        "kategori": row["kategori"],
        "foto_url": row["foto_url"],
        "merchant_id": row["merchant_id"],
        "nama_merchant": row["nama_merchant"],
        "harga_normal": harga_normal,
        "harga_khusus": row["harga_khusus"],
        "diskon_persen": max(0, diskon),
        "stok": row["stok"],
        "batas_waktu_pengambilan": row["batas_waktu_pengambilan"],
        "jarak_meter": (
            round(jarak_garis_lurus((lat, lng), (row["lat"], row["lng"])))
            if ada_lokasi
            else None
        ),
    }
