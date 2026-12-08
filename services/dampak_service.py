# services/dampak_service.py
# Food Impact Tracker customer: makanan dari pesanan selesai. Tanpa poin.
from datetime import date, datetime, timedelta

from database.connection import get_connection

HARI_TREN = 30

# Pesanan selesai milik customer, ambil maupun antar; parameter: customer_id.
_SELESAI = """
    FROM orders o
    JOIN listings l ON l.id = o.listing_id
    JOIN food_items fi ON fi.id = l.food_item_id
    WHERE o.customer_id = ? AND o.status = 'selesai'
"""
_GRAM = "COALESCE(SUM(fi.berat_gram * o.jumlah), 0)"  # menu tanpa berat tidak dihitung


def get_dampak_customer(customer_id: int, conn=None) -> dict:
    """Makanan yang diselamatkan customer ini.

    - total_porsi: jumlah porsi semua pesanan 'selesai' sejak awal.
    - total_gram: berat_gram x jumlah, hanya dari menu yang punya berat.
    - ada_tanpa_berat: True jika ada pesanan selesai dari menu tanpa berat (porsinya
      dihitung, beratnya tidak), supaya layar memberi keterangan.
    - tren: 30 hari terakhir sampai hari ini, terlama dulu: {tanggal, porsi, gram};
      tanggal = hari pesanan selesai, hari tanpa pesanan bernilai 0.

    shortcut: berat memakai berat_gram menu saat ini, jadi dampak lama ikut berubah
    jika merchant mengubah beratnya; simpan berat di orders jika itu jadi masalah.
    """
    hari_ini = _sekarang().date()
    tanggal = [hari_ini - timedelta(days=i) for i in range(HARI_TREN - 1, -1, -1)]

    own_conn = conn is None
    conn = conn or get_connection()
    try:
        porsi, gram, tanpa_berat = conn.execute(
            f"SELECT COALESCE(SUM(o.jumlah), 0), {_GRAM}, "
            f"COUNT(*) - COUNT(fi.berat_gram) {_SELESAI}",
            (customer_id,),
        ).fetchone()
        # waktu_selesai berformat ISO "YYYY-MM-DDTHH:MM:SS", jadi bisa dibandingkan
        # sebagai teks; selesai tanpa waktu hanya masuk total.
        per_hari = {
            row["hari"]: row
            for row in conn.execute(
                f"""SELECT substr(o.waktu_selesai, 1, 10) AS hari,
                           SUM(o.jumlah) AS porsi, {_GRAM} AS gram
                    {_SELESAI} AND o.waktu_selesai >= ?
                    GROUP BY hari""",
                (customer_id, tanggal[0].isoformat()),
            )
        }
    finally:
        if own_conn:
            conn.close()

    return {
        "total_porsi": porsi,
        "total_gram": gram,
        "ada_tanpa_berat": tanpa_berat > 0,
        "tren": [_hari(t, per_hari.get(t.isoformat())) for t in tanggal],
    }


def _hari(tanggal: date, row) -> dict:
    return {
        "tanggal": tanggal.isoformat(),
        "porsi": row["porsi"] if row else 0,
        "gram": row["gram"] if row else 0,
    }


def _sekarang() -> datetime:
    return datetime.now()  # dipalsukan di test untuk menguji batas 30 hari
