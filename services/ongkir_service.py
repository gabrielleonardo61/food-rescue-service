# services/ongkir_service.py
# Ongkir pesanan antar dan bagian driver (Peran 2).
import functools
import logging

import requests

from database.connection import get_connection
from services import lokasi_service

_log = logging.getLogger(__name__)

_TARIF_DASAR = 8000  # untuk _KM_DASAR km pertama
_KM_DASAR = 4
_TARIF_PER_KM = 2500  # setiap km berikutnya, km pecahan dibulatkan ke atas
_BAGIAN_DRIVER_PERSEN = 90  # potongan aplikasi 10%


def hitung_ongkir(jarak_meter: int) -> int:
    """Ongkir dari jarak jalan merchant -> customer."""
    km = -(-jarak_meter // 1000)  # dibulatkan ke atas
    return _TARIF_DASAR + max(0, km - _KM_DASAR) * _TARIF_PER_KM


def pendapatan_driver(ongkir: int) -> int:
    """Bagian driver dari ongkir, dibulatkan ke Rp100 terdekat (setengah ke atas)."""
    return (ongkir * _BAGIAN_DRIVER_PERSEN + 5000) // 10000 * 100


def perkiraan_ongkir(listing_id: int, lat: float, lng: float, conn=None) -> dict:
    """Jarak jalan toko -> lokasi antar dan ongkirnya: {"jarak_meter", "ongkir"}.

    Dipanggil saat customer memilih diantar dan saat order_service membuat pesanan
    antar. ValueError dengan pesan untuk customer jika ongkir tidak bisa dihitung;
    pesanan antar ditolak, ambil sendiri tetap bisa.
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        row = conn.execute(
            """SELECT lm.lat, lm.lng FROM listings l
               JOIN food_items fi ON fi.id = l.food_item_id
               LEFT JOIN lokasi_user lm ON lm.user_id = fi.merchant_id
               WHERE l.id = ?""",
            (listing_id,),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        raise ValueError("Listing tidak ditemukan.")
    if row[0] is None:
        raise ValueError("Toko belum mengatur lokasi, pesanan antar belum tersedia.")

    try:
        jarak_meter = _jarak_jalan((row[0], row[1]), (lat, lng))
    except (RuntimeError, ValueError, requests.RequestException) as error:
        _log.warning("Ongkir listing %s gagal dihitung: %s", listing_id, error)
        raise ValueError(
            "Ongkir belum bisa dihitung, coba lagi beberapa saat lagi."
        ) from error
    return {"jarak_meter": jarak_meter, "ongkir": hitung_ongkir(jarak_meter)}


# Customer melihat ongkir lalu memesan dengan titik yang sama: Google cukup ditanya
# sekali. Error tidak ikut disimpan, jadi panggilan yang gagal dicoba lagi.
# shortcut: disimpan di memori proses tanpa kedaluwarsa; perubahan jalan baru terbaca
# setelah backend restart. Test mengosongkannya lewat tests/conftest.py.
@functools.lru_cache(maxsize=1024)
def _jarak_jalan(toko: tuple[float, float], tujuan: tuple[float, float]) -> int:
    return lokasi_service.hitung_rute([toko, tujuan])["jarak_meter"]
