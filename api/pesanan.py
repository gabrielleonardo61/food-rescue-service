"""Pesanan customer, merchant, dan driver; status berubah lewat order_service."""

from fastapi import APIRouter, Depends

from api import serialisasi
from api.auth import get_current_customer, get_current_driver, get_current_merchant
from api.skema import KodeIn, LokasiIn, PesananIn
from api.umum import jalankan
from services import order_service

router = APIRouter(tags=["Pesanan"])


@router.post("/pesanan", status_code=201)
def buat_pesanan(data: PesananIn, user=Depends(get_current_customer)):
    order_id = jalankan(
        order_service.create_order,
        user.id,
        data.listing_id,
        data.jumlah,
        data.metode,
        data.alamat_antar,
        data.lat,
        data.lng,
    )
    return {"message": "Pesanan dibuat.", "id": order_id}


@router.get("/pesanan")
def pesanan_saya(user=Depends(get_current_customer)):
    return [
        serialisasi.pesanan(row, "customer")
        for row in order_service.get_customer_orders(user.id)
    ]


@router.post("/pesanan/{order_id}/batal")
def batal(order_id: int, user=Depends(get_current_customer)):
    jalankan(order_service.cancel_order, user.id, order_id)
    return {"message": "Pesanan dibatalkan."}


@router.post("/pesanan/{order_id}/lanjutkan")
def lanjutkan(order_id: int, user=Depends(get_current_customer)):
    """Setelah driver batal: lanjut mencari driver lain."""
    jalankan(order_service.lanjutkan_pencarian, user.id, order_id)
    return {"message": "Mencari driver lain."}


@router.get("/merchant/pesanan")
def pesanan_masuk(user=Depends(get_current_merchant)):
    return [
        serialisasi.pesanan(row, "merchant")
        for row in order_service.get_merchant_orders(user.id)
    ]


@router.post("/merchant/pesanan/{order_id}/konfirmasi")
def konfirmasi(order_id: int, user=Depends(get_current_merchant)):
    jalankan(order_service.confirm_order, user.id, order_id)  # kode tidak ditampilkan
    return {"message": "Pesanan dikonfirmasi."}


@router.post("/merchant/pesanan/{order_id}/tolak")
def tolak(order_id: int, user=Depends(get_current_merchant)):
    jalankan(order_service.reject_order, user.id, order_id)
    return {"message": "Pesanan ditolak."}


@router.post("/merchant/pesanan/verifikasi")
def verifikasi(data: KodeIn, user=Depends(get_current_merchant)):
    row = jalankan(order_service.verify_pickup, user.id, data.kode)
    return serialisasi.pesanan(row, "merchant")


@router.post("/driver/tawaran/{tawaran_id}/terima")
def terima_tawaran(tawaran_id: int, user=Depends(get_current_driver)):
    order_id = jalankan(order_service.terima_tawaran, user.id, tawaran_id)
    return {"message": "Tugas diterima.", "order_id": order_id}


@router.get("/driver/tugas")
def tugas_aktif(user=Depends(get_current_driver)):
    row = order_service.get_tugas_aktif(user.id)
    return serialisasi.pesanan(row, "driver") if row else None


@router.post("/driver/tugas/{order_id}/batal")
def batalkan_tugas(order_id: int, user=Depends(get_current_driver)):
    jalankan(order_service.batalkan_tugas, user.id, order_id)
    return {"message": "Tugas dibatalkan."}


@router.post("/driver/tugas/{order_id}/selesai")
def selesaikan(order_id: int, data: LokasiIn, user=Depends(get_current_driver)):
    """Tandai terkirim dari posisi driver; di luar 100 m dari titik antar gagal."""
    status = jalankan(
        order_service.selesaikan_antar, user.id, order_id, data.lat, data.lng
    )
    return {"status": status}
