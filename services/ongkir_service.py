# services/ongkir_service.py
# Ongkir pesanan antar dan bagian driver (Peran 2).
import functools
import logging
import math
import threading
import time
from collections import defaultdict, deque

import requests

from database.connection import get_connection
from services import lokasi_service, pendaftaran_service
from services.db_utils import now_text

_log = logging.getLogger(__name__)

_TARIF_DASAR = 8000  # untuk _KM_DASAR km pertama
_KM_DASAR = 4
_TARIF_PER_KM = 2500  # setiap km berikutnya, km pecahan dibulatkan ke atas
_BAGIAN_DRIVER_PERSEN = 90  # potongan aplikasi 10%
_BATAS_LIHAT_ONGKIR = 10  # ongkir yang berhasil dilihat per customer dalam satu jam
_JENDELA_LIHAT_DETIK = 3600
_COBA_GOOGLE = 3  # percobaan per perhitungan jarak, hanya untuk gangguan sementara
_JEDA_COBA_DETIK = 1
# Percobaan berikutnya hanya jika yang sebelumnya cepat gagal: aplikasi menunggu
# paling lama 15 detik, padahal satu panggilan Google bisa sampai 10 detik.
_BATAS_COBA_DETIK = 2


class OngkirGagal(ValueError):
    """Google gagal menghitung jarak; pesannya untuk customer."""


def hitung_ongkir(jarak_meter: int) -> int:
    """Ongkir dari jarak jalan merchant -> customer."""
    km = -(-jarak_meter // 1000)  # dibulatkan ke atas
    return _TARIF_DASAR + max(0, km - _KM_DASAR) * _TARIF_PER_KM


def pendapatan_driver(ongkir: int) -> int:
    """Bagian driver dari ongkir, dibulatkan ke Rp100 terdekat (setengah ke atas)."""
    return (ongkir * _BAGIAN_DRIVER_PERSEN + 5000) // 10000 * 100


def perkiraan_ongkir(listing_id: int, lat: float, lng: float, conn=None) -> dict:
    """Jarak jalan toko -> lokasi antar dan ongkirnya: {"jarak_meter", "ongkir",
    "toko"}; toko = (lat, lng) yang dipakai menghitung.

    Dipanggil saat customer memilih diantar dan saat order_service membuat pesanan
    antar (order_service memastikan toko belum pindah saat pesanan disimpan).
    ValueError dengan pesan untuk customer jika listing sudah tidak bisa dipesan,
    atau OngkirGagal (turunan ValueError) jika Google gagal walau sudah dicoba ulang;
    pesanan antar ditolak, ambil sendiri tetap bisa.
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        # Syarat sama dengan create_order: listing yang tidak bisa dipesan tidak
        # perlu ditanyakan ke Google.
        row = conn.execute(
            f"""SELECT lm.lat, lm.lng FROM listings l
               JOIN food_items fi ON fi.id = l.food_item_id
               LEFT JOIN lokasi_user lm ON lm.user_id = fi.merchant_id
               WHERE l.id = ? AND l.status = 'aktif' AND l.stok > 0
                 AND l.batas_waktu_pengambilan > ? AND fi.aktif = 1
                 AND {pendaftaran_service.status_terakhir_sql("fi.merchant_id")}
                     = 'diterima'""",
            (listing_id, now_text()),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        raise ValueError("Listing tidak ditemukan atau sudah tidak tersedia.")
    if row[0] is None:
        raise ValueError("Toko belum mengatur lokasi, pesanan antar belum tersedia.")

    toko = (row[0], row[1])
    try:
        jarak_meter = _jarak_jalan(toko, (lat, lng))
    except (RuntimeError, ValueError, requests.RequestException) as error:
        _log.warning("Ongkir listing %s gagal dihitung: %s", listing_id, error)
        raise OngkirGagal("Ongkir belum bisa dihitung.") from error
    return {
        "jarak_meter": jarak_meter,
        "ongkir": hitung_ongkir(jarak_meter),
        "toko": toko,
    }


# Customer melihat ongkir lalu memesan dengan titik yang sama: Google cukup ditanya
# sekali. Error tidak ikut disimpan, jadi panggilan yang gagal dicoba lagi.
# shortcut: disimpan di memori proses tanpa kedaluwarsa; perubahan jalan baru terbaca
# setelah backend restart. Test mengosongkannya lewat tests/conftest.py.
@functools.lru_cache(maxsize=1024)
def _jarak_jalan(toko: tuple[float, float], tujuan: tuple[float, float]) -> int:
    # Gangguan sementara (jaringan, Google 429/5xx) dicoba lagi; error lain (tanpa
    # key, key ditolak, tidak ada jalan) tidak akan sembuh, jadi langsung gagal.
    mulai = time.monotonic()
    ke = 1
    while True:
        try:
            return lokasi_service.hitung_rute([toko, tujuan])["jarak_meter"]
        except (requests.RequestException, lokasi_service.GoogleGagalSementara):
            if ke == _COBA_GOOGLE or time.monotonic() - mulai > _BATAS_COBA_DETIK:
                raise
            ke += 1
            time.sleep(_JEDA_COBA_DETIK)


# Waktu (time.monotonic) permintaan lihat ongkir per customer dalam satu jam terakhir.
# shortcut: di memori proses, jadi hilang saat backend restart dan hanya benar untuk
# satu worker; pindahkan ke database jika backend memakai lebih dari satu worker.
_lihat_ongkir: defaultdict[int, deque[float]] = defaultdict(deque)
_kunci_lihat_ongkir = threading.Lock()  # endpoint sync berjalan di banyak thread


def catat_lihat_ongkir(customer_id: int) -> float:
    """Pakai satu jatah GET /ongkir; ValueError jika customer ini sudah 10 kali
    melihat ongkir dalam satu jam terakhir (setiap titik baru ditanyakan ke Google,
    berbayar). Hasilnya tanda untuk batal_lihat_ongkir.

    Permintaan yang ditolak tidak dihitung. Ongkir yang dihitung ulang saat memesan
    tidak lewat sini, jadi memesan tetap bisa.
    """
    sekarang = time.monotonic()
    with _kunci_lihat_ongkir:
        jejak = _lihat_ongkir[customer_id]
        while jejak and jejak[0] <= sekarang - _JENDELA_LIHAT_DETIK:
            jejak.popleft()
        if len(jejak) >= _BATAS_LIHAT_ONGKIR:
            menit = math.ceil((jejak[0] + _JENDELA_LIHAT_DETIK - sekarang) / 60)
            raise ValueError(
                f"Terlalu sering mengecek ongkir. Bisa cek lagi dalam {menit} menit."
            )
        jejak.append(sekarang)
    return sekarang


def batal_lihat_ongkir(customer_id: int, tanda: float) -> None:
    """Kembalikan jatah dari catat_lihat_ongkir karena ongkirnya gagal dihitung."""
    with _kunci_lihat_ongkir:
        try:
            _lihat_ongkir[customer_id].remove(tanda)
        except ValueError:
            pass  # sudah lewat satu jam dan terhapus
