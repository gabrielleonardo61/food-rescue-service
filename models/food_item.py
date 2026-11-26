from dataclasses import dataclass
from typing import Optional


@dataclass
class FoodItem:
    id: int
    merchant_id: int
    nama_menu: str
    kategori: Optional[str] = None
    harga_normal: Optional[int] = None
    foto_url: Optional[str] = None
    aktif: bool = True