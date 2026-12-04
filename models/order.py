from dataclasses import dataclass
from datetime import datetime
from typing import Optional


@dataclass
class Order:
    id: int
    listing_id: int
    customer_id: int
    jumlah: int
    # pending, dikonfirmasi, menunggu_customer, ditugaskan, diantar, selesai,
    # dibatalkan, kedaluwarsa, gagal_terkirim
    status: str = "pending"
    sudah_diverifikasi: bool = False
    pickup_code: Optional[str] = None
    waktu_pesan: Optional[datetime] = None
    waktu_konfirmasi: Optional[datetime] = None
    waktu_selesai: Optional[datetime] = None
    metode: str = "ambil"  # ambil atau antar
    alamat_antar: Optional[str] = None
    lat_antar: Optional[float] = None
    lng_antar: Optional[float] = None
    ongkir: int = 0
    driver_id: Optional[int] = None
    waktu_ditugaskan: Optional[datetime] = None
    waktu_diantar: Optional[datetime] = None
