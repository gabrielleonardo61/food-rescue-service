"""Komponen peta Google Maps untuk FoodRescue (Peran 2).

Butuh GOOGLE_MAPS_BROWSER_KEY di .streamlit/secrets.toml (lihat README). Kunci ini
terlihat oleh browser, jadi batasi dengan HTTP referrer dan hanya Maps JavaScript API.

Contoh di halaman Driver (Peran 1):

    @st.fragment(run_every="5s")
    def panel_driver():
        ui_peta.peta_driver(user.id, poin_service.get_rute_tugas(user.id), key="peta")
        tawaran = poin_service.get_tawaran(user.id)
        if tawaran:
            aksi = ui_peta.kartu_tawaran(tawaran, key=f"tawaran_{tawaran['id']}")
            if aksi == "lewati":
                poin_service.lewati_tawaran(user.id, tawaran["id"])
            elif aksi == "terima":
                order_service.terima_tawaran(user.id, tawaran["id"])  # Peran 3
"""

import os
from pathlib import Path

import streamlit as st

from services import lokasi_service

_FOLDER = Path(__file__).parent / "ui_peta_frontend"
_komponen = st.components.v2.component(
    "foodrescue_peta",
    html='<div class="frp"></div>',
    css=(_FOLDER / "peta.css").read_text(encoding="utf-8"),
    js=(_FOLDER / "peta.js").read_text(encoding="utf-8"),
    isolate_styles=False,  # CSS Google Maps tidak menembus shadow root
)


def _tampilkan(mode: str, key: str, data: dict, **opsi):
    kunci = os.environ.get("GOOGLE_MAPS_BROWSER_KEY")
    return _komponen(data={"mode": mode, "kunci": kunci, **data}, key=key, **opsi)


def pilih_lokasi(key: str, lokasi_awal: dict | None = None) -> dict | None:
    """Peta dengan pin di tengah; user menggeser peta lalu menekan "Pakai lokasi ini".

    Mengembalikan {"lat", "lng"} yang terakhir dipakai, atau lokasi_awal. Dipakai
    untuk lokasi toko merchant dan lokasi customer saat memesan antar.
    """
    hasil = _tampilkan(
        "pilih",
        key,
        {"lokasi": lokasi_awal},
        default={"lokasi": lokasi_awal},
        on_lokasi_change=lambda: None,
    )
    return hasil.lokasi


def peta_driver(driver_id: int, rute: dict | None, key: str) -> None:
    """Peta driver yang mengikuti GPS; posisinya otomatis disimpan sebagai lokasi driver.

    rute: hasil poin_service.get_rute_tugas(), atau None saat menunggu order. Selama
    halaman ini terbuka, driver dianggap online dan bisa ditawari order.
    """

    def simpan_posisi():
        posisi = st.session_state[key].posisi
        if posisi:
            lokasi_service.simpan_lokasi(driver_id, posisi["lat"], posisi["lng"])

    _tampilkan(
        "driver",
        key,
        {"rute": rute},
        default={"posisi": None},
        on_posisi_change=simpan_posisi,
    )


def kartu_tawaran(tawaran: dict, key: str) -> str | None:
    """Notifikasi order dengan hitung mundur 30 detik dan peta mini rute.

    tawaran: hasil poin_service.get_tawaran(). Mengembalikan "terima", "lewati", atau
    None. Pakai key berbeda per tawaran, misalnya f"tawaran_{tawaran['id']}".
    """
    hasil = _tampilkan(
        "tawaran", key, {"tawaran": tawaran}, on_aksi_change=lambda: None
    )
    return hasil.aksi
