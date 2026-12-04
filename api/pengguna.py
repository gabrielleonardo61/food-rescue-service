"""Akun: daftar customer, pendaftaran merchant/driver, perangkat (push)."""

from fastapi import APIRouter, Depends

from api import serialisasi
from api.auth import get_current_user
from api.skema import DaftarCustomerIn, DaftarMitraIn, PendaftaranIn, PerangkatIn
from api.token import buat_token
from api.umum import jalankan
from services import akun_service, auth_service, pendaftaran_service, perangkat_service

router = APIRouter(tags=["Akun"])


def _sesi(user, **tambahan) -> dict:
    return {
        "access_token": buat_token(user),
        "token_type": "bearer",
        "user": serialisasi.akun(user, pendaftaran_service.status_akun(user.id)),
        **tambahan,
    }


@router.post("/auth/register", status_code=201)
def daftar_customer(data: DaftarCustomerIn):
    """Customer bisa mendaftar kapan saja."""
    user = jalankan(
        auth_service.register, data.nama, data.email, data.password, "customer"
    )
    return _sesi(user)


@router.post("/auth/daftar-mitra", status_code=201)
def daftar_mitra(data: DaftarMitraIn):
    """Buat akun merchant/driver sekaligus mengirim formnya (hanya saat periode buka).

    Hasil pendaftaran (diterima atau ditolak beserta alasannya) ada di `pendaftaran`.
    """
    hasil = jalankan(
        akun_service.daftar_mitra,
        data.nama,
        data.email,
        data.password,
        data.role,
        data.form,
    )
    user = auth_service.login(data.email, data.password)
    return _sesi(user, pendaftaran=hasil)


@router.get("/pendaftaran/periode")
def periode():
    hasil = pendaftaran_service.periode_pendaftaran()
    return {
        kunci: str(nilai) if kunci != "buka" else nilai
        for kunci, nilai in hasil.items()
    }


@router.post("/pendaftaran")
def kirim_pendaftaran(data: PendaftaranIn, user=Depends(get_current_user)):
    """Akun merchant/driver yang sudah ada mengirim form (kuartal berikutnya)."""
    return jalankan(akun_service.ajukan, user.id, data.form)


@router.put("/perangkat")
def simpan_perangkat(data: PerangkatIn, user=Depends(get_current_user)):
    """Simpan token FCM, atau pindahkan ke user yang sedang login di HP ini."""
    jalankan(perangkat_service.simpan_token, user.id, data.token)
    return {"message": "Perangkat disimpan."}


@router.delete("/perangkat")
def hapus_perangkat(data: PerangkatIn, user=Depends(get_current_user)):
    """Dipanggil saat logout supaya notifikasi tidak terkirim ke HP ini."""
    perangkat_service.hapus_token(user.id, data.token)
    return {"message": "Perangkat dihapus."}
