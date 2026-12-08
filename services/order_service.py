"""Reservasi, pickup code, dan alur pesanan antar (Peran 3).

Pesanan ambil:  pending -> dikonfirmasi -> selesai.
Pesanan antar:  pending -> dikonfirmasi -> ditugaskan -> diantar -> selesai
                (atau gagal_terkirim di titik antar yang salah).
Driver batal dari ditugaskan: menunggu_customer, lalu customer melanjutkan
(dikonfirmasi) atau batal. Order bisa juga dibatalkan atau kedaluwarsa.

Stok dikurangi saat memesan dan dikembalikan jika order batal atau kedaluwarsa,
kecuali batal saat diantar (makanan sudah dibawa driver). Semua perubahan status
ada di file ini; satu-satunya pengecualian adalah batal otomatis order tanpa driver
atau tanpa jawaban customer di poin_service. Poin dicatat dengan catat_poin() di
transaksi yang sama dengan perubahan statusnya.
"""

import logging
import secrets
import sqlite3
import threading
from collections.abc import Callable

from services import lokasi_service, ongkir_service, pendaftaran_service, poin_service
from services.db_utils import expire_outdated, now_text, transaction

_log = logging.getLogger(__name__)

# Tanpa 0/O dan 1/I supaya kode mudah dibaca.
CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

SELECT = """
    SELECT o.*, l.harga_khusus, l.batas_waktu_pengambilan, fi.nama_menu,
           c.nama AS nama_customer, m.nama AS nama_merchant,
           m.alamat AS alamat_merchant, d.nama AS nama_driver
    FROM orders o
    JOIN listings l ON l.id = o.listing_id
    JOIN food_items fi ON fi.id = l.food_item_id
    JOIN users c ON c.id = o.customer_id
    JOIN users m ON m.id = fi.merchant_id
    LEFT JOIN users d ON d.id = o.driver_id
"""

# Dipakai untuk memastikan order berada di listing milik merchant.
OWNED_BY_MERCHANT = """
    listing_id IN (SELECT l.id FROM listings l
                   JOIN food_items fi ON fi.id = l.food_item_id
                   WHERE fi.merchant_id = ?)
"""

# Fungsi pengirim push untuk kejadian di order_service (driver_batal, pesanan_masuk,
# driver_tiba, kode_terverifikasi, pesanan_selesai, antar_selesai). Didaftarkan
# backend bersama poin_service.atur_pengirim_push().
_pengirim: Callable[[list[dict]], None] | None = None

# Sama dengan _radiusSampaiMeter di aplikasi (navigasi_tugas.dart): kode pesanan
# muncul di HP driver pada jarak yang sama dengan saat merchant dikabari.
_RADIUS_TIBA_METER = 20

# Order yang kedatangan driver-nya sudah dikabarkan ke merchant.
# shortcut: di memori proses, jadi setelah backend restart merchant bisa dikabari
# sekali lagi untuk order yang sama; pindahkan ke kolom orders jika mengganggu.
_tiba_dikabarkan: set[int] = set()
_kunci_tiba = threading.Lock()  # endpoint sync berjalan di banyak thread


def atur_pengirim_push(fungsi: Callable[[list[dict]], None] | None) -> None:
    global _pengirim
    _pengirim = fungsi


def _kirim_push(kejadian: list[dict]) -> None:
    """Kirim push setelah commit. Error dicatat, tidak menggagalkan aksi."""
    if _pengirim is None or not kejadian:
        return
    try:
        _pengirim(kejadian)
    except Exception:  # noqa: BLE001
        _log.exception("Notifikasi push gagal dikirim")


def _rupiah(n: int) -> str:
    return f"Rp{n:,}".replace(",", ".")


def _bagikan_tawaran() -> None:
    """Putaran pembagian tawaran setelah commit; gagal tidak membatalkan aksi."""
    try:
        poin_service.bagikan_tawaran()
    except Exception:  # noqa: BLE001
        _log.exception("Pembagian tawaran gagal")


def generate_pickup_code() -> str:
    return "".join(secrets.choice(CODE_ALPHABET) for _ in range(6))


def _kode_baru(conn: sqlite3.Connection) -> str:
    code = generate_pickup_code()
    while conn.execute(
        "SELECT 1 FROM orders WHERE pickup_code = ?", (code,)
    ).fetchone():
        code = generate_pickup_code()
    return code


def _kembalikan_stok(conn: sqlite3.Connection, order_id: int) -> None:
    conn.execute(
        """UPDATE listings
           SET stok = stok + (SELECT jumlah FROM orders WHERE id = ?),
               status = 'aktif'
           WHERE id = (SELECT listing_id FROM orders WHERE id = ?)
             AND batas_waktu_pengambilan > ?""",
        (order_id, order_id, now_text()),
    )


def _wajib_role(conn: sqlite3.Connection, user_id: int, role: str) -> None:
    row = conn.execute("SELECT role FROM users WHERE id = ?", (user_id,)).fetchone()
    if row is None or row["role"] != role:
        raise ValueError(f"Hanya {role} yang bisa melakukan ini.")


def create_order(
    customer_id: int,
    listing_id: int,
    jumlah: int,
    metode: str = "ambil",
    alamat_antar: str | None = None,
    lat: float | None = None,
    lng: float | None = None,
) -> int:
    """Buat order pending dan kurangi stok dalam satu transaksi.

    Untuk metode "antar", ongkir dihitung dari jarak jalan toko ke lat/lng. Jika
    Google gagal, pesanan antar ditolak dengan OngkirGagal (ambil tetap bisa).
    """
    if jumlah < 1:
        raise ValueError("Jumlah minimal 1.")
    if metode not in ("ambil", "antar"):
        raise ValueError("Metode harus ambil atau antar.")

    ongkir = 0
    if metode == "antar":
        alamat_antar = (alamat_antar or "").strip()
        if not alamat_antar:
            raise ValueError("Alamat antar wajib diisi.")
        if lat is None or lng is None:
            raise ValueError("Lokasi antar wajib diisi.")
        if not (-90 <= lat <= 90 and -180 <= lng <= 180):
            raise ValueError("Lokasi antar tidak valid.")
        # Google dipanggil di luar transaksi supaya database tidak terkunci.
        perkiraan = ongkir_service.perkiraan_ongkir(listing_id, lat, lng)
        ongkir = perkiraan["ongkir"]
    else:
        alamat_antar = lat = lng = None

    expire_outdated()
    now = now_text()

    with transaction() as conn:
        _wajib_role(conn, customer_id, "customer")

        # Cek dan kurangi stok sekaligus, jadi dua customer tidak bisa oversell.
        cursor = conn.execute(
            f"""UPDATE listings
                SET stok = stok - ?,
                    status = CASE WHEN stok - ? = 0 THEN 'habis' ELSE 'aktif' END
                WHERE id = ? AND status = 'aktif' AND stok >= ?
                  AND batas_waktu_pengambilan > ?
                  AND food_item_id IN (
                      SELECT fi.id FROM food_items fi
                      WHERE fi.aktif = 1
                        AND {pendaftaran_service.status_terakhir_sql("fi.merchant_id")}
                            = 'diterima')""",
            (jumlah, jumlah, listing_id, jumlah, now),
        )
        if cursor.rowcount == 0:
            raise ValueError("Stok tidak cukup atau listing sudah tidak tersedia.")

        if metode == "antar":
            # UPDATE di atas sudah memegang kunci tulis, jadi toko tidak bisa pindah
            # sampai pesanan ini tersimpan; tinggal pastikan belum pindah sejak
            # ongkir dihitung.
            toko = conn.execute(
                """SELECT lm.lat, lm.lng FROM listings l
                   JOIN food_items fi ON fi.id = l.food_item_id
                   JOIN lokasi_user lm ON lm.user_id = fi.merchant_id
                   WHERE l.id = ?""",
                (listing_id,),
            ).fetchone()
            if toko is None or tuple(toko) != perkiraan["toko"]:
                raise ValueError("Lokasi toko baru saja berubah, cek ongkir lagi.")

        cursor = conn.execute(
            """INSERT INTO orders (listing_id, customer_id, jumlah, waktu_pesan,
                   metode, alamat_antar, lat_antar, lng_antar, ongkir)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (
                listing_id,
                customer_id,
                jumlah,
                now,
                metode,
                alamat_antar,
                lat,
                lng,
                ongkir,
            ),
        )
        order_id = cursor.lastrowid
        menu = conn.execute(
            """SELECT fi.merchant_id, fi.nama_menu FROM listings l
               JOIN food_items fi ON fi.id = l.food_item_id WHERE l.id = ?""",
            (listing_id,),
        ).fetchone()
    cara = "diantar" if metode == "antar" else "ambil sendiri"
    _kirim_push(
        [
            {
                "user_id": menu["merchant_id"],
                "jenis": "pesanan_masuk",
                "order_id": order_id,
                "judul": "Pesanan masuk",
                "isi": f"Pesanan #{order_id}: {jumlah} porsi {menu['nama_menu']}, "
                f"{cara}. Konfirmasi atau tolak di aplikasi.",
            }
        ]
    )
    return order_id


def confirm_order(merchant_id: int, order_id: int) -> str:
    """Merchant menerima order. Pickup code dibuat di sini."""
    expire_outdated()
    with transaction() as conn:
        cursor = conn.execute(
            f"""UPDATE orders SET status = 'dikonfirmasi', waktu_konfirmasi = ?
                WHERE id = ? AND status = 'pending' AND {OWNED_BY_MERCHANT}""",
            (now_text(), order_id, merchant_id),
        )
        if cursor.rowcount == 0:
            raise ValueError("Order tidak bisa dikonfirmasi.")
        code = _kode_baru(conn)
        conn.execute("UPDATE orders SET pickup_code = ? WHERE id = ?", (code, order_id))
        metode = conn.execute(
            "SELECT metode FROM orders WHERE id = ?", (order_id,)
        ).fetchone()["metode"]
    if metode == "antar":  # sesudah commit, karena rute dihitung ke Google
        _bagikan_tawaran()
    return code


def terima_tawaran(driver_id: int, tawaran_id: int) -> int:
    """Driver menerima tawaran: order menjadi ditugaskan. Kembalikan order_id."""
    expire_outdated()
    with transaction() as conn:
        _wajib_role(conn, driver_id, "driver")
        if conn.execute(
            "SELECT 1 FROM orders WHERE driver_id = ? "
            "AND status IN ('ditugaskan', 'diantar')",
            (driver_id,),
        ).fetchone():
            raise ValueError("Selesaikan tugas yang sedang berjalan dulu.")
        order_id = poin_service.tandai_diterima(conn, driver_id, tawaran_id)
        cursor = conn.execute(
            """UPDATE orders
               SET status = 'ditugaskan', driver_id = ?, waktu_ditugaskan = ?
               WHERE id = ? AND status = 'dikonfirmasi' AND driver_id IS NULL
                 AND metode = 'antar'""",
            (driver_id, now_text(), order_id),
        )
        if cursor.rowcount == 0:  # transaksi dibatalkan, tawaran tetap aktif
            raise ValueError("Pesanan sudah tidak tersedia.")
        return order_id


def verify_pickup(merchant_id: int, pickup_code: str) -> sqlite3.Row:
    """Merchant memverifikasi kode.

    Ambil: dikonfirmasi -> selesai. Antar: ditugaskan -> diantar (driver menunjukkan
    kode saat mengambil makanan). Kode hanya bisa dipakai sekali; kode pesanan antar
    yang belum punya driver ditolak.
    """
    expire_outdated()
    code = pickup_code.strip().upper()
    with transaction() as conn:
        row = conn.execute(
            f"""SELECT id, status, metode FROM orders
                WHERE pickup_code = ? AND status IN ('dikonfirmasi', 'ditugaskan')
                  AND {OWNED_BY_MERCHANT}""",
            (code, merchant_id),
        ).fetchone()
        if row is None:
            raise ValueError("Kode tidak valid, kedaluwarsa, atau sudah dipakai.")
        if row["metode"] == "antar" and row["status"] == "dikonfirmasi":
            raise ValueError("Pesanan antar ini belum diambil driver mana pun.")

        if row["metode"] == "ambil":
            cursor = conn.execute(
                """UPDATE orders
                   SET status = 'selesai', sudah_diverifikasi = 1, waktu_selesai = ?
                   WHERE id = ? AND status = 'dikonfirmasi'""",
                (now_text(), row["id"]),
            )
        else:
            cursor = conn.execute(
                """UPDATE orders
                   SET status = 'diantar', sudah_diverifikasi = 1, waktu_diantar = ?
                   WHERE id = ? AND status = 'ditugaskan'""",
                (now_text(), row["id"]),
            )
        if cursor.rowcount == 0:
            raise ValueError("Kode tidak valid, kedaluwarsa, atau sudah dipakai.")
        hasil = conn.execute(SELECT + " WHERE o.id = ?", (row["id"],)).fetchone()
    if hasil["metode"] == "antar":
        _kirim_push(
            [
                {
                    "user_id": hasil["driver_id"],
                    "jenis": "kode_terverifikasi",
                    "order_id": hasil["id"],
                    "judul": "Pesanan terkonfirmasi",
                    "isi": f"Merchant sudah memverifikasi kode pesanan #{hasil['id']}. "
                    f"Antar ke {hasil['alamat_antar']}.",
                }
            ]
        )
    return hasil


def selesaikan_antar(driver_id: int, order_id: int, lat: float, lng: float) -> str:
    """Driver menandai terkirim. Di titik antar -> selesai, di luar 100 m ->
    gagal_terkirim. Kembalikan status akhirnya."""
    if not (-90 <= lat <= 90 and -180 <= lng <= 180):
        raise ValueError("Lokasi tidak valid.")
    expire_outdated()
    with transaction() as conn:
        order = conn.execute(
            """SELECT o.customer_id, o.jumlah, o.ongkir, fi.nama_menu, fi.merchant_id
               FROM orders o JOIN listings l ON l.id = o.listing_id
               JOIN food_items fi ON fi.id = l.food_item_id
               WHERE o.id = ? AND o.driver_id = ? AND o.status = 'diantar'""",
            (order_id, driver_id),
        ).fetchone()
        if order is None:
            raise ValueError("Pesanan ini tidak sedang Anda antar.")

        berhasil = lokasi_service.di_titik_antar(order_id, lat, lng, conn)
        status = "selesai" if berhasil else "gagal_terkirim"
        cursor = conn.execute(
            "UPDATE orders SET status = ?, waktu_selesai = ? "
            "WHERE id = ? AND driver_id = ? AND status = 'diantar'",
            (status, now_text(), order_id, driver_id),
        )
        if cursor.rowcount == 0:
            raise ValueError("Pesanan ini tidak sedang Anda antar.")
        if berhasil:
            poin_service.catat_poin(conn, driver_id, "antar_selesai", order_id)
            poin_service.catat_poin(
                conn, order["customer_id"], "pesanan_selesai", order_id
            )
        else:
            poin_service.catat_poin(conn, driver_id, "antar_gagal_terkirim", order_id)
    if status == "selesai":
        pendapatan = ongkir_service.pendapatan_driver(order["ongkir"])
        _kirim_push(
            [
                {
                    "user_id": order["merchant_id"],
                    "jenis": "pesanan_selesai",
                    "order_id": order_id,
                    "judul": "Pesanan selesai",
                    "isi": f"Pesanan #{order_id} ({order['jumlah']} porsi "
                    f"{order['nama_menu']}) sudah diterima customer.",
                },
                {
                    "user_id": driver_id,
                    "jenis": "antar_selesai",
                    "order_id": order_id,
                    "judul": "Pesanan selesai",
                    "isi": f"Pengantaran pesanan #{order_id} selesai. "
                    f"Pendapatan {_rupiah(pendapatan)}.",
                },
            ]
        )
    return status


def lapor_tiba(driver_id: int, lat: float, lng: float) -> None:
    """Driver sampai di merchant (dalam 20 m dari titik toko): kabari merchant,
    sekali per pesanan. ValueError jika driver tidak sedang menuju merchant atau
    masih lebih dari 20 m dari titik toko.
    """
    with transaction() as conn:
        order = conn.execute(
            """SELECT o.id, o.jumlah, fi.nama_menu, fi.merchant_id,
                      d.nama AS nama_driver, lm.lat, lm.lng
               FROM orders o JOIN listings l ON l.id = o.listing_id
               JOIN food_items fi ON fi.id = l.food_item_id
               JOIN users d ON d.id = o.driver_id
               JOIN lokasi_user lm ON lm.user_id = fi.merchant_id
               WHERE o.driver_id = ? AND o.status = 'ditugaskan'""",
            (driver_id,),
        ).fetchone()
    if order is None:
        raise ValueError("Anda tidak sedang menuju merchant.")
    jarak = lokasi_service.jarak_garis_lurus((lat, lng), (order["lat"], order["lng"]))
    if jarak > _RADIUS_TIBA_METER:
        raise ValueError("Anda belum sampai di merchant.")
    with _kunci_tiba:
        if order["id"] in _tiba_dikabarkan:
            return
        _tiba_dikabarkan.add(order["id"])
    _kirim_push(
        [
            {
                "user_id": order["merchant_id"],
                "jenis": "driver_tiba",
                "order_id": order["id"],
                "judul": "Driver telah tiba",
                "isi": f"{order['nama_driver']} sudah di toko untuk pesanan "
                f"#{order['id']} ({order['jumlah']} porsi {order['nama_menu']}). "
                "Minta kodenya lalu verifikasi.",
            }
        ]
    )


def cancel_order(customer_id: int, order_id: int) -> None:
    """Customer membatalkan order miliknya.

    Tanpa sanksi di pending, dikonfirmasi, dan menunggu_customer. Saat ditugaskan
    atau diantar ada sanksi lewat catat_poin (jeda 5 menit diterapkan di sana).
    Stok kembali, kecuali saat diantar.
    """
    expire_outdated()
    with transaction() as conn:
        order = conn.execute(
            "SELECT status FROM orders WHERE id = ? AND customer_id = ?",
            (order_id, customer_id),
        ).fetchone()
        if order is None or order["status"] not in (
            "pending",
            "dikonfirmasi",
            "menunggu_customer",
            "ditugaskan",
            "diantar",
        ):
            raise ValueError("Order tidak bisa dibatalkan.")
        status = order["status"]
        cursor = conn.execute(
            "UPDATE orders SET status = 'dibatalkan' WHERE id = ? AND status = ?",
            (order_id, status),
        )
        if cursor.rowcount == 0:  # berubah di tengah jalan (misalnya kedaluwarsa)
            raise ValueError("Order tidak bisa dibatalkan.")
        if status == "ditugaskan":
            poin_service.catat_poin(
                conn, customer_id, "customer_batal_ditugaskan", order_id
            )
        elif status == "diantar":
            poin_service.catat_poin(
                conn, customer_id, "customer_batal_diantar", order_id
            )
        if status != "diantar":
            _kembalikan_stok(conn, order_id)


def reject_order(merchant_id: int, order_id: int) -> None:
    """Merchant menolak order di listing miliknya. Hanya sebelum driver ditugaskan:
    di menunggu_customer pilihannya ada di tangan customer."""
    expire_outdated()
    with transaction() as conn:
        cursor = conn.execute(
            f"""UPDATE orders SET status = 'dibatalkan'
                WHERE id = ? AND status IN ('pending', 'dikonfirmasi')
                  AND {OWNED_BY_MERCHANT}""",
            (order_id, merchant_id),
        )
        if cursor.rowcount == 0:
            raise ValueError("Order tidak bisa ditolak.")
        _kembalikan_stok(conn, order_id)


def batalkan_tugas(driver_id: int, order_id: int) -> None:
    """Driver membatalkan tugasnya.

    Dari ditugaskan: driver -10, order menunggu_customer dengan pickup code baru dan
    customer diberi pilihan lewat push. Dari diantar: order dibatalkan tanpa pilihan
    dan tanpa stok kembali, driver -15.
    """
    expire_outdated()
    kejadian = []
    with transaction() as conn:
        order = conn.execute(
            "SELECT status, customer_id FROM orders "
            "WHERE id = ? AND driver_id = ? AND status IN ('ditugaskan', 'diantar')",
            (order_id, driver_id),
        ).fetchone()
        if order is None:
            raise ValueError("Pesanan ini tidak sedang Anda kerjakan.")

        if order["status"] == "ditugaskan":
            cursor = conn.execute(
                """UPDATE orders
                   SET status = 'menunggu_customer', driver_id = NULL,
                       waktu_ditugaskan = NULL, waktu_konfirmasi = ?,
                       pickup_code = ?
                   WHERE id = ? AND driver_id = ? AND status = 'ditugaskan'""",
                (now_text(), _kode_baru(conn), order_id, driver_id),
            )
            if cursor.rowcount == 0:
                raise ValueError("Pesanan ini tidak sedang Anda kerjakan.")
            poin_service.catat_poin(
                conn, driver_id, "driver_batal_ditugaskan", order_id
            )
            kejadian.append(
                {
                    "user_id": order["customer_id"],
                    "jenis": "driver_batal",
                    "order_id": order_id,
                    "judul": "Driver membatalkan pesanan",
                    "isi": "Lanjutkan mencari driver lain? Tanpa jawaban dalam 5 "
                    "menit, pesanan dibatalkan.",
                }
            )
        else:
            cursor = conn.execute(
                "UPDATE orders SET status = 'dibatalkan' "
                "WHERE id = ? AND driver_id = ? AND status = 'diantar'",
                (order_id, driver_id),
            )
            if cursor.rowcount == 0:
                raise ValueError("Pesanan ini tidak sedang Anda kerjakan.")
            poin_service.catat_poin(conn, driver_id, "driver_batal_diantar", order_id)
    # Pesanan dijeda sampai customer memilih: bagikan_tawaran() sengaja tidak dipanggil.
    _kirim_push(kejadian)


def lanjutkan_pencarian(customer_id: int, order_id: int) -> None:
    """Customer memilih mencari driver lain setelah driver batal: 5 menit baru."""
    expire_outdated()
    with transaction() as conn:
        cursor = conn.execute(
            """UPDATE orders SET status = 'dikonfirmasi', waktu_konfirmasi = ?
               WHERE id = ? AND customer_id = ? AND status = 'menunggu_customer'""",
            (now_text(), order_id, customer_id),
        )
        # Penjadwal bisa lebih dulu membatalkannya karena 5 menit tidak dijawab.
        if cursor.rowcount == 0:
            raise ValueError("Pesanan ini tidak bisa dilanjutkan.")
    _bagikan_tawaran()


def get_tugas_aktif(driver_id: int) -> sqlite3.Row | None:
    """Satu pesanan ditugaskan/diantar milik driver ini, atau None."""
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + " WHERE o.driver_id = ? AND o.status IN ('ditugaskan', 'diantar')"
            " ORDER BY o.id DESC LIMIT 1",
            (driver_id,),
        ).fetchone()


def get_customer_orders(customer_id: int) -> list[sqlite3.Row]:
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + " WHERE o.customer_id = ? ORDER BY o.id DESC", (customer_id,)
        ).fetchall()


def get_merchant_orders(merchant_id: int) -> list[sqlite3.Row]:
    expire_outdated()
    with transaction() as conn:
        return conn.execute(
            SELECT + " WHERE fi.merchant_id = ? ORDER BY o.id DESC", (merchant_id,)
        ).fetchall()
