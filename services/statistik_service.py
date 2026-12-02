# services/statistik_service.py
# Statistik driver: riwayat, pendapatan, jarak, dan dampak (Peran 2). Tanpa poin.
from datetime import datetime, timedelta

from database.connection import get_connection
from services.ongkir_service import pendapatan_driver

_JUMLAH_RIWAYAT = 20

# Pesanan antar milik driver; parameter: driver_id.
_PESANAN = """
    FROM orders o
    JOIN listings l ON l.id = o.listing_id
    JOIN food_items fi ON fi.id = l.food_item_id
    JOIN users m ON m.id = fi.merchant_id
    LEFT JOIN tawaran t ON t.order_id = o.id AND t.driver_id = o.driver_id
                       AND t.status = 'diterima'
    WHERE o.driver_id = ? AND o.metode = 'antar'
"""
_WAKTU = "COALESCE(o.waktu_selesai, o.waktu_diantar, o.waktu_ditugaskan)"


def get_statistik_driver(driver_id: int, conn=None) -> dict:
    """Statistik pengantaran driver.

    - pendapatan: hari_ini, minggu_ini (sejak Senin), bulan_ini; 90% ongkir dari
      pesanan 'selesai' menurut waktu_selesai. Gagal terkirim dan batal tidak dibayar.
    - jumlah_pengantaran, total_km (rute driver -> merchant -> customer), dan
      dampak_kg (berat makanan terantar): dari pesanan 'selesai'.
    - riwayat: 20 pesanan terakhir yang selesai, gagal terkirim, atau batal, terbaru
      dulu; per pesanan: order_id, status, waktu, nama_menu, jumlah, nama_merchant,
      alamat_antar, jarak_meter, pendapatan.
    """
    sekarang = _sekarang()
    hari_ini = sekarang.replace(hour=0, minute=0, second=0, microsecond=0)
    mulai = {
        "hari_ini": hari_ini,
        "minggu_ini": hari_ini - timedelta(days=hari_ini.weekday()),
        "bulan_ini": hari_ini.replace(day=1),
    }
    # Batas kasar per tanggal (teks "YYYY-MM-DD"); jam dicek tepat di Python di bawah.
    sejak = min(mulai.values()).date().isoformat()

    own_conn = conn is None
    conn = conn or get_connection()
    try:
        # Total sejak awal dihitung database, jadi riwayat lama tidak ikut dimuat.
        jumlah, total_meter, total_gram = conn.execute(
            f"SELECT COUNT(*), SUM(t.jarak_meter), SUM(fi.berat_gram * o.jumlah) "
            f"{_PESANAN} AND o.status = 'selesai'",
            (driver_id,),
        ).fetchone()
        dibayar = conn.execute(
            f"SELECT {_WAKTU} AS waktu, o.ongkir {_PESANAN} "
            f"AND o.status = 'selesai' AND {_WAKTU} >= ?",
            (driver_id, sejak),
        ).fetchall()
        rows = conn.execute(
            f"""SELECT o.id, o.status, o.jumlah, o.ongkir, o.alamat_antar,
                       {_WAKTU} AS waktu, fi.nama_menu, m.nama AS nama_merchant,
                       t.jarak_meter
                {_PESANAN} AND o.status IN ('selesai', 'gagal_terkirim', 'dibatalkan')
                ORDER BY waktu DESC, o.id DESC LIMIT ?""",
            (driver_id, _JUMLAH_RIWAYAT),
        ).fetchall()
    finally:
        if own_conn:
            conn.close()

    pendapatan = dict.fromkeys(mulai, 0)
    for row in dibayar:  # pesanan tanpa waktu tidak dibayar, tapi tetap di total
        waktu = datetime.fromisoformat(row["waktu"])
        for periode, awal in mulai.items():
            if awal <= waktu <= sekarang:
                pendapatan[periode] += pendapatan_driver(row["ongkir"])

    return {
        "pendapatan": pendapatan,
        "jumlah_pengantaran": jumlah,
        "total_km": round((total_meter or 0) / 1000, 1),
        "dampak_kg": round((total_gram or 0) / 1000, 1),
        "riwayat": [
            {
                "order_id": row["id"],
                "status": row["status"],
                "waktu": row["waktu"],
                "nama_menu": row["nama_menu"],
                "jumlah": row["jumlah"],
                "nama_merchant": row["nama_merchant"],
                "alamat_antar": row["alamat_antar"],
                "jarak_meter": row["jarak_meter"],
                "pendapatan": (
                    pendapatan_driver(row["ongkir"])
                    if row["status"] == "selesai"
                    else 0
                ),
            }
            for row in rows
        ],
    }


def _sekarang() -> datetime:
    return datetime.now()  # dipalsukan di test untuk menguji batas hari/minggu/bulan
