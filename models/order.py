from dataclasses import dataclass
from datetime import datetime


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
    pickup_code: str | None = None
    waktu_pesan: datetime | None = None
    waktu_konfirmasi: datetime | None = None
    waktu_selesai: datetime | None = None
    metode: str = "ambil"  # ambil atau antar
    alamat_antar: str | None = None
    lat_antar: float | None = None
    lng_antar: float | None = None
    ongkir: int = 0
    driver_id: int | None = None
    waktu_ditugaskan: datetime | None = None
    waktu_diantar: datetime | None = None
