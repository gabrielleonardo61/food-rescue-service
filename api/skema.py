"""Bentuk request API (Pydantic)."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field


class LoginIn(BaseModel):
    email: str
    password: str


class DaftarCustomerIn(BaseModel):
    nama: str
    email: str
    password: str
    # aplikasi Flutter selalu mengirim role; hanya customer yang boleh lewat sini
    role: Literal["customer"] = "customer"


class DaftarMitraIn(BaseModel):
    nama: str
    email: str
    password: str
    role: Literal["merchant", "driver"]
    form: dict  # isi form; kuncinya mengikuti seed_pendaftaran di database/seed.py


class PendaftaranIn(BaseModel):
    form: dict


class PerangkatIn(BaseModel):
    token: str


class ListingIn(BaseModel):
    food_item_id: int
    harga_khusus: int = Field(ge=0)
    stok: int = Field(ge=1)
    batas_waktu_pengambilan: datetime


class PesananIn(BaseModel):
    listing_id: int
    jumlah: int = Field(ge=1)
    metode: Literal["ambil", "antar"] = "ambil"
    alamat_antar: str | None = None
    lat: float | None = Field(default=None, ge=-90, le=90)
    lng: float | None = Field(default=None, ge=-180, le=180)


class KodeIn(BaseModel):
    kode: str


class LokasiIn(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
