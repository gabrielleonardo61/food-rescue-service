# services/lokasi_service.py
# Lokasi merchant/driver dan perhitungan rute lewat Google Routes API (Peran 2).
import math
import os
import sqlite3
from datetime import datetime

import requests

from database.connection import get_connection

_TOLERANSI_ANTAR_METER = 100  # GPS HP biasanya meleset 10-50 m
ROUTES_URL = "https://routes.googleapis.com/directions/v2:computeRoutes"
_FIELD_MASK = (
    "routes.distanceMeters,routes.duration,routes.legs.distanceMeters,"
    "routes.legs.duration,routes.legs.polyline.encodedPolyline"
)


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
    kunci = os.environ.get("GOOGLE_MAPS_API_KEY")
    if not kunci:
        raise RuntimeError(
            "GOOGLE_MAPS_API_KEY belum diatur di .streamlit/secrets.toml."
        )

    def waypoint(lat_lng: tuple[float, float]) -> dict:
        lat, lng = lat_lng
        return {"location": {"latLng": {"latitude": lat, "longitude": lng}}}

    body = {
        "origin": waypoint(titik[0]),
        "destination": waypoint(titik[-1]),
        "travelMode": "TWO_WHEELER",
    }
    if len(titik) > 2:
        body["intermediates"] = [waypoint(t) for t in titik[1:-1]]

    respons = requests.post(
        ROUTES_URL,
        json=body,
        headers={"X-Goog-Api-Key": kunci, "X-Goog-FieldMask": _FIELD_MASK},
        timeout=10,
    )
    try:
        data = respons.json()
    except ValueError:
        data = {}
    if respons.status_code != 200 or not data.get("routes"):
        pesan = data.get("error", {}).get("message", "rute tidak ditemukan")
        raise ValueError(f"Gagal menghitung rute: {pesan}")

    rute = data["routes"][0]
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


def _detik(durasi: str) -> int:
    return round(float(durasi.rstrip("s")))  # format Google: "1020s"
