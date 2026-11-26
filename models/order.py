from dataclasses import dataclass
from datetime import datetime
from typing import Optional


@dataclass
class Order:
    id: int
    listing_id: int
    customer_id: int
    jumlah: int
    status: str = "pending"  # pending, dikonfirmasi, selesai, dibatalkan, kedaluwarsa
    sudah_diverifikasi: bool = False
    pickup_code: Optional[str] = None
    waktu_pesan: Optional[datetime] = None
    waktu_konfirmasi: Optional[datetime] = None
    waktu_selesai: Optional[datetime] = None