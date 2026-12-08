"""Endpoint Peran 2: tawaran, posisi, rute, dan statistik driver; ongkir, beranda,
alamat tersimpan, dan dampak customer; lokasi toko dan analisis surplus merchant;
status pendaftaran.

Tanpa poin: Poin Pengantaran tertutup, jadi tidak ada di respons mana pun.
"""

import logging
from typing import Annotated

import requests
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import Field

from api.auth import (
    get_current_customer,
    get_current_driver,
    get_current_merchant,
    get_current_user,
)
from api.skema import LokasiIn
from api.umum import jalankan
from services import (
    alamat_service,
    beranda_service,
    dampak_service,
    lokasi_service,
    ongkir_service,
    order_service,
    pendaftaran_service,
    poin_service,
    recommendation_service,
    statistik_service,
    surplus_service,
)

router = APIRouter(tags=["Peran 2"])
_log = logging.getLogger(__name__)
_POLA_TERAKHIR = 30  # batang yang masih terbaca di grafik layar HP


class LokasiTokoIn(LokasiIn):
    alamat: str


class AlamatIn(LokasiIn):
    nama: str = Field(max_length=30)
    alamat: str = Field(max_length=300)


@router.get("/driver/tawaran")
def tawaran(user=Depends(get_current_driver)):
    """Tawaran aktif driver ini, atau null (bukan 404).

    Hanya membaca: tawaran dibagikan penjadwal, jadi polling tidak mengulang putaran.
    """
    return poin_service.get_tawaran(user.id)


@router.post("/driver/tawaran/{tawaran_id}/lewati")
def lewati_tawaran(tawaran_id: int, user=Depends(get_current_driver)):
    jalankan(poin_service.lewati_tawaran, user.id, tawaran_id)
    return {"message": "Tawaran dilewati."}


@router.put("/driver/posisi")
def simpan_posisi(data: LokasiIn, user=Depends(get_current_driver)):
    """Posisi GPS terbaru selama online (tiap 30 detik, juga dari layanan latar
    belakang aplikasi). Driver tetap online walau posisi berhenti dikirim; ditolak (400)
    jika driver sedang offline: pakai /driver/online."""
    jalankan(lokasi_service.perbarui_posisi, user.id, data.lat, data.lng)
    return {"message": "Posisi disimpan."}


@router.get("/driver/status")
def status_driver(user=Depends(get_current_driver)):
    """Online sejak tombol Online sampai tombol Offline, walau HP ditutup atau driver
    keluar akun. Aplikasi membacanya saat dibuka, jadi tidak perlu menekan Online lagi.
    """
    return {"online": lokasi_service.get_lokasi(user.id) is not None}


@router.post("/driver/tiba")
def tiba_di_merchant(data: LokasiIn, user=Depends(get_current_driver)):
    """Driver sampai di merchant (dalam 20 m dari titik toko): merchant mendapat
    notifikasi, sekali per pesanan. 400 jika tidak sedang menuju merchant atau belum
    sampai."""
    jalankan(order_service.lapor_tiba, user.id, data.lat, data.lng)
    return {"message": "Merchant sudah dikabari."}


@router.post("/driver/online")
def online(data: LokasiIn, user=Depends(get_current_driver)):
    """Tombol Online: posisi disimpan dan driver mulai bisa ditawari order.

    terkunci_detik: lama tombol Online/Offline terkunci jika tekan ini yang keenam
    dalam 10 menit, selain itu null. Selama terkunci: 429.
    """
    kunci = _catat_ganti_status(user.id)
    lokasi_service.simpan_lokasi(user.id, data.lat, data.lng)
    return {"message": "Anda online.", "terkunci_detik": kunci}


@router.post("/driver/offline")
def offline(user=Depends(get_current_driver)):
    """Tombol Offline: tidak ditawari order lagi; tawaran aktifnya langsung dialihkan.

    terkunci_detik dan 429 sama seperti /driver/online.
    """
    kunci = _catat_ganti_status(user.id)
    poin_service.driver_offline(user.id)
    return {"message": "Anda offline.", "terkunci_detik": kunci}


def _catat_ganti_status(driver_id: int) -> int | None:
    try:
        return poin_service.catat_ganti_status(driver_id)
    except ValueError as error:
        raise HTTPException(status_code=429, detail=str(error)) from error


@router.get("/driver/rute")
def rute_tugas(user=Depends(get_current_driver)):
    """Rute tugas yang sedang dibawa untuk peta navigasi, atau null."""
    return poin_service.get_rute_tugas(user.id)


@router.get("/driver/navigasi")
def navigasi(
    lat: Annotated[float, Query(ge=-90, le=90)],
    lng: Annotated[float, Query(ge=-180, le=180)],
    user=Depends(get_current_driver),
):
    """Rute tercepat saat ini (memperhitungkan kemacetan) dari posisi driver ke tujuan
    tugasnya, dengan petunjuk belokan: merchant selama status ke_merchant, titik antar
    selama ke_customer. null tanpa tugas; 503 jika rute belum bisa dihitung.

    Dipanggil aplikasi saat tugas mulai, saat tujuan berganti, dan saat driver keluar
    jalur. Batas waktu ke merchant tetap memakai rute saat order ditawarkan.
    """
    tugas = poin_service.get_rute_tugas(user.id)
    if tugas is None:
        return None
    ke_merchant = tugas["status"] == "ke_merchant"
    tujuan = tugas["titik"]["merchant" if ke_merchant else "customer"]
    try:
        rute = lokasi_service.hitung_navigasi(
            (lat, lng), (tujuan["lat"], tujuan["lng"])
        )
    except (RuntimeError, ValueError, requests.RequestException) as error:
        _log.warning("Navigasi driver %s gagal: %s", user.id, error)
        raise HTTPException(
            status_code=503, detail="Rute belum bisa dihitung."
        ) from error
    return {"status": tugas["status"], **rute}


@router.get("/driver/statistik")
def statistik_driver(user=Depends(get_current_driver)):
    """Pendapatan (hari_ini, minggu_ini sejak Senin, bulan_ini), jumlah_pengantaran,
    total_km, dampak_kg, dan 20 riwayat terakhir."""
    return statistik_service.get_statistik_driver(user.id)


@router.get("/beranda")
def beranda(
    lat: Annotated[float | None, Query(ge=-90, le=90)] = None,
    lng: Annotated[float | None, Query(ge=-180, le=180)] = None,
    user=Depends(get_current_customer),
):
    """diskon_terbesar, segera_berakhir, terdekat, dan untukmu, masing-masing paling
    banyak 10. terdekat butuh lat dan lng; posisi itu hanya dipakai menghitung jarak
    dan tidak disimpan."""
    return beranda_service.get_beranda(user.id, lat, lng)


@router.get("/ongkir")
def perkiraan_ongkir(
    listing_id: int,
    lat: Annotated[float, Query(ge=-90, le=90)],
    lng: Annotated[float, Query(ge=-180, le=180)],
    user=Depends(get_current_customer),
):
    """Ongkir sebelum memesan antar; kirim lat/lng yang sama saat memesan.

    Paling banyak 10 ongkir yang berhasil per customer per jam (429), karena Google
    berbayar; yang gagal tidak memakai jatah. 503 jika Google gagal walau sudah dicoba
    ulang (aplikasi mencoba lagi sendiri), 400 jika listing tidak bisa dipesan.
    """
    try:
        tanda = ongkir_service.catat_lihat_ongkir(user.id)
    except ValueError as error:
        raise HTTPException(status_code=429, detail=str(error)) from error
    try:
        hasil = ongkir_service.perkiraan_ongkir(listing_id, lat, lng)
    except Exception as error:
        ongkir_service.batal_lihat_ongkir(user.id, tanda)
        if not isinstance(error, ValueError):
            raise
        status = 503 if isinstance(error, ongkir_service.OngkirGagal) else 400
        raise HTTPException(status_code=status, detail=str(error)) from error
    return {"jarak_meter": hasil["jarak_meter"], "ongkir": hasil["ongkir"]}


@router.get("/customer/alamat")
def alamat_tersimpan(user=Depends(get_current_customer)):
    """Alamat tersimpan untuk pesanan antar (id, nama, alamat, lat, lng), terbaru
    dulu; paling banyak 5."""
    return alamat_service.daftar_alamat(user.id)


@router.post("/customer/alamat")
def simpan_alamat(data: AlamatIn, user=Depends(get_current_customer)):
    """Simpan alamat antar bernama; 400 jika sudah 5 (hapus salah satu dulu)."""
    return jalankan(
        alamat_service.simpan_alamat,
        user.id,
        data.nama,
        data.alamat,
        data.lat,
        data.lng,
    )


@router.delete("/customer/alamat/{alamat_id}")
def hapus_alamat(alamat_id: int, user=Depends(get_current_customer)):
    if not alamat_service.hapus_alamat(user.id, alamat_id):
        raise HTTPException(status_code=404, detail="Alamat tidak ditemukan.")
    return {"message": "Alamat dihapus."}


@router.get("/customer/dampak")
def dampak_customer(user=Depends(get_current_customer)):
    """Food Impact Tracker: total_porsi dan total_gram dari pesanan selesai sejak awal,
    ada_tanpa_berat, dan tren 30 hari (tanggal, porsi, gram; terlama dulu)."""
    return dampak_service.get_dampak_customer(user.id)


@router.get("/merchant/lokasi")
def lokasi_toko(user=Depends(get_current_merchant)):
    """Alamat tulisan dan titik toko; lat/lng null jika titik belum diatur.

    bisa_pindah_mulai: tanggal toko boleh pindah lagi, null jika sekarang sudah boleh.
    """
    lokasi = lokasi_service.get_lokasi(user.id)
    return {
        "alamat": user.alamat,
        "lat": lokasi["lat"] if lokasi else None,
        "lng": lokasi["lng"] if lokasi else None,
        "bisa_pindah_mulai": lokasi_service.bisa_pindah_mulai(user.id),
    }


@router.put("/merchant/lokasi")
def pindah_toko(data: LokasiTokoIn, user=Depends(get_current_merchant)):
    """Pindah minimal 1 km dari titik sekarang, bersama alamat tulisan barunya;
    paling sering sekali per 180 hari."""
    jalankan(lokasi_service.pindah_toko, user.id, data.lat, data.lng, data.alamat)
    return {"message": "Lokasi toko dipindahkan."}


@router.get("/merchant/surplus")
def analisis_surplus(user=Depends(get_current_merchant)):
    """Surplus per menu milik merchant ini dari catatan produksi harian, terbesar dulu.

    rekomendasi_produksi null jika menu itu tercatat kurang dari 7 hari. pola:
    surplus per tanggal tercatat (tanggal, surplus), 30 catatan terakhir, terlama dulu.
    """
    ranking = surplus_service.get_top_surplus_menus(user.id)
    hasil = []
    for food_item_id, nama_menu in ranking[["food_item_id", "nama_menu"]].itertuples(
        index=False
    ):
        food_item_id = int(food_item_id)  # numpy.int64 tidak bisa dijadikan JSON
        ringkasan = surplus_service.get_surplus_summary(food_item_id)
        pola = surplus_service.get_pola_surplus(food_item_id).tail(_POLA_TERAKHIR)
        hasil.append(
            {
                "food_item_id": food_item_id,
                "nama_menu": nama_menu,
                "total_surplus": ringkasan["total_surplus"],
                "rata_rata_surplus": ringkasan["rata_rata_surplus"],
                "jumlah_hari_tercatat": ringkasan["jumlah_hari_tercatat"],
                "rekomendasi_produksi": (
                    recommendation_service.get_rekomendasi_produksi(food_item_id)
                ),
                "pola": [
                    {"tanggal": tanggal, "surplus": int(surplus)}
                    for tanggal, surplus in pola.itertuples(index=False)
                ],
            }
        )
    return hasil


@router.get("/pendaftaran/status")
def status_pendaftaran(user=Depends(get_current_user)):
    """Status akun dan pengajuan terakhir; alasan kosong jika diterima atau belum
    mendaftar. Bisa dibuka akun merchant/driver yang belum diterima."""
    pengajuan = pendaftaran_service.pengajuan_terakhir(user.id)
    return {
        "status_akun": pendaftaran_service.status_akun(user.id),
        "kuartal": pengajuan["kuartal"] if pengajuan else None,
        "alasan": pengajuan["alasan"] if pengajuan else [],
    }
