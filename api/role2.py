"""Endpoint Peran 2: tawaran, posisi, rute, dan statistik driver; ongkir dan beranda
customer; lokasi toko dan analisis surplus merchant; status pendaftaran.

Tanpa poin: Poin Pengantaran tertutup, jadi tidak ada di respons mana pun.
"""

from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query

from api.auth import (
    get_current_customer,
    get_current_driver,
    get_current_merchant,
    get_current_user,
)
from api.skema import LokasiIn
from api.umum import jalankan
from services import (
    beranda_service,
    lokasi_service,
    ongkir_service,
    pendaftaran_service,
    poin_service,
    recommendation_service,
    statistik_service,
    surplus_service,
)

router = APIRouter(tags=["Peran 2"])


class LokasiTokoIn(LokasiIn):
    alamat: str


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
    """Posisi GPS terbaru selama online (tiap 30 detik); driver dianggap online 2 menit
    sejak dikirim. Ditolak (400) jika driver sedang offline: pakai /driver/online."""
    jalankan(lokasi_service.perbarui_posisi, user.id, data.lat, data.lng)
    return {"message": "Posisi disimpan."}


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

    rekomendasi_produksi null jika menu itu tercatat kurang dari 7 hari.
    """
    ranking = surplus_service.get_top_surplus_menus(user.id)
    hasil = []
    for food_item_id, nama_menu in ranking[["food_item_id", "nama_menu"]].itertuples(
        index=False
    ):
        food_item_id = int(food_item_id)  # numpy.int64 tidak bisa dijadikan JSON
        ringkasan = surplus_service.get_surplus_summary(food_item_id)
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
