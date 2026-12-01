from dataclasses import dataclass


@dataclass
class FoodItem:
    id: int
    merchant_id: int
    nama_menu: str
    kategori: str | None = None
    harga_normal: int | None = None
    foto_url: str | None = None
    aktif: bool = True
    berat_gram: int | None = None  # berat per porsi, tampil di notifikasi driver
