from dataclasses import dataclass
from datetime import datetime


@dataclass
class Listing:
    id: int
    food_item_id: int
    harga_khusus: int
    stok: int
    batas_waktu_pengambilan: datetime
    status: str = "aktif"  # aktif, habis, kedaluwarsa
