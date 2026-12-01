# services/poin_service.py
# Poin Pengantaran dan notifikasi order untuk driver (Peran 2).
# Logika tertutup: poin tidak pernah dikembalikan ke halaman. Poin hanya dipakai
# untuk memilih order mana yang ditawarkan lebih dulu dan ke driver mana.
import json
import logging
import sqlite3
import time
from datetime import datetime, timedelta

import requests

from database.connection import get_connection
from services import lokasi_service, ongkir_service

_log = logging.getLogger(__name__)

_POIN_AWAL = 100  # sekaligus batas atas; poin = 100 + SUM(riwayat_poin.perubahan)
_DURASI_TAWARAN = timedelta(seconds=30)
_BATAS_ONLINE = timedelta(minutes=2)  # driver online jika posisinya baru diperbarui
_BATAS_TANPA_DRIVER = timedelta(minutes=5)  # sejak merchant konfirmasi, lalu batal
_JEDA_SALAH_PENCET = timedelta(minutes=5)  # customer batal sejak driver ditugaskan
_BATAS_JARAK_METER = 20_000  # rute driver -> merchant -> customer
_DETIK_PER_KM_KE_MERCHANT = 180  # batas waktu driver sampai merchant: 3 menit/km
_MIN_KE_MERCHANT = timedelta(minutes=10)
_JEDA_GAGAL_DETIK = 60  # pasangan order-driver yang rutenya gagal tidak dicoba ulang

# (order_id, driver_id) -> waktu monotonic kapan boleh dicoba lagi.
# shortcut: disimpan di memori proses, hilang saat restart; cukup untuk satu server
# Streamlit, pindahkan ke tabel jika aplikasi berjalan di beberapa proses.
_gagal: dict[tuple[int, int], float] = {}

# Kunci = `kejadian` di catat_poin().
_ATURAN_POIN = {
    "pesanan_selesai": 10,  # customer, hanya pesanan antar
    "antar_selesai": 10,  # driver, terkirim di titik antar (walau telat ke merchant)
    "antar_gagal_terkirim": -10,  # driver, ditandai terkirim di luar titik antar
    "customer_batal_ditugaskan": -5,  # driver menuju merchant
    "customer_batal_diantar": -5,  # driver menuju customer
    "driver_batal_ditugaskan": -10,  # sebelum mengambil makanan
    "driver_batal_diantar": -15,  # setelah mengambil makanan
    "driver_telat": -5,  # dicatat sistem, lihat _hukum_driver_telat
}

# Order antar yang sedang menunggu driver; parameter: waktu sekarang.
_ORDER_MENUNGGU = """
    SELECT o.id FROM orders o JOIN listings l ON l.id = o.listing_id
    WHERE o.metode = 'antar' AND o.status = 'dikonfirmasi' AND o.driver_id IS NULL
      AND l.batas_waktu_pengambilan > ?
"""

_SELECT_TAWARAN = """
    SELECT t.id, t.order_id, t.waktu, t.jarak_meter, t.durasi_detik, t.rute,
           o.jumlah, o.alamat_antar, o.ongkir, o.lat_antar, o.lng_antar,
           fi.nama_menu, fi.kategori, fi.berat_gram,
           m.nama AS nama_merchant, m.alamat AS alamat_merchant,
           lm.lat AS lat_merchant, lm.lng AS lng_merchant,
           ld.lat AS lat_driver, ld.lng AS lng_driver
    FROM tawaran t
    JOIN orders o ON o.id = t.order_id
    JOIN listings l ON l.id = o.listing_id
    JOIN food_items fi ON fi.id = l.food_item_id
    JOIN users m ON m.id = fi.merchant_id
    JOIN lokasi_user lm ON lm.user_id = m.id
    JOIN lokasi_user ld ON ld.user_id = t.driver_id
"""


def catat_poin(
    conn: sqlite3.Connection, user_id: int, kejadian: str, order_id: int
) -> None:
    """Terapkan _ATURAN_POIN[kejadian] ke poin user dan catat di riwayat_poin.

    Tidak commit: dipanggil di dalam transaction() milik order_service, supaya
    status pesanan dan poin berubah bersama. Tidak mencatat apa pun untuk
    pesanan_selesai pada pesanan ambil sendiri, dan untuk customer yang batal dalam
    5 menit sejak driver ditugaskan (jeda salah pencet).
    """
    if kejadian not in _ATURAN_POIN:
        raise ValueError(f"kejadian tidak dikenal: {kejadian!r}")
    order = conn.execute(
        "SELECT metode, waktu_ditugaskan FROM orders WHERE id = ?", (order_id,)
    ).fetchone()
    if order is None:
        raise ValueError(f"order tidak ditemukan: {order_id}")
    metode, waktu_ditugaskan = order[0], order[1]
    if kejadian == "pesanan_selesai" and metode == "ambil":
        return
    if (
        kejadian.startswith("customer_batal")
        and waktu_ditugaskan
        and datetime.now() - datetime.fromisoformat(waktu_ditugaskan)
        < _JEDA_SALAH_PENCET
    ):
        return
    lama = _poin(conn, user_id)
    baru = min(_POIN_AWAL, max(0, lama + _ATURAN_POIN[kejadian]))
    conn.execute(
        "INSERT INTO riwayat_poin (user_id, order_id, perubahan, alasan, waktu) "
        "VALUES (?, ?, ?, ?, ?)",
        (user_id, order_id, baru - lama, kejadian, _teks(datetime.now())),
    )


def get_tawaran(driver_id: int, conn=None) -> dict | None:
    """Notifikasi order aktif untuk driver ini, atau None. Tanpa poin.

    Membagikan tawaran yang tertunda lebih dulu. Isi: id, order_id, sisa_detik,
    batas_detik, nama_menu, kategori, jumlah, berat_total_gram (None jika merchant
    belum mengisi berat), nama_merchant, alamat_merchant, alamat_antar, pendapatan
    (bagian driver dari ongkir), jarak_meter, durasi_detik, legs, titik (lat/lng
    driver, merchant, customer).
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        _bagikan_tawaran(conn)
        row = conn.execute(
            _SELECT_TAWARAN + " WHERE t.driver_id = ? AND t.status = 'aktif'",
            (driver_id,),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        return None

    berlalu = datetime.now() - datetime.fromisoformat(row["waktu"])
    return {
        "id": row["id"],
        "order_id": row["order_id"],
        "sisa_detik": max(0, round((_DURASI_TAWARAN - berlalu).total_seconds())),
        "batas_detik": round(_DURASI_TAWARAN.total_seconds()),
        "nama_menu": row["nama_menu"],
        "kategori": row["kategori"],
        "jumlah": row["jumlah"],
        "berat_total_gram": (
            row["berat_gram"] * row["jumlah"] if row["berat_gram"] else None
        ),
        "nama_merchant": row["nama_merchant"],
        "alamat_merchant": row["alamat_merchant"],
        "alamat_antar": row["alamat_antar"],
        "pendapatan": ongkir_service.pendapatan_driver(row["ongkir"]),
        "jarak_meter": row["jarak_meter"],
        "durasi_detik": row["durasi_detik"],
        "legs": json.loads(row["rute"]),
        "titik": {
            "driver": {"lat": row["lat_driver"], "lng": row["lng_driver"]},
            "merchant": {"lat": row["lat_merchant"], "lng": row["lng_merchant"]},
            "customer": {"lat": row["lat_antar"], "lng": row["lng_antar"]},
        },
    }


def lewati_tawaran(driver_id: int, tawaran_id: int, conn=None) -> None:
    """Driver melewati tawaran; order dibagikan ke driver berikutnya."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            cursor = conn.execute(
                "UPDATE tawaran SET status = 'dilewati' "
                "WHERE id = ? AND driver_id = ? AND status = 'aktif'",
                (tawaran_id, driver_id),
            )
        if cursor.rowcount == 0:
            raise ValueError("Tawaran sudah tidak berlaku.")
    finally:
        if own_conn:
            conn.close()


def tandai_diterima(conn: sqlite3.Connection, driver_id: int, tawaran_id: int) -> int:
    """Tandai tawaran diterima dan kembalikan order_id-nya.

    Tidak commit: order_service memanggilnya di transaction() yang sama dengan
    perubahan status order ke 'ditugaskan'.
    """
    row = conn.execute(
        "SELECT order_id FROM tawaran "
        "WHERE id = ? AND driver_id = ? AND status = 'aktif' AND waktu > ?",
        (tawaran_id, driver_id, _teks(datetime.now() - _DURASI_TAWARAN)),
    ).fetchone()
    if row is None:
        raise ValueError("Tawaran sudah tidak berlaku.")
    conn.execute("UPDATE tawaran SET status = 'diterima' WHERE id = ?", (tawaran_id,))
    return row[0]


def get_rute_tugas(driver_id: int, conn=None) -> dict | None:
    """Rute order yang sedang dibawa driver untuk ui_peta.peta_driver(), atau None."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        row = conn.execute(
            """SELECT o.status, o.alamat_antar, o.lat_antar, o.lng_antar, t.rute,
                      m.nama AS nama_merchant, m.alamat AS alamat_merchant,
                      lm.lat AS lat_merchant, lm.lng AS lng_merchant,
                      c.nama AS nama_customer
               FROM orders o
               JOIN tawaran t ON t.order_id = o.id AND t.driver_id = o.driver_id
                             AND t.status = 'diterima'
               JOIN listings l ON l.id = o.listing_id
               JOIN food_items fi ON fi.id = l.food_item_id
               JOIN users m ON m.id = fi.merchant_id
               JOIN lokasi_user lm ON lm.user_id = m.id
               JOIN users c ON c.id = o.customer_id
               WHERE o.driver_id = ? AND o.status IN ('ditugaskan', 'diantar')""",
            (driver_id,),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        return None

    # shortcut: rute dihitung dari posisi driver saat ditawari, tidak diperbarui
    # selama perjalanan; hitung ulang dengan lokasi_service jika driver sering memutar.
    legs = json.loads(row["rute"])
    ke_merchant = row["status"] == "ditugaskan"
    return {
        "status": "ke_merchant" if ke_merchant else "ke_customer",
        "legs": legs if ke_merchant else legs[1:],
        "titik": {
            "merchant": {"lat": row["lat_merchant"], "lng": row["lng_merchant"]},
            "customer": {"lat": row["lat_antar"], "lng": row["lng_antar"]},
        },
        "tujuan": (
            {"nama": row["nama_merchant"], "alamat": row["alamat_merchant"]}
            if ke_merchant
            else {"nama": row["nama_customer"], "alamat": row["alamat_antar"]}
        ),
    }


def _bagikan_tawaran(conn: sqlite3.Connection) -> None:
    """Batalkan order tanpa driver, beri sanksi driver telat, hentikan tawaran basi,
    lalu tawarkan tiap order yang menunggu ke driver terbaik.

    Pasangan order-driver dipilih di dalam transaksi, tetapi rute dihitung di luar
    transaksi supaya panggilan Google tidak menahan kunci tulis database. Rute yang
    gagal hanya melewati order itu; order lain tetap dibagikan. Driver yang rutenya
    lebih dari 20 km dicatat 'terlalu_jauh' dan tidak ditawari order itu lagi.
    """
    sekarang = datetime.now()
    with conn:
        _batalkan_tanpa_driver(conn, sekarang)
        _hukum_driver_telat(conn, sekarang)
        conn.execute(
            f"""UPDATE tawaran SET status = 'kedaluwarsa'
                WHERE status = 'aktif'
                  AND (waktu <= ? OR order_id NOT IN ({_ORDER_MENUNGGU}))""",
            (_teks(sekarang - _DURASI_TAWARAN), _teks(sekarang)),
        )
        # Order customer berpoin tertinggi lebih dulu; jika sama, yang lebih dulu
        # dikonfirmasi. Order tanpa lokasi toko dilewati karena rutenya tidak bisa
        # dihitung.
        orders = conn.execute(
            f"""SELECT o.id, o.lat_antar, o.lng_antar,
                       lm.lat AS lat_merchant, lm.lng AS lng_merchant
                FROM orders o
                JOIN listings l ON l.id = o.listing_id
                JOIN food_items fi ON fi.id = l.food_item_id
                JOIN lokasi_user lm ON lm.user_id = fi.merchant_id
                WHERE o.id IN ({_ORDER_MENUNGGU})
                  AND o.id NOT IN (SELECT order_id FROM tawaran WHERE status = 'aktif')
                ORDER BY {_poin_sql("o.customer_id")} DESC, o.waktu_konfirmasi, o.id""",
            (_teks(sekarang),),
        ).fetchall()
        rencana, dipilih = [], []
        for order in orders:
            driver = _driver_terbaik(conn, order["id"], sekarang, dipilih)
            if driver is not None:
                rencana.append((order, driver))
                dipilih.append(driver["id"])

    for order, driver in rencana:
        kunci = (order["id"], driver["id"])
        if time.monotonic() < _gagal.get(kunci, 0):
            continue
        try:
            rute = lokasi_service.hitung_rute(
                [
                    (driver["lat"], driver["lng"]),
                    (order["lat_merchant"], order["lng_merchant"]),
                    (order["lat_antar"], order["lng_antar"]),
                ]
            )
        except (RuntimeError, ValueError, requests.RequestException) as error:
            _gagal[kunci] = time.monotonic() + _JEDA_GAGAL_DETIK
            _log.warning("Rute order %s untuk driver %s gagal: %s", *kunci, error)
            continue
        jauh = rute["jarak_meter"] > _BATAS_JARAK_METER
        # Keadaan bisa berubah selama rute dihitung, jadi syaratnya dicek ulang di sini.
        with conn:
            try:
                conn.execute(
                    f"""INSERT INTO tawaran (order_id, driver_id, status, waktu,
                                             jarak_meter, durasi_detik, rute)
                        SELECT ?, ?, ?, ?, ?, ?, ?
                        WHERE ? IN ({_ORDER_MENUNGGU})
                          AND ? NOT IN (SELECT driver_id FROM orders
                                        WHERE status IN ('ditugaskan', 'diantar'))""",
                    (
                        *kunci,
                        "terlalu_jauh" if jauh else "aktif",
                        _teks(datetime.now()),
                        rute["jarak_meter"],
                        rute["durasi_detik"],
                        json.dumps(rute["legs"]),
                        order["id"],
                        _teks(datetime.now()),
                        driver["id"],
                    ),
                )
            except sqlite3.IntegrityError:
                pass  # halaman driver lain baru saja menawarkan order atau driver ini


def _batalkan_tanpa_driver(conn: sqlite3.Connection, sekarang: datetime) -> None:
    """Order antar yang 5 menit sejak dikonfirmasi belum mendapat driver menjadi
    'kedaluwarsa' (pesan untuk customer: sedang tidak ada driver), stok kembali ke
    listing, tanpa sanksi.

    Satu-satunya perubahan status pesanan di luar order_service: ini hasil pembagian
    tawaran, bukan aksi pengguna. Tawaran aktifnya berakhir di _bagikan_tawaran.
    """
    tanpa_driver = conn.execute(
        f"""SELECT id FROM orders WHERE id IN ({_ORDER_MENUNGGU})
            AND waktu_konfirmasi <= ?""",
        (_teks(sekarang), _teks(sekarang - _BATAS_TANPA_DRIVER)),
    ).fetchall()
    for (order_id,) in tanpa_driver:
        conn.execute(
            "UPDATE orders SET status = 'kedaluwarsa' WHERE id = ?", (order_id,)
        )
        conn.execute(
            """UPDATE listings
               SET stok = stok + (SELECT jumlah FROM orders WHERE id = ?),
                   status = 'aktif'
               WHERE id = (SELECT listing_id FROM orders WHERE id = ?)""",
            (order_id, order_id),
        )


def _hukum_driver_telat(conn: sqlite3.Connection, sekarang: datetime) -> None:
    """Sanksi sekali per order untuk driver yang belum diverifikasi merchant (status
    'diantar') setelah 3 menit per km rute ke merchant, minimal 10 menit, sejak
    menerima order. Pengantaran tetap berlanjut.
    """
    orders = conn.execute(
        """SELECT o.id, o.driver_id, o.waktu_ditugaskan, o.waktu_diantar, t.rute
           FROM orders o
           JOIN tawaran t ON t.order_id = o.id AND t.driver_id = o.driver_id
                         AND t.status = 'diterima'
           WHERE o.status IN ('ditugaskan', 'diantar')
             AND o.waktu_ditugaskan IS NOT NULL
             AND NOT EXISTS (SELECT 1 FROM riwayat_poin r
                             WHERE r.order_id = o.id AND r.alasan = 'driver_telat')"""
    ).fetchall()
    for order in orders:
        legs = json.loads(order["rute"])
        jarak = legs[0]["jarak_meter"] if legs else 0
        batas = max(
            _MIN_KE_MERCHANT,
            timedelta(seconds=jarak * _DETIK_PER_KM_KE_MERCHANT / 1000),
        )
        tiba = (
            datetime.fromisoformat(order["waktu_diantar"])
            if order["waktu_diantar"]
            else sekarang
        )
        if tiba - datetime.fromisoformat(order["waktu_ditugaskan"]) > batas:
            catat_poin(conn, order["driver_id"], "driver_telat", order["id"])


def _driver_terbaik(
    conn: sqlite3.Connection, order_id: int, sekarang: datetime, kecuali: list[int]
) -> sqlite3.Row | None:
    """Driver diterima dan online yang bebas dan belum pernah ditawari order ini.

    Poin tertinggi didahulukan; jika sama, yang paling lama tidak mendapat order.
    `kecuali`: driver yang sudah dipilih untuk order lain di putaran yang sama.
    """
    return conn.execute(
        f"""SELECT u.id, ld.lat, ld.lng
            FROM users u JOIN lokasi_user ld ON ld.user_id = u.id
            WHERE u.role = 'driver' AND ld.waktu >= ?
              -- sama dengan pendaftaran_service.status_akun: pengajuan terakhir
              AND (SELECT p.status FROM pendaftaran p WHERE p.user_id = u.id
                   ORDER BY p.id DESC LIMIT 1) = 'diterima'
              AND u.id NOT IN (SELECT driver_id FROM orders
                               WHERE status IN ('ditugaskan', 'diantar'))
              AND u.id NOT IN (SELECT driver_id FROM tawaran
                               WHERE status = 'aktif' OR order_id = ?)
              AND u.id NOT IN (SELECT value FROM json_each(?))
            ORDER BY {_poin_sql("u.id")} DESC,
                     (SELECT MAX(waktu_ditugaskan) FROM orders WHERE driver_id = u.id),
                     u.id
            LIMIT 1""",
        (_teks(sekarang - _BATAS_ONLINE), order_id, json.dumps(kecuali)),
    ).fetchone()


def _poin_sql(kolom_user: str) -> str:
    """Ekspresi SQL poin user. kolom_user selalu nama kolom dari modul ini."""
    return (
        f"({_POIN_AWAL} + COALESCE((SELECT SUM(r.perubahan) FROM riwayat_poin r "
        f"WHERE r.user_id = {kolom_user}), 0))"
    )


def _poin(conn: sqlite3.Connection, user_id: int) -> int:
    return conn.execute(f"SELECT {_poin_sql('?')}", (user_id,)).fetchone()[0]


def _teks(waktu: datetime) -> str:
    return waktu.isoformat(timespec="seconds")  # format sama dengan db_utils.now_text()
