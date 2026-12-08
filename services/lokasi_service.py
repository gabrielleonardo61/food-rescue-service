# services/lokasi_service.py
# Lokasi merchant/driver dan perhitungan rute lewat Google Routes API (Peran 2).
import math
import os
import sqlite3
from datetime import date, datetime, timedelta

import requests

from database.connection import get_connection

_TOLERANSI_ANTAR_METER = 100  # GPS HP biasanya meleset 10-50 m
_JARAK_PINDAH_TOKO_METER = 1000  # pindah sejauh ini berarti alamat tulisannya berubah
_JEDA_PINDAH_TOKO = timedelta(days=180)  # dihitung per tanggal sejak penetapan terakhir
ROUTES_URL = "https://routes.googleapis.com/directions/v2:computeRoutes"
_FIELD_MASK = (
    "routes.distanceMeters,routes.duration,routes.legs.distanceMeters,"
    "routes.legs.duration,routes.legs.polyline.encodedPolyline"
)
_FIELD_MASK_NAVIGASI = (
    "routes.distanceMeters,routes.duration,routes.legs.steps.distanceMeters,"
    "routes.legs.steps.polyline.encodedPolyline,"
    "routes.legs.steps.navigationInstruction.instructions"
)


class GoogleGagalSementara(ValueError):
    """Google sedang bermasalah (HTTP 429 atau 5xx), jadi boleh dicoba lagi."""


def simpan_lokasi(user_id: int, lat: float, lng: float, conn=None) -> None:
    """Simpan lokasi toko merchant atau posisi terakhir driver."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            conn.execute(
                """INSERT INTO lokasi_user (user_id, lat, lng, waktu) VALUES (?, ?, ?, ?)
                   ON CONFLICT (user_id) DO UPDATE
                   SET lat = excluded.lat, lng = excluded.lng, waktu = excluded.waktu""",
                (user_id, lat, lng, datetime.now().isoformat(timespec="seconds")),
            )
    finally:
        if own_conn:
            conn.close()


def perbarui_posisi(driver_id: int, lat: float, lng: float, conn=None) -> None:
    """Posisi terbaru driver yang sedang online (dikirim aplikasi tiap 30 detik).

    ValueError jika driver sedang offline (posisinya dihapus tombol Offline): online
    hanya lewat tombol Online, supaya batas ganti status tidak bisa dilewati.
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            cursor = conn.execute(
                "UPDATE lokasi_user SET lat = ?, lng = ?, waktu = ? WHERE user_id = ?",
                (lat, lng, datetime.now().isoformat(timespec="seconds"), driver_id),
            )
    finally:
        if own_conn:
            conn.close()
    if cursor.rowcount == 0:
        raise ValueError("Anda sedang offline. Nyalakan Online dulu.")


def get_lokasi(user_id: int, conn=None) -> sqlite3.Row | None:
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        return conn.execute(
            "SELECT lat, lng, waktu FROM lokasi_user WHERE user_id = ?", (user_id,)
        ).fetchone()
    finally:
        if own_conn:
            conn.close()


def _catat_toko(conn, merchant_id: int, lat: float, lng: float, alamat: str) -> None:
    """Alamat, riwayat, dan titik toko dalam satu transaksi (dikomit simpan_lokasi)."""
    conn.execute("UPDATE users SET alamat = ? WHERE id = ?", (alamat, merchant_id))
    conn.execute(
        "INSERT INTO riwayat_lokasi_toko (merchant_id, lat, lng, alamat, waktu) "
        "VALUES (?, ?, ?, ?, ?)",
        (merchant_id, lat, lng, alamat, datetime.now().isoformat(timespec="seconds")),
    )
    simpan_lokasi(merchant_id, lat, lng, conn)


def _bisa_pindah_mulai(conn, merchant_id: int) -> date | None:
    """Tanggal toko boleh pindah lagi, atau None jika sekarang sudah boleh."""
    terakhir = conn.execute(
        "SELECT MAX(waktu) FROM riwayat_lokasi_toko WHERE merchant_id = ?",
        (merchant_id,),
    ).fetchone()[0]
    if terakhir is None:
        return None
    mulai = datetime.fromisoformat(terakhir).date() + _JEDA_PINDAH_TOKO
    return mulai if mulai > date.today() else None


def tetapkan_toko(
    merchant_id: int, lat: float, lng: float, alamat: str, conn=None
) -> None:
    """Titik dan alamat toko saat pendaftaran merchant diterima.

    Dicatat di riwayat sebagai awal hitungan 180 hari; aturan pindah tidak berlaku.
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            _catat_toko(conn, merchant_id, lat, lng, alamat.strip())
    finally:
        if own_conn:
            conn.close()


def bisa_pindah_mulai(merchant_id: int, conn=None) -> str | None:
    """Tanggal (YYYY-MM-DD) toko boleh pindah lagi, atau None jika sudah boleh."""
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        mulai = _bisa_pindah_mulai(conn, merchant_id)
    finally:
        if own_conn:
            conn.close()
    return mulai.isoformat() if mulai else None


def pindah_toko(
    merchant_id: int, lat: float, lng: float, alamat: str, conn=None
) -> None:
    """Pindahkan titik toko merchant sekaligus alamat tulisannya.

    ValueError jika alamat kosong, belum 180 hari sejak titik terakhir ditetapkan
    (saat pendaftaran atau pindah sebelumnya), titik baru kurang dari 1 km dari
    titik sekarang, atau masih ada pesanan antar yang berjalan (ongkir dan rutenya
    dihitung dari titik lama). Merchant yang belum punya titik boleh langsung
    mengaturnya. Setiap pindah dicatat di riwayat_lokasi_toko.
    """
    alamat = (alamat or "").strip()
    if not alamat:
        raise ValueError("Alamat toko wajib diisi.")
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        with conn:
            # Kunci tulis sebelum pengecekan: pesanan antar baru tidak bisa tersimpan
            # di antara pengecekan dan pemindahan (create_order menunggu kunci ini).
            conn.execute("BEGIN IMMEDIATE")
            mulai = _bisa_pindah_mulai(conn, merchant_id)
            if mulai is not None:
                raise ValueError(
                    f"Lokasi toko baru bisa dipindah lagi mulai {mulai.isoformat()}."
                )
            lama = conn.execute(
                "SELECT lat, lng FROM lokasi_user WHERE user_id = ?", (merchant_id,)
            ).fetchone()
            if (
                lama is not None
                and jarak_garis_lurus((lama[0], lama[1]), (lat, lng))
                < _JARAK_PINDAH_TOKO_METER
            ):
                raise ValueError(
                    "Lokasi baru harus minimal 1 km dari lokasi toko sekarang."
                )
            # Pesanan yang listing-nya lewat batas dianggap kedaluwarsa walau
            # expire_outdated() belum berjalan; diantar tidak pernah kedaluwarsa.
            berjalan = conn.execute(
                """SELECT 1 FROM orders o
                   JOIN listings l ON l.id = o.listing_id
                   JOIN food_items fi ON fi.id = l.food_item_id
                   WHERE fi.merchant_id = ? AND o.metode = 'antar'
                     AND (o.status = 'diantar'
                          OR (o.status IN ('pending', 'dikonfirmasi',
                                           'menunggu_customer', 'ditugaskan')
                              AND l.batas_waktu_pengambilan > ?))
                   LIMIT 1""",
                (merchant_id, datetime.now().isoformat(timespec="seconds")),
            ).fetchone()
            if berjalan:
                raise ValueError("Selesaikan dulu pesanan antar yang sedang berjalan.")
            _catat_toko(conn, merchant_id, lat, lng, alamat)
    finally:
        if own_conn:
            conn.close()


def di_titik_antar(order_id: int, lat: float, lng: float, conn=None) -> bool:
    """Apakah posisi driver (lat, lng) dalam toleransi titik antar pesanan ini.

    Dipanggil order_service saat driver menandai terkirim: di luar toleransi
    berarti 'gagal_terkirim' dan ongkir tidak masuk ke driver.
    """
    own_conn = conn is None
    conn = conn or get_connection()
    try:
        row = conn.execute(
            "SELECT lat_antar, lng_antar FROM orders WHERE id = ? AND metode = 'antar'",
            (order_id,),
        ).fetchone()
    finally:
        if own_conn:
            conn.close()
    if row is None:
        raise ValueError("Pesanan antar tidak ditemukan.")
    return jarak_garis_lurus((lat, lng), (row[0], row[1])) <= _TOLERANSI_ANTAR_METER


def jarak_garis_lurus(a: tuple[float, float], b: tuple[float, float]) -> float:
    """Jarak garis lurus dua titik (lat, lng) di permukaan bumi (haversine)."""
    lat1, lng1, lat2, lng2 = map(math.radians, (*a, *b))
    h = (
        math.sin((lat2 - lat1) / 2) ** 2
        + math.cos(lat1) * math.cos(lat2) * math.sin((lng2 - lng1) / 2) ** 2
    )
    return 2 * 6_371_000 * math.asin(math.sqrt(h))


def hitung_rute(titik: list[tuple[float, float]]) -> dict:
    """Rute motor melewati titik (lat, lng) berurutan: asal, singgah, tujuan.

    Hasil: jarak_meter, durasi_detik, dan legs (per ruas: jarak_meter,
    durasi_detik, polyline). Butuh GOOGLE_MAPS_API_KEY dengan Routes API aktif.
    """
    body = {
        "origin": _waypoint(titik[0]),
        "destination": _waypoint(titik[-1]),
        "travelMode": "TWO_WHEELER",
    }
    if len(titik) > 2:
        body["intermediates"] = [_waypoint(t) for t in titik[1:-1]]

    rute = _minta_rute(body, _FIELD_MASK)
    return {
        "jarak_meter": rute.get("distanceMeters", 0),  # Google tidak mengirim nilai 0
        "durasi_detik": _detik(rute.get("duration", "0s")),
        "legs": [
            {
                "jarak_meter": leg.get("distanceMeters", 0),
                "durasi_detik": _detik(leg.get("duration", "0s")),
                "polyline": leg.get("polyline", {}).get("encodedPolyline", ""),
            }
            for leg in rute.get("legs", [])
        ],
    }


def hitung_navigasi(asal: tuple[float, float], tujuan: tuple[float, float]) -> dict:
    """Rute motor tercepat saat ini dari asal ke tujuan (lat, lng), memperhitungkan
    kemacetan, dengan petunjuk belokan berbahasa Indonesia untuk navigasi driver.

    Hasil: jarak_meter, durasi_detik, dan langkah (per belokan: instruksi tentang
    belokan di awal langkah itu, jarak_meter, polyline). Error sama dengan hitung_rute.
    """
    rute = _minta_rute(
        {
            "origin": _waypoint(asal),
            "destination": _waypoint(tujuan),
            "travelMode": "TWO_WHEELER",
            "routingPreference": "TRAFFIC_AWARE_OPTIMAL",
            # Garis rinci: dipakai aplikasi untuk tahu driver keluar jalur atau tidak.
            "polylineQuality": "HIGH_QUALITY",
            "languageCode": "id",
        },
        _FIELD_MASK_NAVIGASI,
    )
    return {
        "jarak_meter": rute.get("distanceMeters", 0),
        "durasi_detik": _detik(rute.get("duration", "0s")),
        "langkah": [
            {
                "instruksi": langkah.get("navigationInstruction", {}).get(
                    "instructions", ""
                ),
                "jarak_meter": langkah.get("distanceMeters", 0),
                "polyline": langkah.get("polyline", {}).get("encodedPolyline", ""),
            }
            for leg in rute.get("legs", [])
            for langkah in leg.get("steps", [])
        ],
    }


def _waypoint(lat_lng: tuple[float, float]) -> dict:
    lat, lng = lat_lng
    return {"location": {"latLng": {"latitude": lat, "longitude": lng}}}


def _minta_rute(body: dict, field_mask: str) -> dict:
    """Rute pertama dari Routes API. RuntimeError tanpa key, GoogleGagalSementara
    untuk HTTP 429/5xx, ValueError jika Google menolak atau rute tidak ditemukan."""
    kunci = os.environ.get("GOOGLE_MAPS_API_KEY")
    if not kunci:
        raise RuntimeError("GOOGLE_MAPS_API_KEY belum diatur di .env.")
    respons = requests.post(
        ROUTES_URL,
        json=body,
        headers={"X-Goog-Api-Key": kunci, "X-Goog-FieldMask": field_mask},
        timeout=10,
    )
    try:
        data = respons.json()
    except ValueError:
        data = {}
    if respons.status_code != 200 or not data.get("routes"):
        pesan = data.get("error", {}).get("message", "rute tidak ditemukan")
        sementara = respons.status_code == 429 or respons.status_code >= 500
        error = GoogleGagalSementara if sementara else ValueError
        raise error(f"Gagal menghitung rute: {pesan}")
    return data["routes"][0]


def _detik(durasi: str) -> int:
    return round(float(durasi.rstrip("s")))  # format Google: "1020s"
