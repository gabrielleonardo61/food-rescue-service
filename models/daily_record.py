from dataclasses import dataclass


@dataclass
class DailyRecord:
    id: int
    food_item_id: int
    tanggal: str  # "YYYY-MM-DD", sesuai yang dikembalikan SQLite
    jumlah_produksi: int
    jumlah_terjual: int

    @property
    def surplus(self) -> int:
        """Selisih produksi dan penjualan, tidak pernah negatif."""
        return max(0, self.jumlah_produksi - self.jumlah_terjual)
